import Foundation
import ImageIO
import SwiftUI
import UIKit

enum ImageStorageService {
    private static let fileManager = FileManager.default
    private static let pathResolver = ImageStoragePathResolver()

    /// 全尺寸图片内存缓存（详情页等需要高清渲染的场景）
    private static let memoryCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 40
        cache.totalCostLimit = 48 * 1024 * 1024 // 48 MB
        return cache
    }()

    /// ImageIO 硬件降采样缩略图内存缓存（列表、网格、封面卡片专用，内存占用降低 >95%）
    private static let thumbnailCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 180
        cache.totalCostLimit = 24 * 1024 * 1024 // 24 MB
        return cache
    }()

    /// 注册系统内存警告监听，防止重度相册浏览触发 iOS Jetsam 闪退
    private static let memoryWarningObserver: NSObjectProtocol = {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { _ in
            memoryCache.removeAllObjects()
            thumbnailCache.removeAllObjects()
        }
    }()

    private static func registerMemoryWarningObserverIfNeeded() {
        _ = memoryWarningObserver
    }

    static func saveImage(_ image: UIImage, compressionQuality: CGFloat = 0.85) throws -> String {
        registerMemoryWarningObserverIfNeeded()
        try ensureImagesDirectoryExists()

        let fileName = pathResolver.makeImageFileName()
        let url = imageURL(fileName: fileName)
        let clampedQuality = min(max(compressionQuality, 0), 1)

        guard let data = image.jpegData(compressionQuality: clampedQuality) else {
            throw ImageStorageError.jpegEncodingFailed
        }

        try data.write(to: url, options: [.atomic])
        let pixelCost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        memoryCache.setObject(image, forKey: fileName as NSString, cost: max(pixelCost, data.count))
        return fileName
    }

    /// 兼容旧调用的同步加载（优先命中内存缓存）
    static func loadImage(fileName: String) -> UIImage? {
        registerMemoryWarningObserverIfNeeded()
        let trimmedFileName = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFileName.isEmpty else {
            return nil
        }

        let cacheKey = trimmedFileName as NSString
        if let cached = memoryCache.object(forKey: cacheKey) {
            return cached
        }

        for url in candidateURLs(for: trimmedFileName) {
            if let image = UIImage(contentsOfFile: url.path) {
                let pixelCost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
                memoryCache.setObject(image, forKey: cacheKey, cost: pixelCost)
                return image
            }
        }

        return nil
    }

    /// O(1) 同步检查内存缓存（供 SwiftUI 视图零闪烁秒出，不触碰磁盘）
    static func cachedImage(fileName: String, maxPixelSize: CGFloat? = nil) -> UIImage? {
        registerMemoryWarningObserverIfNeeded()
        let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let maxPixelSize, maxPixelSize > 0 {
            let bucket = Int(maxPixelSize.rounded())
            let thumbKey = "\(trimmed)#\(bucket)" as NSString
            if let thumb = thumbnailCache.object(forKey: thumbKey) {
                return thumb
            }
        }
        return memoryCache.object(forKey: trimmed as NSString)
    }

    /// 后台线程异步加载与 ImageIO 硬件降采样（零主线程阻塞，显著降低内存与滑动掉帧）
    static func loadImageAsync(fileName: String, maxPixelSize: CGFloat? = nil) async -> UIImage? {
        registerMemoryWarningObserverIfNeeded()
        let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let cached = cachedImage(fileName: trimmed, maxPixelSize: maxPixelSize) {
            return cached
        }

        let urls = candidateURLs(for: trimmed)
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            for url in urls {
                guard FileManager.default.fileExists(atPath: url.path) else { continue }

                if let maxPixelSize, maxPixelSize > 0,
                   let downsampled = Self.downsampleImage(at: url, maxPixelSize: maxPixelSize) {
                    let bucket = Int(maxPixelSize.rounded())
                    let thumbKey = "\(trimmed)#\(bucket)" as NSString
                    let pixelCost = Int(downsampled.size.width * downsampled.size.height * downsampled.scale * downsampled.scale * 4)
                    thumbnailCache.setObject(downsampled, forKey: thumbKey, cost: max(pixelCost, 4096))
                    return downsampled
                }

                if let image = UIImage(contentsOfFile: url.path) {
                    let pixelCost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
                    memoryCache.setObject(image, forKey: trimmed as NSString, cost: max(pixelCost, 4096))
                    return image
                }
            }
            return nil
        }.value
    }

    /// 使用 ImageIO 直接解码目标像素尺寸缩略图，避免 12MP 照片整张解压成 48MB RGBA 位图
    private static func downsampleImage(at url: URL, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize)
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    static func deleteImage(fileName: String) throws {
        let trimmedFileName = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFileName.isEmpty else {
            return
        }

        memoryCache.removeObject(forKey: trimmedFileName as NSString)
        thumbnailCache.removeAllObjects()
        let url = imageURL(fileName: trimmedFileName)

        guard fileManager.fileExists(atPath: url.path) else {
            return
        }

        try fileManager.removeItem(at: url)
    }

    static func deleteImages(fileNames: [String]) throws {
        let uniqueFileNames = Set(
            fileNames
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )

        for fileName in uniqueFileNames {
            try deleteImage(fileName: fileName)
        }
    }

    static func clearMemoryCaches() {
        memoryCache.removeAllObjects()
        thumbnailCache.removeAllObjects()
    }

    static func imageURL(fileName: String) -> URL {
        pathResolver.imageURL(fileName: fileName)
    }

    private static func ensureImagesDirectoryExists() throws {
        try fileManager.createDirectory(
            at: pathResolver.imagesDirectoryURL,
            withIntermediateDirectories: true
        )
    }

    private static func candidateURLs(for fileName: String) -> [URL] {
        pathResolver.candidateURLs(fileName: fileName)
    }
}

