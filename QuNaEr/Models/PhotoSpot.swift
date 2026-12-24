import CoreLocation
import Foundation
import SwiftData

enum PhotoSpotMode: String, CaseIterable, Codable, Identifiable {
    case landscape
    case portrait
    case both

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .landscape:
            "风光"
        case .portrait:
            "人像"
        case .both:
            "通用"
        }
    }

    var systemImage: String {
        switch self {
        case .landscape:
            "mountain.2.fill"
        case .portrait:
            "person.crop.rectangle.fill"
        case .both:
            "camera.aperture"
        }
    }
}

enum PhotoSpotStatus: String, CaseIterable, Codable, Identifiable {
    case wantToGo
    case shot

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .wantToGo:
            "想去"
        case .shot:
            "已拍"
        }
    }

    var systemImage: String {
        switch self {
        case .wantToGo:
            "bookmark.fill"
        case .shot:
            "checkmark.seal.fill"
        }
    }
}

@Model
final class PhotoSpot {
    @Attribute(.unique) var id: UUID
    var name: String
    var modeRaw: String
    var statusRaw: String
    var latitude: Double
    var longitude: Double
    var address: String
    var focalLengthMM: Double?
    var aperture: Double?
    var exposureTime: String?
    var iso: Int?
    var bestLightHint: String
    var notes: String
    var imageFileName: String?
    var thumbnailURL: String?
    var sourceURL: String?
    var sourceProvider: String
    var capturedAt: Date?
    var tripID: UUID?
    var createdAt: Date
    var updatedAt: Date

    var mode: PhotoSpotMode {
        get { PhotoSpotMode(rawValue: modeRaw) ?? .landscape }
        set { modeRaw = newValue.rawValue }
    }

    var status: PhotoSpotStatus {
        get { PhotoSpotStatus(rawValue: statusRaw) ?? .wantToGo }
        set { statusRaw = newValue.rawValue }
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var coordinateText: String {
        String(format: "%.6f, %.6f", latitude, longitude)
    }

    var cameraMetaSummary: String? {
        var parts: [String] = []
        if let focalLengthMM {
            parts.append("\(Int(focalLengthMM.rounded()))mm")
        }
        if let aperture {
            parts.append(String(format: "f/%.1f", aperture))
        }
        if let exposureTime, !exposureTime.isEmpty {
            parts.append(exposureTime)
        }
        if let iso {
            parts.append("ISO \(iso)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    init(
        id: UUID = UUID(),
        name: String,
        mode: PhotoSpotMode = .landscape,
        status: PhotoSpotStatus = .wantToGo,
        latitude: Double,
        longitude: Double,
        address: String = "",
        focalLengthMM: Double? = nil,
        aperture: Double? = nil,
        exposureTime: String? = nil,
        iso: Int? = nil,
        bestLightHint: String = "",
        notes: String = "",
        imageFileName: String? = nil,
        thumbnailURL: String? = nil,
        sourceURL: String? = nil,
        sourceProvider: String = "manual",
        capturedAt: Date? = nil,
        tripID: UUID? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.modeRaw = mode.rawValue
        self.statusRaw = status.rawValue
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.focalLengthMM = focalLengthMM
        self.aperture = aperture
        self.exposureTime = exposureTime
        self.iso = iso
        self.bestLightHint = bestLightHint
        self.notes = notes
        self.imageFileName = imageFileName
        self.thumbnailURL = thumbnailURL
        self.sourceURL = sourceURL
        self.sourceProvider = sourceProvider
        self.capturedAt = capturedAt
        self.tripID = tripID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
