import Combine
import CoreLocation
import Foundation
import MapKit
import Network
import UIKit

// MARK: - 网络连接状态实时监听（支持离线模式自动切换）

@MainActor
final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()

    @Published private(set) var isOnline: Bool = true
    @Published private(set) var interfaceSummary: String = "在线"

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.weiweng.qunaer.networkmonitor", qos: .utility)

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let summary: String
            if !online {
                summary = "已离线"
            } else if path.usesInterfaceType(.wifi) {
                summary = "Wi-Fi"
            } else if path.usesInterfaceType(.cellular) {
                summary = "蜂窝网络"
            } else if path.usesInterfaceType(.wiredEthernet) {
                summary = "有线网络"
            } else {
                summary = "在线"
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isOnline = online
                self.interfaceSummary = summary
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}

// MARK: - 离线缓存数据结构

struct CachedCoordinate: Codable, Sendable {
    let latitude: Double
    let longitude: Double

    init(_ coord: CLLocationCoordinate2D) {
        self.latitude = coord.latitude
        self.longitude = coord.longitude
    }

    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct CachedRouteLeg: Codable, Sendable {
    let key: String
    let coordinates: [CachedCoordinate]
    let distanceMeters: Double
    let expectedTravelTime: Double?
    let savedAt: Date

    func makePolyline() -> MKPolyline? {
        guard coordinates.count >= 2 else { return nil }
        let coords = coordinates.map(\.clCoordinate)
        return MKPolyline(coordinates: coords, count: coords.count)
    }

    static func from(
        key: String,
        polyline: MKPolyline?,
        distanceMeters: Double,
        expectedTravelTime: Double?
    ) -> CachedRouteLeg {
        var coords: [CachedCoordinate] = []
        if let polyline, polyline.pointCount >= 2 {
            let count = polyline.pointCount
            var rawCoords = Array(repeating: CLLocationCoordinate2D(), count: count)
            polyline.getCoordinates(&rawCoords, range: NSRange(location: 0, length: count))
            // 轻量抽稀，单段最多保留 260 个坐标点，控制磁盘体积在几 KB 内
            let step = max(1, count / 260)
            var idx = 0
            while idx < count {
                coords.append(CachedCoordinate(rawCoords[idx]))
                idx += step
            }
            if let last = rawCoords.last, coords.last?.latitude != last.latitude || coords.last?.longitude != last.longitude {
                coords.append(CachedCoordinate(last))
            }
        }
        return CachedRouteLeg(
            key: key,
            coordinates: coords,
            distanceMeters: distanceMeters,
            expectedTravelTime: expectedTravelTime,
            savedAt: .now
        )
    }
}

struct OfflineCacheStats: Sendable {
    let weatherBytes: Int64
    let weatherCount: Int
    let routeBytes: Int64
    let routeCount: Int
    let mapSnapshotBytes: Int64
    let mapSnapshotCount: Int
    let urlCacheBytes: Int64
    let lastUpdatedAt: Date?

    static let empty = OfflineCacheStats(
        weatherBytes: 0,
        weatherCount: 0,
        routeBytes: 0,
        routeCount: 0,
        mapSnapshotBytes: 0,
        mapSnapshotCount: 0,
        urlCacheBytes: 0,
        lastUpdatedAt: nil
    )

    private static let byteFormatterLock = NSLock()
    private static let sharedByteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter
    }()

    var totalBytes: Int64 {
        weatherBytes + routeBytes + mapSnapshotBytes + urlCacheBytes
    }

    var formattedTotal: String {
        Self.formatBytes(totalBytes)
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 KB" }
        byteFormatterLock.lock()
        defer { byteFormatterLock.unlock() }
        return sharedByteFormatter.string(fromByteCount: bytes)
    }
}

private final class CachedRouteLegBox: NSObject {
    let leg: CachedRouteLeg
    init(_ leg: CachedRouteLeg) {
        self.leg = leg
    }
}

// MARK: - 离线缓存管理器（天气 / 驾车路线 / 轻量地图快照 / 一键清理）

