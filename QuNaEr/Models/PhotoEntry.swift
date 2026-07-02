import Foundation
import SwiftData

@Model
final class PhotoEntry {
    @Attribute(.unique) var id: UUID
    var title: String
    var imageFileName: String
    var capturedAt: Date
    var latitude: Double?
    var longitude: Double?
    var notes: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        imageFileName: String,
        capturedAt: Date = .now,
        latitude: Double? = nil,
        longitude: Double? = nil,
        notes: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.imageFileName = imageFileName
        self.capturedAt = capturedAt
        self.latitude = latitude
        self.longitude = longitude
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

