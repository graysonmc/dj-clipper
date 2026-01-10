import Foundation

enum ClipperError: LocalizedError {
    case iCloudUnavailable
    case invalidData
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .iCloudUnavailable:
            return "iCloud Drive is not available. Please enable iCloud Drive in Settings."
        case .invalidData:
            return "Failed to encode clip request."
        case .writeFailed:
            return "Failed to save clip request to iCloud."
        }
    }
}

class iCloudManager {
    static let shared = iCloudManager()

    private let fileManager = FileManager.default
    private let folderName = "DJ Clipper"
    private let queueFolder = "Queue"

    private init() {}

    private var iCloudDocumentsURL: URL? {
        fileManager.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents")
    }

    private var queueURL: URL? {
        iCloudDocumentsURL?
            .appendingPathComponent(folderName)
            .appendingPathComponent(queueFolder)
    }

    func saveClipRequest(_ request: ClipRequest) throws {
        guard let queueURL = queueURL else {
            throw ClipperError.iCloudUnavailable
        }

        // Create directory if needed
        try fileManager.createDirectory(
            at: queueURL,
            withIntermediateDirectories: true
        )

        let fileURL = queueURL.appendingPathComponent("\(request.id.uuidString).json")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted

        guard let data = try? encoder.encode(request) else {
            throw ClipperError.invalidData
        }

        do {
            try data.write(to: fileURL)
        } catch {
            throw ClipperError.writeFailed
        }
    }

    func getPendingClipsCount() -> Int {
        guard let queueURL = queueURL else { return 0 }

        let files = try? fileManager.contentsOfDirectory(
            at: queueURL,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "json" }

        return files?.count ?? 0
    }

    func isICloudAvailable() -> Bool {
        return iCloudDocumentsURL != nil
    }
}
