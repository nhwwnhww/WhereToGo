import SwiftUI
import SwiftData

@main
struct QuNaErApp: App {
    private let modelContainer: ModelContainer

    init() {
        // 统一配置有界内存/磁盘 URLCache，避免远程缩略图与气象/地质/生态接口重复拉取或磁盘无限增长
        URLCache.shared = URLCache(
            memoryCapacity: 24 * 1024 * 1024,  // 24 MB 内存缓存
            diskCapacity: 64 * 1024 * 1024,    // 64 MB 磁盘缓存
            diskPath: "WhereToGoURLCache"
        )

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
