import SwiftUI
import Vision
import PhotosUI

@MainActor
class ClipFormViewModel: ObservableObject {
    @Published var url: String = ""
    @Published var startTime: String = ""
    @Published var endTime: String = ""
    @Published var clipName: String = ""

    @Published var startScreenshot: UIImage?
    @Published var endScreenshot: UIImage?
    @Published var isProcessingImage: Bool = false

    @Published var isSubmitting: Bool = false
    @Published var showError: Bool = false
    @Published var showSuccess: Bool = false
    @Published var errorMessage: String = ""
    @Published var pendingClips: [ClipRequest] = []

    private let cloudManager = iCloudManager.shared

    var pendingCount: Int {
        pendingClips.count
    }

    var isValid: Bool {
        isValidSoundCloudURL(url) &&
        isValidTime(startTime) &&
        isValidTime(endTime) &&
        !clipName.trimmingCharacters(in: .whitespaces).isEmpty &&
        isStartBeforeEnd
    }

    private var isStartBeforeEnd: Bool {
        guard let start = parseTime(startTime),
              let end = parseTime(endTime) else {
            return false
        }
        return start < end
    }

    func checkClipboard() {
        guard let clipboardString = UIPasteboard.general.string else { return }

        if isValidSoundCloudURL(clipboardString) && url.isEmpty {
            url = clipboardString
        }
    }

    func updatePendingClips() {
        pendingClips = cloudManager.getPendingClips()
    }

    func processStartScreenshot(_ image: UIImage) {
        startScreenshot = image
        isProcessingImage = true

        Task {
            if let time = await extractTimestamp(from: image) {
                await MainActor.run {
                    startTime = time
                    isProcessingImage = false
                }
            } else {
                await MainActor.run {
                    errorMessage = "Could not find timestamp in screenshot"
                    showError = true
                    isProcessingImage = false
                }
            }
        }
    }

    func processEndScreenshot(_ image: UIImage) {
        endScreenshot = image
        isProcessingImage = true

        Task {
            if let time = await extractTimestamp(from: image) {
                await MainActor.run {
                    endTime = time
                    isProcessingImage = false
                }
            } else {
                await MainActor.run {
                    errorMessage = "Could not find timestamp in screenshot"
                    showError = true
                    isProcessingImage = false
                }
            }
        }
    }

    private func extractTimestamp(from image: UIImage) async -> String? {
        guard let cgImage = image.cgImage else { return nil }

        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: nil)
                    return
                }

                // Pattern for timestamps like "17:13" or "1:17:13"
                let timePattern = #"\b\d{1,2}:\d{2}(:\d{2})?\b"#
                guard let regex = try? NSRegularExpression(pattern: timePattern) else {
                    continuation.resume(returning: nil)
                    return
                }

                // First pass: look for SoundCloud's "current | total" pattern
                // e.g., "17:13 1:11:56" - we want the FIRST timestamp (current position)
                for observation in observations {
                    guard let text = observation.topCandidates(1).first?.string else { continue }

                    let range = NSRange(text.startIndex..., in: text)
                    let matches = regex.matches(in: text, range: range)

                    // If we find TWO timestamps in the same text block, it's the playback display
                    // Return the first one (current position, not total duration)
                    if matches.count >= 2 {
                        let matchRange = Range(matches[0].range, in: text)!
                        let timestamp = String(text[matchRange])
                        continuation.resume(returning: timestamp)
                        return
                    }
                }

                // Second pass: find timestamps NOT in the status bar (top 15% of screen)
                // Vision coordinates: (0,0) is bottom-left, (1,1) is top-right
                // Status bar has HIGH Y values (> 0.85)
                for observation in observations {
                    let boundingBox = observation.boundingBox
                    if boundingBox.minY > 0.85 {
                        continue // Skip status bar area
                    }

                    guard let text = observation.topCandidates(1).first?.string else { continue }

                    let range = NSRange(text.startIndex..., in: text)
                    if let match = regex.firstMatch(in: text, range: range) {
                        let matchRange = Range(match.range, in: text)!
                        let timestamp = String(text[matchRange])
                        continuation.resume(returning: timestamp)
                        return
                    }
                }

                continuation.resume(returning: nil)
            }

            request.recognitionLevel = .accurate

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([request])
        }
    }

    func queueClip() {
        guard isValid else { return }

        isSubmitting = true

        let request = ClipRequest(
            url: url.trimmingCharacters(in: .whitespaces),
            startTime: startTime.trimmingCharacters(in: .whitespaces),
            endTime: endTime.trimmingCharacters(in: .whitespaces),
            clipName: clipName.trimmingCharacters(in: .whitespaces)
        )

        do {
            try cloudManager.saveClipRequest(request)
            clearForm()
            updatePendingClips()
            showSuccess = true
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }

        isSubmitting = false
    }

    private func clearForm() {
        url = ""
        startTime = ""
        endTime = ""
        clipName = ""
        startScreenshot = nil
        endScreenshot = nil
    }

    private func isValidSoundCloudURL(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString),
              let host = url.host?.lowercased() else {
            return false
        }
        return host.contains("soundcloud.com")
    }

    private func isValidTime(_ timeString: String) -> Bool {
        parseTime(timeString) != nil
    }

    private func parseTime(_ timeString: String) -> Int? {
        let trimmed = timeString.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: ":").compactMap { Int($0) }

        switch parts.count {
        case 2:
            // MM:SS
            let minutes = parts[0]
            let seconds = parts[1]
            guard minutes >= 0, seconds >= 0, seconds < 60 else { return nil }
            return minutes * 60 + seconds
        case 3:
            // HH:MM:SS
            let hours = parts[0]
            let minutes = parts[1]
            let seconds = parts[2]
            guard hours >= 0, minutes >= 0, minutes < 60, seconds >= 0, seconds < 60 else { return nil }
            return hours * 3600 + minutes * 60 + seconds
        default:
            return nil
        }
    }
}
