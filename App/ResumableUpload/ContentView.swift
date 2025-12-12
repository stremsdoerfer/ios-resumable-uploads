import SwiftUI
import PhotosUI

struct ContentView: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedVideoURL: URL?
    @State private var isLoadingVideo = false
    @State private var uploadProgress: Double = 0
    @State private var isUploading = false
    @State private var uploadStatus: String = ""
    @State private var uploader = VideoUploader()

    var body: some View {
        VStack(spacing: 20) {
            PhotosPicker(selection: $selectedItem, matching: .videos) {
                Label("Select Video", systemImage: "video.badge.plus")
                    .font(.headline)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }

            if isLoadingVideo {
                ProgressView("Loading video...")
                    .font(.caption)
            }

            if let url = selectedVideoURL {
                Text("Selected: \(url.lastPathComponent)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button(action: {
                    uploader.uploadVideo(fileURL: url)
                }) {
                    Label("Upload Video", systemImage: "icloud.and.arrow.up")
                        .font(.headline)
                        .padding()
                        .background(uploader.isUploading ? Color.gray : Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                }
                .disabled(uploader.isUploading)
            }

            if uploader.isUploading {
                VStack(spacing: 8) {
                    ProgressView(value: uploader.progress)
                        .progressViewStyle(.linear)
                    Text("\(Int(uploader.progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
            }

            if !uploader.statusMessage.isEmpty {
                Text(uploader.statusMessage)
                    .font(.caption)
                    .foregroundStyle(uploader.statusMessage.contains("Error") ? .red : .green)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .onChange(of: selectedItem) { oldValue, newValue in
            Task {
                if let item = newValue {
                    isLoadingVideo = true
                    selectedVideoURL = nil
                    if let url = try? await item.loadTransferable(type: VideoTransferable.self) {
                        selectedVideoURL = url.url
                        uploader.reset()
                    }
                    isLoadingVideo = false
                }
            }
        }
    }
}

// MARK: - Video Transferable

struct VideoTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let fileName = received.file.lastPathComponent
            let copyURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

            if FileManager.default.fileExists(atPath: copyURL.path) {
                try FileManager.default.removeItem(at: copyURL)
            }

            try FileManager.default.copyItem(at: received.file, to: copyURL)
            return Self(url: copyURL)
        }
    }
}


#Preview {
    ContentView()
}