final class OfflineCacheManager: @unchecked Sendable {
    static let shared = OfflineCacheManager()

    static let autoCacheEnabledKey = "qunaer.offline.autoCacheEnabled"
    private static let lastPreCacheTimestampKey = "qunaer.offline.lastPreCacheTimestamp"

    private let fileManager = FileManager.default
    private let rootDirectory: URL
    private let weatherDirectory: URL
    private let routesDirectory: URL
    private let snapshotsDirectory: URL
    private let ioQueue = DispatchQueue(label: "com.weiweng.qunaer.offlinecache", qos: .utility)

    // 复用编码器/解码器（仅在 ioQueue 串行队列内使用，零重复分配）
    private let jsonEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private let jsonDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    // 内存二级缓存，避免重复磁盘读取与 JPEG 重复解码
    private let snapshotMemoryCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 24
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    private let routeMemoryCache: NSCache<NSString, CachedRouteLegBox> = {
        let cache = NSCache<NSString, CachedRouteLegBox>()
        cache.countLimit = 100
        return cache
    }()

    private var memoryWarningToken: NSObjectProtocol?

    var isAutoCacheEnabled: Bool {
        if UserDefaults.standard.object(forKey: Self.autoCacheEnabledKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: Self.autoCacheEnabledKey)
    }

    var lastPreCacheDate: Date? {
        let ts = UserDefaults.standard.double(forKey: Self.lastPreCacheTimestampKey)
        return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
    }

