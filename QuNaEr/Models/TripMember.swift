import Foundation
import SwiftData

@Model
final class TripMember {
    @Attribute(.unique) var id: UUID
    var tripID: UUID
    var name: String
    var isSelf: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        tripID: UUID,
        name: String,
        isSelf: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.tripID = tripID
        self.name = name
        self.isSelf = isSelf
        self.createdAt = createdAt
    }
}
