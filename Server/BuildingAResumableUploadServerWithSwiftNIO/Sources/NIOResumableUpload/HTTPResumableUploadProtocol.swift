/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Helpers to generate and parse resumable upload HTTP messages.
*/

import HTTPTypes
import StructuredFieldValues

/// Implements `draft-ietf-httpbis-resumable-upload-05` internet-draft (interop version 6).
///
/// Draft document:
/// https://datatracker.ietf.org/doc/draft-ietf-httpbis-resumable-upload/05/
enum HTTPResumableUploadProtocol {
    private static let currentInteropVersion = "6"

    static func featureDetectionResponse(resumePath: String, in context: HTTPResumableUploadContext) -> HTTPResponse {
        var response = HTTPResponse(status: .init(code: 104, reasonPhrase: "Upload Resumption Supported"))
        response.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        response.headerFields[.location] = context.origin + resumePath
        return response
    }

    static func offsetRetrievingResponse(offset: Int64, complete: Bool) -> HTTPResponse {
        var response = HTTPResponse(status: .noContent)
        response.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        response.headerFields.uploadComplete = complete
        response.headerFields.uploadOffset = offset
        response.headerFields[.cacheControl] = "no-store"
        return response
    }

    static func incompleteResponse(offset: Int64,
                                   resumePath: String,
                                   forUploadCreation: Bool,
                                   in context: HTTPResumableUploadContext) -> HTTPResponse {
        var response = HTTPResponse(status: .created)
        response.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        if forUploadCreation {
            response.headerFields[.location] = context.origin + resumePath
        }
        response.headerFields.uploadComplete = false
        response.headerFields.uploadOffset = offset
        return response
    }

    static func cancelledResponse() -> HTTPResponse {
        var response = HTTPResponse(status: .noContent)
        response.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        return response
    }

    static func notFoundResponse() -> HTTPResponse {
        var response = HTTPResponse(status: .notFound)
        response.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        response.headerFields[.contentLength] = "0"
        return response
    }

    static func conflictResponse(offset: Int64, complete: Bool) -> HTTPResponse {
        var response = HTTPResponse(status: .conflict)
        response.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        response.headerFields.uploadComplete = complete
        response.headerFields.uploadOffset = offset
        response.headerFields[.contentLength] = "0"
        return response
    }

    static func badRequestResponse() -> HTTPResponse {
        var response = HTTPResponse(status: .badRequest)
        response.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        response.headerFields[.contentLength] = "0"
        return response
    }

    enum RequestType {
        case notSupported
        case uploadCreation(complete: Bool, contentLength: Int64?, uploadLength: Int64?)
        case offsetRetrieving
        case uploadAppending(offset: Int64, complete: Bool, contentLength: Int64?)
        case uploadCancellation
        case invalid
    }

    static func identifyRequest(_ request: HTTPRequest, in context: HTTPResumableUploadContext) -> RequestType {
        if request.headerFields[.uploadDraftInteropVersion] != currentInteropVersion {
            return .notSupported
        }
        let complete = request.headerFields.uploadComplete
        let offset = request.headerFields.uploadOffset
        let contentLength = request.headerFields[.contentLength].flatMap(Int64.init)
        let uploadLength = request.headerFields.uploadLength
        if let path = request.path, context.isResumption(path: path) {
            switch request.method {
            case .head:
                guard complete == nil && offset == nil else {
                    return .invalid
                }
                return .offsetRetrieving
            case .patch:
                guard let offset else {
                    return .invalid
                }
                guard request.headerFields[.contentType] == "application/partial-upload" else {
                    return .invalid
                }
                return .uploadAppending(offset: offset, complete: complete ?? true, contentLength: contentLength)
            case .delete:
                guard complete == nil && offset == nil else {
                    return .invalid
                }
                return .uploadCancellation
            default:
                return .invalid
            }
        } else {
            if let complete {
                if let offset, offset != 0 {
                    return .invalid
                }
                return .uploadCreation(complete: complete, contentLength: contentLength, uploadLength: uploadLength)
            } else {
                return .notSupported
            }
        }
    }

    static func stripRequest(_ request: HTTPRequest) -> HTTPRequest {
        var strippedRequest = request
        strippedRequest.headerFields[.uploadComplete] = nil
        strippedRequest.headerFields[.uploadOffset] = nil
        return strippedRequest
    }

    static func processResponse(_ response: HTTPResponse,
                                offset: Int64,
                                resumePath: String,
                                forUploadCreation: Bool,
                                in context: HTTPResumableUploadContext) -> HTTPResponse {
        var finalResponse = response
        finalResponse.headerFields[.uploadDraftInteropVersion] = currentInteropVersion
        if forUploadCreation {
            finalResponse.headerFields[.location] = context.origin + resumePath
        }
        finalResponse.headerFields.uploadComplete = true
        finalResponse.headerFields.uploadOffset = offset
        return finalResponse
    }
}

private extension HTTPField.Name {
    static let uploadDraftInteropVersion = Self("Upload-Draft-Interop-Version")!
    static let uploadComplete = Self("Upload-Complete")!
    static let uploadOffset = Self("Upload-Offset")!
    static let uploadLength = Self("Upload-Length")!
}

private extension HTTPFields {
    private struct UploadCompleteFieldValue: StructuredFieldValue {
        static var structuredFieldType: StructuredFieldValues.StructuredFieldType { .item }
        var item: Bool
    }

    var uploadComplete: Bool? {
        get {
            guard let headerValue = self[.uploadComplete] else {
                return nil
            }
            do {
                let value = try StructuredFieldValueDecoder().decode(UploadCompleteFieldValue.self, from: Array(headerValue.utf8))
                return value.item
            } catch {
                return nil
            }
        }

        set {
            if let newValue {
                let value = String(decoding: try! StructuredFieldValueEncoder().encode(UploadCompleteFieldValue(item: newValue)), as: UTF8.self)
                self[.uploadComplete] = value
            } else {
                self[.uploadComplete] = nil
            }
        }
    }

    private struct UploadOffsetFieldValue: StructuredFieldValue {
        static var structuredFieldType: StructuredFieldValues.StructuredFieldType { .item }
        var item: Int64
    }

    var uploadOffset: Int64? {
        get {
            guard let headerValue = self[.uploadOffset] else {
                return nil
            }
            do {
                let value = try StructuredFieldValueDecoder().decode(UploadOffsetFieldValue.self, from: Array(headerValue.utf8))
                return value.item
            } catch {
                return nil
            }
        }

        set {
            if let newValue {
                let value = String(decoding: try! StructuredFieldValueEncoder().encode(UploadOffsetFieldValue(item: newValue)), as: UTF8.self)
                self[.uploadOffset] = value
            } else {
                self[.uploadOffset] = nil
            }
        }
    }

    private struct UploadLengthFieldValue: StructuredFieldValue {
        static var structuredFieldType: StructuredFieldValues.StructuredFieldType { .item }
        var item: Int64
    }

    var uploadLength: Int64? {
        get {
            guard let headerValue = self[.uploadLength] else {
                return nil
            }
            do {
                let value = try StructuredFieldValueDecoder().decode(UploadLengthFieldValue.self, from: Array(headerValue.utf8))
                return value.item
            } catch {
                return nil
            }
        }

        set {
            if let newValue {
                let value = String(decoding: try! StructuredFieldValueEncoder().encode(UploadLengthFieldValue(item: newValue)), as: UTF8.self)
                self[.uploadLength] = value
            } else {
                self[.uploadLength] = nil
            }
        }
    }
}
