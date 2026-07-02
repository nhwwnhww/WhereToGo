import SwiftUI
import SwiftData

@main
struct QuNaErApp: App {
    private let modelContainer: ModelContainer

    init() {
        do {
            modelContainer = try AppModelContainerFactory.makePersistentContainer()
        } catch {
            fatalError("Failed to create SwiftData model container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            AppLaunchView()
        }
        .modelContainer(modelContainer)
    }
}
