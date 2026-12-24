import CoreLocation
import Foundation
import MapKit

struct NearbyPlaceItem: Identifiable, Equatable {
    let id: String
    let name: String
    let category: TripPlaceCategory
    let address: String
    let latitude: Double
    let longitude: Double
    let phoneNumber: String?
    let distanceMeters: Double?
    let sourceTag: String

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var formattedDistance: String? {
        guard let distanceMeters else { return nil }
        if distanceMeters < 1000 {
            return "\(Int(distanceMeters.rounded()))m"
        }
        return String(format: "%.1fkm", distanceMeters / 1000.0)
    }
}

struct PhotoSpotCandidate: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let mode: PhotoSpotMode
    let latitude: Double
    let longitude: Double
    let distanceMeters: Double?
    let thumbnailURL: String?
    let pageURL: String?
    let artist: String?
    let license: String?
    let description: String?
    let sourceProvider: String
    let shootingTip: String

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var formattedDistance: String? {
        guard let distanceMeters else { return nil }
        if distanceMeters < 1000 {
            return "\(Int(distanceMeters.rounded()))m"
        }
        return String(format: "%.1fkm", distanceMeters / 1000.0)
    }
}

enum NearbyPlaceService {
    /// 根据地图当前缩放级别决定搜索半径和硬性距离上限：
    /// - 本地/城市视图：默认搜索 30km，结果少时自动扩到 150km，硬上限 200km（绝不出现几千公里外的噪声点）
    /// - 放大到州/全澳级别（跨度 > 250km）：按当前可视区域动态放开半径
    static func effectiveSearchBounds(
        userLocation: CLLocationCoordinate2D,
        visibleRegion: MKCoordinateRegion?
    ) -> (center: CLLocationCoordinate2D, searchRadius: CLLocationDistance, hardMaxDistance: CLLocationDistance, isWideRegion: Bool) {
        if let region = visibleRegion {
            let latMeters = region.span.latitudeDelta * 111_000.0
            let lonMeters = region.span.longitudeDelta * 111_000.0 * max(0.2, cos(region.center.latitude * .pi / 180.0))
            let spanMeters = max(latMeters, lonMeters)

            if spanMeters > 250_000 {
                // 州/国家级别视图：搜索当前视野范围内的知名景点
                let radius = min(spanMeters * 0.55, 2_500_000)
                return (region.center, radius, radius * 1.15, true)
            } else {
                // 本地/周边视图：以当前地图中心为准，严格限制在 200km 内
                let radius = max(15_000, min(spanMeters * 0.65, 160_000))
                return (region.center, radius, 200_000, false)
            }
        }

        // 首次定位默认：35km 起步，硬上限 200km
        return (userLocation, 35_000, 200_000, false)
    }

    static func searchNearbyCategory(
        queries: [String],
        category: TripPlaceCategory,
        center: CLLocationCoordinate2D,
        userLocation: CLLocationCoordinate2D?,
        searchRadiusMeters: CLLocationDistance,
        hardMaxDistanceMeters: CLLocationDistance,
        maxResults: Int = 32
    ) async -> [NearbyPlaceItem] {
        var results = await runParallelPlaceQueries(
            queries: queries,
            category: category,
            center: center,
            userLocation: userLocation,
            radiusMeters: searchRadiusMeters,
            hardMaxDistanceMeters: hardMaxDistanceMeters
        )

        // 本地模式下如果当前半径内结果太少，自动扩到 150km（不超过 200km 硬上限）
        if results.count < 8 && searchRadiusMeters < 140_000 && hardMaxDistanceMeters <= 200_000 {
            let expandedRadius = min(150_000, hardMaxDistanceMeters)
            let expanded = await runParallelPlaceQueries(
                queries: queries,
                category: category,
                center: center,
                userLocation: userLocation,
                radiusMeters: expandedRadius,
                hardMaxDistanceMeters: hardMaxDistanceMeters
            )
            results = deduplicatePlaces(results + expanded)
        }

        return Array(results.prefix(maxResults))
    }

