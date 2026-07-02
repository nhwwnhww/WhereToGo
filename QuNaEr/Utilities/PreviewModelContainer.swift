import SwiftData

enum PreviewModelContainer {
    @MainActor
    static let shared: ModelContainer = {
        do {
            return try SampleDataFactory.makeInMemoryContainer()
        } catch {
            fatalError("Failed to create preview SwiftData model container: \(error)")
        }
    }()
}
