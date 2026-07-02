import Foundation
import SwiftData

@MainActor
enum TripModulePreviewData {
    static let container: ModelContainer = {
        try! SampleDataFactory.makeInMemoryContainer()
    }()

    static let trip: Trip = {
        let trips = try! container.mainContext.fetch(FetchDescriptor<Trip>())
        return trips[0]
    }()
}