    static func searchPhotoSpots(
        mode: PhotoSpotMode,
        center: CLLocationCoordinate2D,
        userLocation: CLLocationCoordinate2D?,
        searchRadiusMeters: CLLocationDistance,
        hardMaxDistanceMeters: CLLocationDistance,
        isWideRegion: Bool,
        maxResults: Int = 35
    ) async -> [PhotoSpotCandidate] {
        let queries: [(query: String, tip: String)]
        switch mode {
        case .landscape, .both:
            queries = isWideRegion
                ? [
                    ("national park", "大场景风光，建议日出或日落前 45 分钟到场"),
                    ("scenic lookout", "高处全景机位，广角或中长焦压缩层次"),
                    ("waterfall", "慢门流水机位，可带 ND 镜或三脚架"),
                    ("lighthouse", "海岸地标机位，黄金时刻或蓝调时段最佳"),
                    ("mountain summit", "制高点风光，关注云海与侧逆光方向")
                ]
                : [
                    ("scenic lookout", "观景台机位，适合广角全景与日落暖光"),
                    ("viewpoint", "高视野取景点，注意太阳方位避免正逆光过曝"),
                    ("national park", "自然风光机位，清晨/傍晚光线立体感最强"),
                    ("waterfall", "溪流瀑布机位，适合低速快门拍丝绸水流"),
                    ("lake", "水面镜面倒影机位，无风清晨或蓝调时刻出片"),
                    ("beach", "海岸线机位，利用浪花与礁石做前景引导线")
                ]
        case .portrait:
            queries = [
                ("botanic garden", "植物园柔和绿植背景，85mm/50mm 大光圈人像极佳"),
                ("art gallery", "建筑线条与简洁墙面，适合现代极简人像"),
                ("museum", "建筑立面与台阶几何构图，适合半身/全身人像"),
                ("bridge", "桥梁纵深引导线，傍晚顺侧光拍发丝光"),
                ("garden", "花园与树荫柔光，避开正午顶光"),
                ("library", "人文建筑与窗光氛围，适合情绪人像"),
                ("street art", "涂鸦与特色街角，适合生活感街拍人像"),
                ("park", "开阔草坪与逆光树影，适合日落前 1 小时人像")
            ]
        }

        let distanceOrigin = CLLocation(
            latitude: (userLocation ?? center).latitude,
            longitude: (userLocation ?? center).longitude
        )
        let centerLocation = CLLocation(latitude: center.latitude, longitude: center.longitude)

        async let mapKitTask = runParallelPhotoQueries(
            queries: queries,
            mode: mode,
            center: center,
            centerLocation: centerLocation,
            distanceOrigin: distanceOrigin,
            radiusMeters: searchRadiusMeters,
            hardMaxDistanceMeters: hardMaxDistanceMeters
        )

        // 本地模式下同时拉取 Wikimedia Commons 实景图机位（10km 内）作为高质量样片补充
        async let wikiTask: [PhotoSpotCandidate] = {
            guard !isWideRegion else { return [] }
            let wikiRadius = Int(min(searchRadiusMeters, 10_000))
            guard let wikiSpots = try? await WikimediaSpotService.fetchNearbySpots(
                around: center,
                radiusMeters: max(wikiRadius, 5_000),
                limit: 18
            ) else {
                return []
            }
            return wikiSpots.compactMap { spot in
                let spotLoc = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
                let fromCenter = centerLocation.distance(from: spotLoc)
                guard fromCenter <= hardMaxDistanceMeters else { return nil }
                // 过滤不符合当前模式的纯 Wikimedia 杂项
                if mode == .portrait && spot.suggestedMode == .landscape {
                    return nil
                }
                let dist = distanceOrigin.distance(from: spotLoc)
                return PhotoSpotCandidate(
                    id: "wiki-\(spot.id)",
                    title: spot.displayTitle,
                    subtitle: spot.artist.map { "Wikimedia 实景样片 · \($0)" } ?? "Wikimedia 实景样片",
                    mode: mode == .portrait ? .portrait : spot.suggestedMode,
                    latitude: spot.latitude,
                    longitude: spot.longitude,
                    distanceMeters: dist,
                    thumbnailURL: spot.thumbnailURL,
                    pageURL: spot.pageURL,
                    artist: spot.artist,
                    license: spot.license,
                    description: spot.description,
                    sourceProvider: "Wikimedia Commons",
                    shootingTip: mode == .portrait
                        ? "实景参考点位，到场后结合太阳方向选择侧逆光或建筑阴影"
                        : "实景参考机位，可对照样片取景并结合黄金时刻拍摄"
                )
            }
        }()

        var combined = await wikiTask + (await mapKitTask)

        // 如果本地 35km 内点位仍然偏少，自动扩大到 150km（严格 <= 200km）
        if combined.count < 8 && !isWideRegion && searchRadiusMeters < 140_000 {
            let expandedRadius = min(150_000, hardMaxDistanceMeters)
            let extra = await runParallelPhotoQueries(
                queries: queries,
                mode: mode,
                center: center,
                centerLocation: centerLocation,
                distanceOrigin: distanceOrigin,
                radiusMeters: expandedRadius,
                hardMaxDistanceMeters: hardMaxDistanceMeters
            )
            combined.append(contentsOf: extra)
        }

        return Array(deduplicatePhotoCandidates(combined).prefix(maxResults))
    }