    private init() {
        let baseCache = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        self.rootDirectory = baseCache.appendingPathComponent("WhereToGoOfflineCache", isDirectory: true)
        self.weatherDirectory = rootDirectory.appendingPathComponent("weather", isDirectory: true)
        self.routesDirectory = rootDirectory.appendingPathComponent("routes", isDirectory: true)
        self.snapshotsDirectory = rootDirectory.appendingPathComponent("map_snapshots", isDirectory: true)
        ensureDirectoriesExist()

        memoryWarningToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.snapshotMemoryCache.removeAllObjects()
            self?.routeMemoryCache.removeAllObjects()
        }
    }

    deinit {
        if let memoryWarningToken {
            NotificationCenter.default.removeObserver(memoryWarningToken)
        }
    }

    private func ensureDirectoriesExist() {
        for dir in [rootDirectory, weatherDirectory, routesDirectory, snapshotsDirectory] {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    private func safeFilename(from key: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let cleaned = key.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let str = String(cleaned)
        return str.isEmpty ? "item" : str
    }

    // MARK: - 天气缓存

    func saveWeatherReport(_ report: TripWeatherReport) {
        guard isAutoCacheEnabled else { return }
        let fileURL = weatherDirectory.appendingPathComponent("\(safeFilename(from: report.stop.id)).json")
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.ensureDirectoriesExist()
            if let data = try? self.jsonEncoder.encode(report) {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

    func loadWeatherReport(for stopID: String) -> TripWeatherReport? {
        let fileURL = weatherDirectory.appendingPathComponent("\(safeFilename(from: stopID)).json")
        return ioQueue.sync {
            guard let data = try? Data(contentsOf: fileURL) else { return nil }
            guard let decoded = try? self.jsonDecoder.decode(TripWeatherReport.self, from: data) else { return nil }
            return decoded.markedAsOfflineCache()
        }
    }

    func loadWeatherReportAsync(for stopID: String) async -> TripWeatherReport? {
        let fileURL = weatherDirectory.appendingPathComponent("\(safeFilename(from: stopID)).json")
        return await withCheckedContinuation { continuation in
            ioQueue.async { [weak self] in
                guard let self,
                      let data = try? Data(contentsOf: fileURL),
                      let decoded = try? self.jsonDecoder.decode(TripWeatherReport.self, from: data) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: decoded.markedAsOfflineCache())
            }
        }
    }

    // MARK: - 路线折线与耗时缓存

    func saveRouteLeg(_ leg: CachedRouteLeg) {
        guard isAutoCacheEnabled else { return }
        routeMemoryCache.setObject(CachedRouteLegBox(leg), forKey: leg.key as NSString)
        let fileURL = routesDirectory.appendingPathComponent("\(safeFilename(from: leg.key)).json")
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.ensureDirectoriesExist()
            if let data = try? self.jsonEncoder.encode(leg) {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

    func loadRouteLeg(key: String) -> CachedRouteLeg? {
        if let cached = routeMemoryCache.object(forKey: key as NSString) {
            return cached.leg
        }
        let fileURL = routesDirectory.appendingPathComponent("\(safeFilename(from: key)).json")
        return ioQueue.sync {
            guard let data = try? Data(contentsOf: fileURL),
                  let decoded = try? self.jsonDecoder.decode(CachedRouteLeg.self, from: data) else {
                return nil
            }
            self.routeMemoryCache.setObject(CachedRouteLegBox(decoded), forKey: key as NSString)
            return decoded
        }
    }

    func loadRouteLegAsync(key: String) async -> CachedRouteLeg? {
        if let cached = routeMemoryCache.object(forKey: key as NSString) {
            return cached.leg
        }
        let fileURL = routesDirectory.appendingPathComponent("\(safeFilename(from: key)).json")
        return await withCheckedContinuation { continuation in
            ioQueue.async { [weak self] in
                guard let self,
                      let data = try? Data(contentsOf: fileURL),
                      let decoded = try? self.jsonDecoder.decode(CachedRouteLeg.self, from: data) else {
                    continuation.resume(returning: nil)
                    return
                }
                self.routeMemoryCache.setObject(CachedRouteLegBox(decoded), forKey: key as NSString)
                continuation.resume(returning: decoded)
            }
        }
    }

    // MARK: - 轻量离线地图快照缓存

    func hasMapSnapshot(key: String) -> Bool {
        if snapshotMemoryCache.object(forKey: key as NSString) != nil {
            return true
        }
        let fileURL = snapshotsDirectory.appendingPathComponent("\(safeFilename(from: key)).jpg")
        return fileManager.fileExists(atPath: fileURL.path)
    }

    func saveMapSnapshot(_ image: UIImage, key: String) {
        guard isAutoCacheEnabled else { return }
        let pixelCost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        snapshotMemoryCache.setObject(image, forKey: key as NSString, cost: max(pixelCost, 4096))
        let fileURL = snapshotsDirectory.appendingPathComponent("\(safeFilename(from: key)).jpg")
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.ensureDirectoriesExist()
            if let data = image.jpegData(compressionQuality: 0.72) {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

    func loadMapSnapshot(key: String) -> UIImage? {
        if let cached = snapshotMemoryCache.object(forKey: key as NSString) {
            return cached
        }
        let fileURL = snapshotsDirectory.appendingPathComponent("\(safeFilename(from: key)).jpg")
        return ioQueue.sync {
            guard let data = try? Data(contentsOf: fileURL),
                  let image = UIImage(data: data) else {
                return nil
            }
            let pixelCost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            self.snapshotMemoryCache.setObject(image, forKey: key as NSString, cost: max(pixelCost, 4096))
            return image
        }
    }

    func loadMapSnapshotAsync(key: String) async -> UIImage? {
        if let cached = snapshotMemoryCache.object(forKey: key as NSString) {
            return cached
        }
        let fileURL = snapshotsDirectory.appendingPathComponent("\(safeFilename(from: key)).jpg")
        return await withCheckedContinuation { continuation in
            ioQueue.async { [weak self] in
                guard let self,
                      let data = try? Data(contentsOf: fileURL),
                      let image = UIImage(data: data) else {
                    continuation.resume(returning: nil)
                    return
                }
                let pixelCost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
                self.snapshotMemoryCache.setObject(image, forKey: key as NSString, cost: max(pixelCost, 4096))
                continuation.resume(returning: image)
            }
        }
    }

    func generateAndCacheSnapshot(
        region: MKCoordinateRegion,
        key: String,
        size: CGSize = CGSize(width: 720, height: 480)
    ) async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.region = region
        options.size = size
        options.mapType = .standard
        options.showsBuildings = false

        let snapshotter = MKMapSnapshotter(options: options)
        do {
            let snapshot = try await snapshotter.start()
            saveMapSnapshot(snapshot.image, key: key)
            return snapshot.image
        } catch {
            return nil
        }
    }

    // MARK: - 缓存统计与一键清除

    func computeStats() -> OfflineCacheStats {
        ioQueue.sync {
            computeStatsLocked()
        }
    }

    func computeStatsAsync() async -> OfflineCacheStats {
        await withCheckedContinuation { continuation in
            ioQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: .empty)
                    return
                }
                continuation.resume(returning: self.computeStatsLocked())
            }
        }
    }

    private func computeStatsLocked() -> OfflineCacheStats {
        let weather = folderSizeAndCount(weatherDirectory)
        let routes = folderSizeAndCount(routesDirectory)
        let snapshots = folderSizeAndCount(snapshotsDirectory)
        let urlBytes = Int64(URLCache.shared.currentDiskUsage)

        return OfflineCacheStats(
            weatherBytes: weather.bytes,
            weatherCount: weather.count,
            routeBytes: routes.bytes,
            routeCount: routes.count,
            mapSnapshotBytes: snapshots.bytes,
            mapSnapshotCount: snapshots.count,
            urlCacheBytes: urlBytes,
            lastUpdatedAt: lastPreCacheDate
        )
    }

    func clearAllCache() async {
        snapshotMemoryCache.removeAllObjects()
        routeMemoryCache.removeAllObjects()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            ioQueue.async { [weak self] in
                guard let self else {
                    continuation.resume()
                    return
                }
                for dir in [self.weatherDirectory, self.routesDirectory, self.snapshotsDirectory] {
                    if let items = try? self.fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                        for url in items {
                            try? self.fileManager.removeItem(at: url)
                        }
                    }
                }
                UserDefaults.standard.removeObject(forKey: Self.lastPreCacheTimestampKey)
                continuation.resume()
            }
        }
        URLCache.shared.removeAllCachedResponses()
        ImageStorageService.clearMemoryCaches()
        await TripWeatherService.shared.clearMemoryCache()
    }

    private func folderSizeAndCount(_ directory: URL) -> (bytes: Int64, count: Int) {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return (0, 0)
        }
        var total: Int64 = 0
        var count = 0
        for url in urls {
            if let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true {
                total += Int64(values.fileSize ?? 0)
                count += 1
            }
        }
        return (total, count)
    }

    // MARK: - 一键预缓存行程离线包（天气 + 路线 + 轻量地图快照）

    struct PrecacheSummary: Sendable {
        let cachedWeatherCount: Int
        let cachedRouteLegCount: Int
        let cachedSnapshotCount: Int
    }

    @MainActor
    func precacheTrips(
        _ trips: [Trip],
        progressHandler: @escaping @MainActor (Double, String) -> Void
    ) async -> PrecacheSummary {
        guard !trips.isEmpty else {
            progressHandler(1.0, "暂无可缓存的行程")
            return PrecacheSummary(cachedWeatherCount: 0, cachedRouteLegCount: 0, cachedSnapshotCount: 0)
        }

        // 确保开启缓存写入
        UserDefaults.standard.set(true, forKey: Self.autoCacheEnabledKey)

        var weatherJobs: [(stop: TripWeatherStop, start: Date, end: Date)] = []
        var routeJobs: [(key: String, start: CLLocationCoordinate2D, end: CLLocationCoordinate2D)] = []
        var snapshotJobs: [(key: String, region: MKCoordinateRegion)] = []

        for trip in trips {
            let stops = Array(TripWeatherService.weatherStops(for: trip).prefix(8))
            for stop in stops {
                weatherJobs.append((stop, trip.startDate, trip.endDate))
            }

            let corePlaces = trip.places
                .filter { $0.validCoordinate != nil && ($0.category == .transport || $0.category == .hotel || $0.category == .attraction) }
                .sorted { lhs, rhs in
                    switch (lhs.visitDate, rhs.visitDate) {
                    case let (l?, r?): return l != r ? l < r : lhs.createdAt < rhs.createdAt
                    case (_?, nil): return true
                    case (nil, _?): return false
                    case (nil, nil): return lhs.createdAt < rhs.createdAt
                    }
                }

            let legLimit = min(max(corePlaces.count - 1, 0), 16)
            for idx in 0..<legLimit {
                guard let sCoord = corePlaces[idx].validCoordinate,
                      let eCoord = corePlaces[idx + 1].validCoordinate else { continue }
                let key = "\(corePlaces[idx].id.uuidString)->\(corePlaces[idx + 1].id.uuidString)"
                routeJobs.append((key, sCoord, eCoord))
            }

            let allCoords = corePlaces.compactMap(\.validCoordinate)
            if allCoords.count >= 2 {
                snapshotJobs.append((
                    key: "trip_overview_\(trip.id.uuidString)",
                    region: Self.boundingRegion(for: allCoords)
                ))
            }
            for place in corePlaces.prefix(6) {
                guard let coord = place.validCoordinate else { continue }
                snapshotJobs.append((
                    key: "place_\(place.id.uuidString)",
                    region: MKCoordinateRegion(center: coord, latitudinalMeters: 2600, longitudinalMeters: 2600)
                ))
            }
        }

        let totalSteps = max(weatherJobs.count + routeJobs.count + snapshotJobs.count, 1)
        var completed = 0
        var cachedWeather = 0
        var cachedRoutes = 0
        var cachedSnapshots = 0

        for job in weatherJobs {
            progressHandler(Double(completed) / Double(totalSteps), "正在缓存天气：\(job.stop.name)…")
            if let _ = try? await TripWeatherService.shared.fetchReport(
                for: job.stop,
                tripStartDate: job.start,
                tripEndDate: job.end,
                forceRefresh: true
            ) {
                cachedWeather += 1
            }
            completed += 1
        }

        for job in routeJobs {
            progressHandler(Double(completed) / Double(totalSteps), "正在缓存驾车路线（\(cachedRoutes + 1)/\(routeJobs.count)）…")
            if loadRouteLeg(key: job.key) != nil {
                cachedRoutes += 1
                completed += 1
                continue
            }
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: job.start))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: job.end))
            request.transportType = .automobile

            if let response = try? await MKDirections(request: request).calculate(),
               let route = response.routes.first {
                let leg = CachedRouteLeg.from(
                    key: job.key,
                    polyline: route.polyline,
                    distanceMeters: route.distance,
                    expectedTravelTime: route.expectedTravelTime
                )
                saveRouteLeg(leg)
                cachedRoutes += 1
            }
            completed += 1
        }

        for job in snapshotJobs {
            progressHandler(Double(completed) / Double(totalSteps), "正在生成离线地图快照（\(cachedSnapshots + 1)/\(snapshotJobs.count)）…")
            if await generateAndCacheSnapshot(region: job.region, key: job.key) != nil {
                cachedSnapshots += 1
            }
            completed += 1
        }

        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastPreCacheTimestampKey)
        progressHandler(1.0, "离线缓存已完成")
        return PrecacheSummary(
            cachedWeatherCount: cachedWeather,
            cachedRouteLegCount: cachedRoutes,
            cachedSnapshotCount: cachedSnapshots
        )
    }

    private static func boundingRegion(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard let first = coordinates.first else { return MKCoordinateRegion() }
        var minLat = first.latitude
        var maxLat = first.latitude
        var minLon = first.longitude
        var maxLon = first.longitude
        for coord in coordinates {
            minLat = min(minLat, coord.latitude)
            maxLat = max(maxLat, coord.latitude)
            minLon = min(minLon, coord.longitude)
            maxLon = max(maxLon, coord.longitude)
        }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2.0, longitude: (minLon + maxLon) / 2.0),
            span: MKCoordinateSpan(
                latitudeDelta: max((maxLat - minLat) * 1.38, 0.05),
                longitudeDelta: max((maxLon - minLon) * 1.38, 0.05)
            )
        )
    }
}
