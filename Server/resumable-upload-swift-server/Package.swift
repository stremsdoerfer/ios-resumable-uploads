// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "ResumableUploadServer",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../BuildingAResumableUploadServerWithSwiftNIO"),
        .package(path: "../BuildingAResumableUploadServerWithSwiftNIO/Dependencies/swift-http-types"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.53.0"),
        .package(url: "https://github.com/apple/swift-nio-http2.git", from: "1.28.0"),
        .package(url: "https://github.com/apple/swift-nio-transport-services.git", from: "1.19.0"),
    ],
    targets: [
        .executableTarget(
            name: "ResumableUploadServer",
            dependencies: [
                .product(name: "NIOResumableUpload", package: "BuildingAResumableUploadServerWithSwiftNIO"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOHTTP1", package: "swift-nio"),
                .product(name: "NIOHTTP2", package: "swift-nio-http2"),
                .product(name: "NIOTransportServices", package: "swift-nio-transport-services"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
                .product(name: "HTTPTypesNIO", package: "swift-http-types"),
                .product(name: "HTTPTypesNIOHTTP1", package: "swift-http-types"),
                .product(name: "HTTPTypesNIOHTTP2", package: "swift-http-types"),
            ]
        ),
    ]
)