// MARK: - 通用异步降采样本地图片视图（零主线程卡顿 + 滚出屏幕自动取消任务）

struct LocalAsyncImage<Placeholder: View>: View {
    let fileName: String
    let maxPixelSize: CGFloat
    let contentMode: ContentMode
    private let placeholder: () -> Placeholder

    @State private var loadedImage: UIImage?

    init(
        fileName: String,
        maxPixelSize: CGFloat = 520,
        contentMode: ContentMode = .fill,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.fileName = fileName
        self.maxPixelSize = maxPixelSize
        self.contentMode = contentMode
        self.placeholder = placeholder
        _loadedImage = State(initialValue: ImageStorageService.cachedImage(fileName: fileName, maxPixelSize: maxPixelSize))
    }

    var body: some View {
        Group {
            if let image = loadedImage ?? ImageStorageService.cachedImage(fileName: fileName, maxPixelSize: maxPixelSize) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder()
            }
        }
        .task(id: "\(fileName)#\(Int(maxPixelSize))") {
            if let cached = ImageStorageService.cachedImage(fileName: fileName, maxPixelSize: maxPixelSize) {
                if loadedImage !== cached {
                    loadedImage = cached
                }
                return
            }
            let image = await ImageStorageService.loadImageAsync(fileName: fileName, maxPixelSize: maxPixelSize)
            if !Task.isCancelled {
                loadedImage = image
            }
        }
    }
}

enum ImageStorageError: Error {
    case jpegEncodingFailed
}

struct ImageStoragePathResolver {
    private let fileManager: FileManager
    private let baseDirectoryURL: URL
    private let imagesDirectoryName: String

    init(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil,
        imagesDirectoryName: String = "images"
    ) {
        self.fileManager = fileManager
        self.baseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL(fileManager: fileManager)
        self.imagesDirectoryName = imagesDirectoryName
    }

    var imagesDirectoryURL: URL {
        baseDirectoryURL.appendingPathComponent(imagesDirectoryName, isDirectory: true)
    }

    func makeImageFileName(id: UUID = UUID()) -> String {
        "\(id.uuidString).jpg"
    }

    func imageURL(fileName: String) -> URL {
        imagesDirectoryURL.appendingPathComponent(safeFileName(from: fileName))
    }

    func candidateURLs(fileName: String) -> [URL] {
        let safeFileName = safeFileName(from: fileName)
        var urls = [
            imageURL(fileName: safeFileName)
        ]

        if let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first {
            urls.append(documentsURL.appendingPathComponent(safeFileName))
            urls.append(
                documentsURL
                    .appendingPathComponent(imagesDirectoryName, isDirectory: true)
                    .appendingPathComponent(safeFileName)
            )
        }

        return urls
    }

    func safeFileName(from fileName: String) -> String {
        URL(fileURLWithPath: fileName.trimmingCharacters(in: .whitespacesAndNewlines)).lastPathComponent
    }

    private static func defaultBaseDirectoryURL(fileManager: FileManager) -> URL {
        if let applicationSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return applicationSupportURL
        }

        return fileManager.temporaryDirectory
    }
}
