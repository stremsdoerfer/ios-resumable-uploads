import Foundation

// MARK: - Video Uploader with URLSession Delegates

@Observable
class VideoUploader: NSObject {
    var progress: Double = 0
    var isUploading = false
    var statusMessage = ""

    @ObservationIgnored
    private var urlSession: URLSession!
    @ObservationIgnored
    private var uploadTask: URLSessionUploadTask?

    override init() {
        super.init()
        let config = URLSessionConfiguration.default
        urlSession = URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }

    func reset() {
        progress = 0
        statusMessage = ""
        isUploading = false
    }

    func uploadVideo(fileURL: URL) {
        print("[Uploader] Starting upload for file: \(fileURL.lastPathComponent)")

        // Copy file to Documents directory before uploading
        let localURL: URL
        do {
            let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let uniqueName = "\(UUID().uuidString)_\(fileURL.lastPathComponent)"
            localURL = documentsDir.appendingPathComponent(uniqueName)
            if FileManager.default.fileExists(atPath: localURL.path) {
                try FileManager.default.removeItem(at: localURL)
            }
            try FileManager.default.copyItem(at: fileURL, to: localURL)
            print("[Uploader] Copied file to: \(localURL.path)")
        } catch {
            print("[Uploader] Failed to copy file: \(error)")
            statusMessage = "Error: \(error.localizedDescription)"
            return
        }

        // Configure the request with resumable upload headers
        // Note: Upload creation goes to /upload, resumption goes to /uploads/{token}
        let serverURL = URL(string: "https://localhost:3000/upload")!
        var request = URLRequest(url: serverURL)
        request.httpMethod = "POST"

      // Not setting http header fields, these are set automatically and Resume data will be nil if any is set
//        request.setValue("6", forHTTPHeaderField: "Upload-Draft-Interop-Version")
//        request.setValue("?0", forHTTPHeaderField: "Upload-Incomplete")
//        request.setValue("?1", forHTTPHeaderField: "Upload-Complete")
//        if let fileSize = try? FileManager.default.attributesOfItem(atPath: localURL.path)[.size] as? Int64 {
//            request.setValue("\(fileSize)", forHTTPHeaderField: "Upload-Length")
//        }

        print("[Uploader] Creating upload task to: \(serverURL)")
        print("[Uploader] Request method: \(request.httpMethod ?? "unknown")")
        print("[Uploader] Request headers:")
        for (key, value) in request.allHTTPHeaderFields ?? [:] {
            print("[Uploader]   \(key): \(value)")
        }

        isUploading = true
        statusMessage = "Starting upload..."

        uploadTask = urlSession.uploadTask(with: request, fromFile: localURL)
        uploadTask?.delegate = self
        uploadTask?.taskDescription = localURL.lastPathComponent
        print("[Uploader] Upload task created with ID: \(uploadTask?.taskIdentifier ?? -1)")

        uploadTask?.resume()
        print("[Uploader] Upload task resumed")

        // Cancel the upload after 3 seconds and check for resume data
        Task {
            try? await Task.sleep(for: .seconds(3))
            await cancelUploadAndCheckResumeData()
        }
    }

    func cancelUploadAndCheckResumeData() async {
        guard let task = uploadTask else {
            print("[Uploader] No upload task to cancel")
            return
        }

        print("[Uploader] Cancelling upload")
        print("[Uploader] Task state before cancel: \(task.state.rawValue)")

        let resumeData = await task.cancelByProducingResumeData()

        print("[Uploader] Cancel completed")
        print("[Uploader] Resume data returned: \(resumeData != nil ? "YES" : "NO")")

        if let data = resumeData {
            print("[Uploader] Resume data size: \(data.count) bytes")
            print("[Uploader] Resume data (first 500 bytes as string): \(String(data: data.prefix(500), encoding: .utf8) ?? "not UTF8")")
        } else {
            print("[Uploader] No resume data was returned by cancelByProducingResumeData()")
        }

        Task { @MainActor in
            self.isUploading = false
            self.statusMessage = "Upload cancelled. Resume data: \(resumeData != nil ? "\(resumeData!.count) bytes" : "none")"
        }
    }
}

