# iOS Resumable Uploads Demo

A working demonstration of the [IETF Resumable Uploads protocol](https://datatracker.ietf.org/doc/draft-ietf-httpbis-resumable-upload/) with iOS and SwiftNIO.

## Overview

This repo contains:
- **Server**: A SwiftNIO-based server implementing the resumable upload protocol (draft-05, interop version 6)
- **App**: An iOS app that uploads videos using `URLSessionUploadTask` with resumable upload support

## How It Works

The resumable upload protocol enables clients to resume interrupted uploads:

1. **Initial Upload**: Client sends `POST /upload` with `Upload-Complete` header
2. **Server Response**: Server sends `104 Upload Resumption Supported` with a `Location` header containing the resume URL
3. **Check Offset**: Client can `HEAD` the resume URL to get current `Upload-Offset`
4. **Resume**: Client sends `PATCH` to resume URL with `Upload-Offset` and remaining data

## Setup

### 1. Generate TLS Certificate

```bash
cd Server/resumable-upload-swift-server
openssl req -x509 -newkey rsa:4096 -keyout server.key -out server.crt -days 365 -nodes -subj "/CN=localhost"
openssl pkcs12 -export -out server.p12 -inkey server.key -in server.crt -passout pass:test123
```

### 2. Start the Server

```bash
cd Server/resumable-upload-swift-server
swift run
```

The server runs on `https://localhost:3000` with endpoints:
- `POST /upload` - Create new upload (returns 104 + 201)
- `PATCH /uploads/{token}` - Resume/append data
- `HEAD /uploads/{token}` - Get upload status
- `DELETE /uploads/{token}` - Cancel upload

### 3. Run the iOS App

1. Open `App/ResumableUpload.xcodeproj` in Xcode
2. Run on the iOS Simulator
3. Drag and drop a video file onto the simulator to add it to the photo library
4. Select a video and tap "Upload Video"

## Protocol Details

This implementation uses:
- `Upload-Draft-Interop-Version: 6`
- `Upload-Complete: ?1` (boolean structured field)
- `Upload-Offset` for resumption position
- `Upload-Length` for total upload size

## References

- [IETF Draft: Resumable Uploads](https://datatracker.ietf.org/doc/draft-ietf-httpbis-resumable-upload/)
- [Apple: Building a Resumable Upload Server with SwiftNIO](https://developer.apple.com/documentation/foundation/url_loading_system/building_a_resumable_upload_server_with_swiftnio)
