import SwiftUI
import PhotosUI

struct ScreenshotPickerRow: View {
    let title: String
    let time: String
    let image: UIImage?
    let isProcessing: Bool

    var body: some View {
        HStack {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 60, height: 60)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundColor(.gray)
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .fontWeight(.medium)
                if time.isEmpty {
                    Text("Tap to select screenshot")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text(time)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.orange)
                }
            }

            Spacer()

            if isProcessing {
                ProgressView()
            }
        }
    }
}

struct PendingClipRow: View {
    let clip: ClipRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(clip.clipName)
                .fontWeight(.medium)
            Text("\(clip.startTime) - \(clip.endTime)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct ScreenshotPickerSection: View {
    let title: String
    let time: String
    let image: UIImage?
    let isProcessing: Bool
    @Binding var selectedItem: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $selectedItem, matching: .screenshots) {
            ScreenshotPickerRow(
                title: title,
                time: time,
                image: image,
                isProcessing: isProcessing
            )
        }
        .buttonStyle(.plain)
    }
}

struct ContentView: View {
    @StateObject private var viewModel = ClipFormViewModel()
    @Environment(\.scenePhase) var scenePhase

    @State private var startPhotoItem: PhotosPickerItem?
    @State private var endPhotoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                urlSection
                screenshotsSection
                clipNameSection
                queueButtonSection
                pendingClipsSection
            }
            .navigationTitle("DJ Clipper")
            .onAppear {
                viewModel.checkClipboard()
                viewModel.updatePendingClips()
            }
            .onChange(of: scenePhase) { newPhase in
                if newPhase == .active {
                    viewModel.checkClipboard()
                    viewModel.updatePendingClips()
                }
            }
            .onChange(of: startPhotoItem) { newItem in
                loadImage(from: newItem, isStart: true)
            }
            .onChange(of: endPhotoItem) { newItem in
                loadImage(from: newItem, isStart: false)
            }
            .refreshable {
                viewModel.updatePendingClips()
            }
            .alert("Error", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage)
            }
            .alert("Success", isPresented: $viewModel.showSuccess) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Clip queued! It will be processed when you open your Mac.")
            }
        }
    }

    private var urlSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("SoundCloud URL")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("https://soundcloud.com/...", text: $viewModel.url)
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
            }
        } footer: {
            Text("Copy a SoundCloud link and it will auto-fill")
        }
    }

    private var screenshotsSection: some View {
        Section("Screenshots") {
            ScreenshotPickerSection(
                title: "Start Time",
                time: viewModel.startTime,
                image: viewModel.startScreenshot,
                isProcessing: viewModel.isProcessingImage,
                selectedItem: $startPhotoItem
            )

            ScreenshotPickerSection(
                title: "End Time",
                time: viewModel.endTime,
                image: viewModel.endScreenshot,
                isProcessing: viewModel.isProcessingImage,
                selectedItem: $endPhotoItem
            )
        }
    }

    private var clipNameSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Clip Name")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("That insane drop", text: $viewModel.clipName)
            }
        }
    }

    private var queueButtonSection: some View {
        Section {
            Button(action: viewModel.queueClip) {
                HStack {
                    Spacer()
                    if viewModel.isSubmitting {
                        ProgressView()
                    } else {
                        Text("Queue Clip")
                            .fontWeight(.semibold)
                    }
                    Spacer()
                }
            }
            .disabled(!viewModel.isValid || viewModel.isSubmitting || viewModel.isProcessingImage)
        }
    }

    @ViewBuilder
    private var pendingClipsSection: some View {
        if !viewModel.pendingClips.isEmpty {
            Section {
                HStack {
                    Image(systemName: "clock")
                        .foregroundColor(.orange)
                    Text("\(viewModel.pendingCount) clip\(viewModel.pendingCount == 1 ? "" : "s") queued")
                        .fontWeight(.medium)
                }
            }

            Section("Pending Clips") {
                ForEach(viewModel.pendingClips) { clip in
                    PendingClipRow(clip: clip)
                }
            }
        }
    }

    private func loadImage(from item: PhotosPickerItem?, isStart: Bool) {
        Task {
            if let data = try? await item?.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                if isStart {
                    viewModel.processStartScreenshot(image)
                } else {
                    viewModel.processEndScreenshot(image)
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