    private static func runParallelPlaceQueries(
        queries: [String],
        category: TripPlaceCategory,
        center: CLLocationCoordinate2D,
        userLocation: CLLocationCoordinate2D?,
        radiusMeters: CLLocationDistance,
        hardMaxDistanceMeters: CLLocationDistance
    ) async -> [NearbyPlaceItem] {
        let centerLocation = CLLocation(latitude: center.latitude, longitude: center.longitude)
        let distanceOrigin = CLLocation(
            latitude: (userLocation ?? center).latitude,
            longitude: (userLocation ?? center).longitude
        )

        let allItems: [NearbyPlaceItem] = await withTaskGroup(of: [NearbyPlaceItem].self) { group in
            for query in queries {
                group.addTask {
                    let request = MKLocalSearch.Request()
                    request.naturalLanguageQuery = query
                    request.region = MKCoordinateRegion(
                        center: center,
                        latitudinalMeters: radiusMeters * 2,
                        longitudinalMeters: radiusMeters * 2
                    )
                    guard let response = try? await MKLocalSearch(request: request).start() else {
                        return []
                    }

                    return response.mapItems.compactMap { item -> NearbyPlaceItem? in
                        let coord = item.placemark.coordinate
                        guard CLLocationCoordinate2DIsValid(coord) else { return nil }
                        let itemLoc = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
                        // 严格过滤超出最大距离的噪声点（彻底杜绝 7000km 外的结果）
                        guard centerLocation.distance(from: itemLoc) <= hardMaxDistanceMeters else {
                            return nil
                        }
                        let name = item.name?.trimmedNonEmpty ?? "未命名地点"
                        let address = item.placemark.title?.trimmedNonEmpty ?? ""
                        let distance = distanceOrigin.distance(from: itemLoc)
                        return NearbyPlaceItem(
                            id: "\(name.lowercased())-\(Int(coord.latitude * 1000))-\(Int(coord.longitude * 1000))",
                            name: name,
                            category: category,
                            address: address,
                            latitude: coord.latitude,
                            longitude: coord.longitude,
                            phoneNumber: item.phoneNumber,
                            distanceMeters: distance,
                            sourceTag: query
                        )
                    }
                }
            }

            var collected: [NearbyPlaceItem] = []
            for await batch in group {
                collected.append(contentsOf: batch.prefix(5))
            }
            return collected
        }

        return deduplicatePlaces(allItems)
    }

    private static func runParallelPhotoQueries(
        queries: [(query: String, tip: String)],
        mode: PhotoSpotMode,
        center: CLLocationCoordinate2D,
        centerLocation: CLLocation,
        distanceOrigin: CLLocation,
        radiusMeters: CLLocationDistance,
        hardMaxDistanceMeters: CLLocationDistance
    ) async -> [PhotoSpotCandidate] {
        let allCandidates: [PhotoSpotCandidate] = await withTaskGroup(of: [PhotoSpotCandidate].self) { group in
            for entry in queries {
                group.addTask {
                    let request = MKLocalSearch.Request()
                    request.naturalLanguageQuery = entry.query
                    request.region = MKCoordinateRegion(
                        center: center,
                        latitudinalMeters: radiusMeters * 2,
                        longitudinalMeters: radiusMeters * 2
                    )
                    guard let response = try? await MKLocalSearch(request: request).start() else {
                        return []
                    }

                    return response.mapItems.compactMap { item -> PhotoSpotCandidate? in
                        let coord = item.placemark.coordinate
                        guard CLLocationCoordinate2DIsValid(coord) else { return nil }
                        let itemLoc = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
                        guard centerLocation.distance(from: itemLoc) <= hardMaxDistanceMeters else {
                            return nil
                        }
                        let name = item.name?.trimmedNonEmpty ?? "摄影机位"
                        let address = item.placemark.title?.trimmedNonEmpty ?? entry.query
                        let dist = distanceOrigin.distance(from: itemLoc)
                        return PhotoSpotCandidate(
                            id: "mk-\(name.lowercased())-\(Int(coord.latitude * 1000))-\(Int(coord.longitude * 1000))",
                            title: name,
                            subtitle: address,
                            mode: mode,
                            latitude: coord.latitude,
                            longitude: coord.longitude,
                            distanceMeters: dist,
                            thumbnailURL: nil,
                            pageURL: nil,
                            artist: nil,
                            license: nil,
                            description: address,
                            sourceProvider: "MapKit Photo Spot",
                            shootingTip: entry.tip
                        )
                    }
                }
            }

            var collected: [PhotoSpotCandidate] = []
            for await batch in group {
                collected.append(contentsOf: batch.prefix(5))
            }
            return collected
        }

        return deduplicatePhotoCandidates(allCandidates)
    }

    private static func deduplicatePlaces(_ items: [NearbyPlaceItem]) -> [NearbyPlaceItem] {
        var seen = Set<String>()
        var unique: [NearbyPlaceItem] = []
        for item in items.sorted(by: { ($0.distanceMeters ?? .infinity) < ($1.distanceMeters ?? .infinity) }) {
            let key = item.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if !seen.contains(key) {
                seen.insert(key)
                unique.append(item)
            }
        }
        return unique
    }

    private static func deduplicatePhotoCandidates(_ items: [PhotoSpotCandidate]) -> [PhotoSpotCandidate] {
        var seen = Set<String>()
        var unique: [PhotoSpotCandidate] = []
        // 按真实距离排序，避免杂乱的 Wikimedia 航拍/路拍图挤掉真正的观景台与国家公园
        let sorted = items.sorted { lhs, rhs in
            (lhs.distanceMeters ?? .infinity) < (rhs.distanceMeters ?? .infinity)
        }
        for item in sorted {
            let key = item.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if !seen.contains(key) {
                seen.insert(key)
                unique.append(item)
            }
        }
        return unique
    }
}