// MARK: - URLSessionDelegate

extension VideoUploader: URLSessionDelegate {
    func urlSession(_ session: URLSession, didBecomeInvalidWithError error: Error?) {
        if let error = error {
            print("[URLSessionDelegate] Session became invalid with error: \(error.localizedDescription)")
        } else {
            print("[URLSessionDelegate] Session became invalid")
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        print("[URLSessionDelegate] Finished events for background session")
    }
}

// MARK: - URLSessionTaskDelegate

extension VideoUploader: URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        let progressValue = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
        print("[TaskDelegate] Progress: \(Int(progressValue * 100))% - Sent \(totalBytesSent)/\(totalBytesExpectedToSend) bytes (this chunk: \(bytesSent) bytes)")

        Task { @MainActor in
            self.progress = progressValue
            self.statusMessage = "Uploading... \(ByteCountFormatter.string(fromByteCount: totalBytesSent, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: totalBytesExpectedToSend, countStyle: .file))"
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        print("[TaskDelegate] Task completed")

        if let error = error {
            print("[TaskDelegate] Error: \(error.localizedDescription)")
            if let urlError = error as? URLError {
                print("[TaskDelegate] URL Error code: \(urlError.code.rawValue)")
                print("[TaskDelegate] URL Error description: \(urlError.localizedDescription)")
            }
            Task { @MainActor in
                self.isUploading = false
                self.statusMessage = "Error: \(error.localizedDescription)"
            }
        } else {
            print("[TaskDelegate] Task completed successfully")
            if let response = task.response as? HTTPURLResponse {
                print("[TaskDelegate] HTTP Status Code: \(response.statusCode)")
                print("[TaskDelegate] Response headers: \(response.allHeaderFields)")
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        print("[TaskDelegate] HTTP Redirection")
        print("[TaskDelegate] Redirect status code: \(response.statusCode)")
        print("[TaskDelegate] Redirect to: \(request.url?.absoluteString ?? "unknown")")
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        print("[TaskDelegate] Received authentication challenge: \(challenge.protectionSpace.authenticationMethod)")
        // Accept self-signed certificate for localhost development
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           challenge.protectionSpace.host == "localhost",
           let serverTrust = challenge.protectionSpace.serverTrust {
            let credential = URLCredential(trust: serverTrust)
            completionHandler(.useCredential, credential)
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceiveInformationalResponse response: HTTPURLResponse) {
        print("[TaskDelegate] Received informational response!")
        print("[TaskDelegate] Status code: \(response.statusCode)")
        print("[TaskDelegate] Informational response headers:")
        for (key, value) in response.allHeaderFields {
            print("[TaskDelegate]   \(key): \(value)")
        }
        if let location = response.allHeaderFields["Location"] as? String {
            print("[TaskDelegate] Resume URL (Location): \(location)")
        }
    }
}

// MARK: - URLSessionDataDelegate

extension VideoUploader: URLSessionDataDelegate {
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        print("[DataDelegate] Received response")
        if let httpResponse = response as? HTTPURLResponse {
            print("[DataDelegate] HTTP Status Code: \(httpResponse.statusCode)")
            print("[DataDelegate] Response headers:")
            for (key, value) in httpResponse.allHeaderFields {
                print("[DataDelegate]   \(key): \(value)")
            }
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        print("[DataDelegate] Received data: \(data.count) bytes")
        if let responseString = String(data: data, encoding: .utf8) {
            print("[DataDelegate] Response body: \(responseString)")
        }

        Task { @MainActor in
            self.isUploading = false
            self.progress = 1.0
            if let responseString = String(data: data, encoding: .utf8) {
                self.statusMessage = "Upload complete! \(responseString)"
            } else {
                self.statusMessage = "Upload complete!"
            }
        }
    }
}
