# iOS Resumable Uploads

This repo demonstrates an issue with iOS resumable uploads using the [IETF Resumable Uploads protocol](https://datatracker.ietf.org/doc/draft-ietf-httpbis-resumable-upload/).

## The Issue

When uploading a video file from an iOS app using `URLSessionUploadTask`, the server correctly sends a `104 Upload Resumption Supported` response (received via `urlSession(_:task:didReceiveInformationalResponse:)`), but `cancelByProducingResumeData()` returns `nil`, making it impossible to resume uploads using the standard URLSession APIs.

## Setup

### 1. Start the Server

```bash
cd Server/resumable-upload-swift-server
swift run
```

### 2. Run the iOS App

1. Open `App/ResumableUpload.xcodeproj` in Xcode
2. Run on the iOS Simulator (drag and drop a video file onto the simulator to add it to the photo library)
3. Select a video and tap "Upload Video"
4. Observe that `cancelByProducingResumeData()` returns `nil` in the console logs
