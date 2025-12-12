/// Resumable Upload Server using Apple's SwiftNIO library with HTTP/2
/// Based on: https://developer.apple.com/documentation/foundation/url_loading_system/building_a_resumable_upload_server_with_swiftnio

import Foundation
import NIOCore
import NIOPosix
import NIOHTTP1
import NIOHTTP2
import NIOTransportServices
import NIOResumableUpload
import HTTPTypes
import HTTPTypesNIO
import HTTPTypesNIOHTTP1
import HTTPTypesNIOHTTP2
import Network

// MARK: - Simple Upload Handler

/// A simple handler that receives uploaded data and sends back a response
final class UploadHandler: ChannelInboundHandler {
    typealias InboundIn = HTTPTypeServerRequestPart
    typealias OutboundOut = HTTPTypeServerResponsePart

    private var receivedBytes: Int = 0
    private var request: HTTPRequest?

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let part = unwrapInboundIn(data)

        switch part {
        case .head(let request):
            self.request = request
            print("[Server] Received request: \(request.method) \(request.path ?? "/")")

        case .body(let buffer):
            receivedBytes += buffer.readableBytes
            print("[Server] Received \(buffer.readableBytes) bytes, total: \(receivedBytes)")
            // Simulate slow upload - delay 1 second per 10MB
            if receivedBytes % (10 * 1024 * 1024) < buffer.readableBytes {
                Thread.sleep(forTimeInterval: 1.0)
            }

        case .end:
            print("[Server] Request complete, total bytes: \(receivedBytes)")
            sendResponse(context: context)
        }
    }

    private func sendResponse(context: ChannelHandlerContext) {
        var response = HTTPResponse(status: .ok)
        response.headerFields[.contentType] = "text/plain"

        let body = "Upload complete! Received \(receivedBytes) bytes.\n"
        let buffer = context.channel.allocator.buffer(string: body)

        response.headerFields[.contentLength] = "\(buffer.readableBytes)"

        context.write(wrapOutboundOut(.head(response)), promise: nil)
        context.write(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)
        context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: nil)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        print("[Server] Error: \(error)")
        context.close(promise: nil)
    }
}

// MARK: - Server Bootstrap

let port = 3000

// Create upload context with origin matching how clients will connect
let uploadContext = HTTPResumableUploadContext(
    origin: "https://localhost:\(port)",
    path: "/uploads/"
)

let group = NIOTSEventLoopGroup()

defer {
    try! group.syncShutdownGracefully()
}

// Load TLS identity from PKCS12 file
// Generate with: openssl pkcs12 -export -out server.p12 -inkey server.key -in server.crt -passout pass:test123
let p12URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("server.p12")

let p12Data = try! Data(contentsOf: p12URL)
var importResult: CFArray?
guard SecPKCS12Import(p12Data as CFData, [kSecImportExportPassphrase: "test123"] as CFDictionary, &importResult) == errSecSuccess,
      let items = importResult as? [[String: Any]],
      let identity = items.first?[kSecImportItemIdentity as String] as! SecIdentity? else {
    fatalError("Failed to load PKCS12 identity")
}

// Configure TLS with HTTP/2 ALPN
let tlsOptions = NWProtocolTLS.Options()
sec_protocol_options_set_local_identity(tlsOptions.securityProtocolOptions, sec_identity_create(identity)!)
sec_protocol_options_add_tls_application_protocol(tlsOptions.securityProtocolOptions, "h2")

let bootstrap = NIOTSListenerBootstrap(group: group)
    .serverChannelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
    .childChannelInitializer { channel in
        // Add HTTP/2 handler
        channel.configureHTTP2Pipeline(mode: .server) { streamChannel in
            streamChannel.pipeline.addHandlers([
                HTTP2FramePayloadToHTTPServerCodec(),
                HTTPResumableUploadHandler(context: uploadContext,
                    channelConfigurator: { channel in
                        _ = channel.pipeline.addHandler(UploadHandler())
                    }
                )
            ])
        }.map { _ in () }
    }
    .tlsOptions(tlsOptions)

print("")
print("Resumable Upload Server (SwiftNIO + HTTP/2 + Network.framework)")
print("================================================================")
print("Starting server on https://localhost:\(port)")
print("")
print("Endpoints:")
print("  POST   /upload             - Create new upload (returns 104 + 201)")
print("  PATCH  /uploads/{token}    - Resume/append data")
print("  HEAD   /uploads/{token}    - Get upload status")
print("  DELETE /uploads/{token}    - Cancel upload")
print("")

do {
    let channel = try bootstrap.bind(host: "localhost", port: port).wait()
    print("Server started successfully!")
    print("Listening on \(channel.localAddress!)")
    try channel.closeFuture.wait()
} catch {
    print("Failed to start server: \(error)")
}
