import SwiftUI

@MainActor
class ClipFormViewModel: ObservableObject {
    @Published var url: String = ""
    @Published var startTime: String = ""
    @Published var endTime: String = ""
    @Published var clipName: String = ""

    @Published var isSubmitting: Bool = false
    @Published var showError: Bool = false
    @Published var showSuccess: Bool = false
    @Published var errorMessage: String = ""
    @Published var pendingCount: Int = 0

    private let iCloudManager = iCloudManager.shared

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

    func updatePendingCount() {
        pendingCount = iCloudManager.getPendingClipsCount()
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
            try iCloudManager.saveClipRequest(request)
            clearForm()
            updatePendingCount()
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
