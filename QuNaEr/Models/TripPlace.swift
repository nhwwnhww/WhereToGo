import CoreLocation
import Foundation
import SwiftData

@Model
final class TripPlace {
    @Attribute(.unique) var id: UUID
    var name: String
    var categoryRaw: String
    var address: String
    var latitude: Double?
    var longitude: Double?
    var visitDate: Date?
    var notes: String
    var sourceURL: String?
    var sourceProvider: String?
    var coordinateSource: String?
    var createdAt: Date
    var updatedAt: Date

    var category: TripPlaceCategory {
        get { TripPlaceCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var validCoordinate: CLLocationCoordinate2D? {
        guard
            let latitude,
            let longitude,
            (-90...90).contains(latitude),
            (-180...180).contains(longitude)
        else {
            return nil
        }

        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var hasValidCoordinate: Bool {
        validCoordinate != nil
    }

    init(
        id: UUID = UUID(),
        name: String,
        category: TripPlaceCategory = .other,
        address: String = "",
        latitude: Double? = nil,
        longitude: Double? = nil,
        visitDate: Date? = nil,
        notes: String = "",
        sourceURL: String? = nil,
        sourceProvider: String? = nil,
        coordinateSource: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.categoryRaw = category.rawValue
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.visitDate = visitDate
        self.notes = notes
        self.sourceURL = sourceURL
        self.sourceProvider = sourceProvider
        self.coordinateSource = coordinateSource
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
