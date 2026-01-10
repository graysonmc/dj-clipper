import Foundation

struct ClipRequest: Codable, Identifiable {
    let id: UUID
    let url: String
    let startTime: String
    let endTime: String
    let clipName: String
    let createdAt: Date

    init(url: String, startTime: String, endTime: String, clipName: String) {
        self.id = UUID()
        self.url = url
        self.startTime = startTime
        self.endTime = endTime
        self.clipName = clipName
        self.createdAt = Date()
    }
}
