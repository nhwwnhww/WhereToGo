import CoreLocation
import Foundation

// MARK: - 沿途生态系统与物种分布数据模型

enum EcosystemSpeciesCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case plant = "植物树木"
    case bird = "鸟类"
    case wildlife = "野生动物"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .all: "🌿"
        case .plant: "🌳"
        case .bird: "🐦"
        case .wildlife: "🦘"
        }
    }

    var systemImage: String {
        switch self {
        case .all: "leaf.circle.fill"
        case .plant: "tree.fill"
        case .bird: "bird.fill"
        case .wildlife: "pawprint.fill"
        }
    }

    var iNaturalistIconicTaxa: [String] {
        switch self {
        case .all: ["Plantae", "Aves", "Mammalia", "Reptilia"]
        case .plant: ["Plantae"]
        case .bird: ["Aves"]
        case .wildlife: ["Mammalia", "Reptilia"]
        }
    }
}

struct EcosystemSpeciesItem: Identifiable, Hashable, Sendable {
    let id: String
    let commonName: String
    let scientificName: String
    let category: EcosystemSpeciesCategory
    let observationCount: Int?
    let imageURL: URL?
    let isEndemic: Bool
    let isThreatened: Bool
    let spottingHint: String

    var frequencyLabel: String {
        if let count = observationCount {
            if count >= 80 { return "路边高频" }
            if count >= 25 { return "区域常见" }
            return "有机会偶遇"
        }
        return isEndemic ? "区域代表种" : "沿途常见"
    }
}

struct EcosystemRegionProfile: Sendable {
    let regionTitle: String
    let biomeBadge: String
    let roadsideBrief: String
    let drivingSafetyTip: String
    let curatedSpecies: [EcosystemSpeciesItem]
}

struct TripEcosystemReport: Sendable {
    let stop: TripWeatherStop
    let regionTitle: String
    let biomeBadge: String
    let roadsideBrief: String
    let drivingSafetyTip: String
    let species: [EcosystemSpeciesItem]
    let isLiveObservationBacked: Bool
    let fetchedAt: Date
}

// MARK: - 沿途生态物种服务（iNaturalist 全球公民科学实时物种分布 + 区域精选图鉴）

actor TripEcosystemService {
    static let shared = TripEcosystemService()

    private struct CacheEntry {
        let report: TripEcosystemReport
        let expiresAt: Date
    }

    private var cache: [String: CacheEntry] = [:]
    private let cacheTTL: TimeInterval = 60 * 60

    func fetchEcosystemReport(
        for stop: TripWeatherStop,
        forceRefresh: Bool = false
    ) async -> TripEcosystemReport {
        if !forceRefresh, let entry = cache[stop.id], entry.expiresAt > .now {
            return entry.report
        }

        let profile = Self.regionalProfile(for: stop)

        // 并发拉取 iNaturalist 周边 25km 真实观察频次最高的 植物(🌳) / 鸟类(🐦) / 兽类爬行(🦘)
        async let livePlants = fetchINaturalistSpecies(
            coord: stop.coordinate,
            iconicTaxa: "Plantae",
            category: .plant,
            limit: 6
        )
        async let liveBirds = fetchINaturalistSpecies(
            coord: stop.coordinate,
            iconicTaxa: "Aves",
            category: .bird,
            limit: 6
        )
        async let liveWildlife = fetchINaturalistSpecies(
            coord: stop.coordinate,
            iconicTaxa: "Mammalia,Reptilia",
            category: .wildlife,
            limit: 6
        )

        let combinedLive = await (liveWildlife + liveBirds + livePlants)
        let isLive = !combinedLive.isEmpty

        // 合并精选区域代表种 + iNaturalist 真实高频物种（按学名去重）
        var merged: [EcosystemSpeciesItem] = []
        var seenScientific = Set<String>()

        // 先放区域精选（带中文精准路边提示），并用实时观测数据补充照片与观测热度
        let liveBySci: [String: EcosystemSpeciesItem] = Dictionary(
            combinedLive.map { ($0.scientificName.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        for curated in profile.curatedSpecies {
            let key = curated.scientificName.lowercased()
            seenScientific.insert(key)
            if let liveMatch = liveBySci[key] {
                merged.append(
                    EcosystemSpeciesItem(
                        id: curated.id,
                        commonName: curated.commonName,
                        scientificName: curated.scientificName,
                        category: curated.category,
                        observationCount: liveMatch.observationCount,
                        imageURL: liveMatch.imageURL ?? curated.imageURL,
                        isEndemic: curated.isEndemic || liveMatch.isEndemic,
                        isThreatened: curated.isThreatened || liveMatch.isThreatened,
                        spottingHint: curated.spottingHint
                    )
                )
            } else {
                merged.append(curated)
            }
        }

        for live in combinedLive {
            let key = live.scientificName.lowercased()
            if seenScientific.contains(key) { continue }
            seenScientific.insert(key)
            merged.append(live)
        }

        let report = TripEcosystemReport(
            stop: stop,
            regionTitle: profile.regionTitle,
            biomeBadge: profile.biomeBadge,
            roadsideBrief: profile.roadsideBrief,
            drivingSafetyTip: profile.drivingSafetyTip,
            species: merged,
            isLiveObservationBacked: isLive,
            fetchedAt: .now
        )

        cache[stop.id] = CacheEntry(report: report, expiresAt: Date().addingTimeInterval(cacheTTL))
        return report
    }

    // MARK: - iNaturalist 公共 API（免 Key，全球真实物种观察频次）

    private func fetchINaturalistSpecies(
        coord: CLLocationCoordinate2D,
        iconicTaxa: String,
        category: EcosystemSpeciesCategory,
        limit: Int
    ) async -> [EcosystemSpeciesItem] {
        var components = URLComponents(string: "https://api.inaturalist.org/v1/observations/species_counts")!
        components.queryItems = [
            URLQueryItem(name: "lat", value: String(format: "%.4f", coord.latitude)),
            URLQueryItem(name: "lng", value: String(format: "%.4f", coord.longitude)),
            URLQueryItem(name: "radius", value: "25"),
            URLQueryItem(name: "iconic_taxa", value: iconicTaxa),
            URLQueryItem(name: "verifiable", value: "true"),
            URLQueryItem(name: "locale", value: "zh-CN"),
            URLQueryItem(name: "per_page", value: "\(limit)")
        ]

        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("WhereToGo-iOS/1.0 (Travel Ecosystem Guide)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return []
            }
            let decoded = try JSONDecoder().decode(INatSpeciesCountsResponse.self, from: data)
            return decoded.results.compactMap { row -> EcosystemSpeciesItem? in
                let taxon = row.taxon
                let sci = taxon.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !sci.isEmpty else { return nil }
                let common = (taxon.preferredCommonName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                    $0.isEmpty ? nil : $0
                } ?? sci
                let photoURL = taxon.defaultPhoto?.mediumUrl.flatMap(URL.init(string:))
                    ?? taxon.defaultPhoto?.squareUrl.flatMap(URL.init(string:))

                let hint: String
                switch category {
                case .plant:
                    hint = "周边 25km 真实记录 \(row.count) 次，沿途林道与公路两侧较易见到。"
                case .bird:
                    hint = "周边 25km 真实记录 \(row.count) 次，清晨林缘、海岸或公园草坪常见。"
                case .wildlife:
                    hint = "周边 25km 真实记录 \(row.count) 次，黄昏与清晨活动最频繁。"
                case .all:
                    hint = "周边 25km 真实记录 \(row.count) 次。"
                }

                return EcosystemSpeciesItem(
                    id: "inat-\(taxon.id)",
                    commonName: common,
                    scientificName: sci,
                    category: category,
                    observationCount: row.count,
                    imageURL: photoURL,
                    isEndemic: taxon.endemic == true,
                    isThreatened: taxon.threatened == true,
                    spottingHint: hint
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - 区域生态大区识别与精选路边图鉴

    nonisolated static func regionalProfile(for stop: TripWeatherStop) -> EcosystemRegionProfile {
        let lat = stop.latitude
        let lon = stop.longitude

        // 塔斯马尼亚全岛范围（lat: -43.8 ... -40.5, lon: 144.4 ... 148.6）
        if lat >= -43.8 && lat <= -40.5 && lon >= 144.4 && lon <= 148.6 {
            return tasmaniaSubregionProfile(lat: lat, lon: lon, stopName: stop.name)
        }

        // 澳大利亚东岸/昆士兰/新州/维州
        if lat >= -39.5 && lat <= -10.0 && lon >= 140.0 && lon <= 154.0 {
            return EcosystemRegionProfile(
                regionTitle: "澳洲东岸桉树林与海岸生态区",
                biomeBadge: "桉树林 · 亚热带/温带海岸",
                roadsideBrief: "沿途公路常见高大桉树林、笑翠鸟与彩鹦鹉，清晨和黄昏草地边缘常有袋鼠群出没。",
                drivingSafetyTip: "日出日落前后郊区公路注意减速，警惕袋鼠突然横穿马路。",
                curatedSpecies: [
                    EcosystemSpeciesItem(
                        id: "au-kookaburra",
                        commonName: "笑翠鸟",
                        scientificName: "Dacelo novaeguineae",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "常停在路边电线或桉树枯枝上，清晨和黄昏能听到标志性的“大笑”鸣叫。"
                    ),
                    EcosystemSpeciesItem(
                        id: "au-lorikeet",
                        commonName: "彩虹吸蜜鹦鹉",
                        scientificName: "Trichoglossus moluccanus",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "色彩艳丽，成群在开花桉树和公园树冠间觅食，非常容易拍到。"
                    ),
                    EcosystemSpeciesItem(
                        id: "au-eucalyptus",
                        commonName: "桉树林（蓝桉/赤桉）",
                        scientificName: "Eucalyptus",
                        category: .plant,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "树干光滑常呈浅灰或乳白色脱皮，阳光下散发出淡淡桉叶清香。"
                    )
                ]
            )
        }

        // 通用全球生态区（自动依赖 iNaturalist 实时物种分布）
        return EcosystemRegionProfile(
            regionTitle: "\(stop.name) 周边生态大区",
            biomeBadge: "实时生物多样性分布",
            roadsideBrief: "已接入周边 25 公里真实物种观测数据，帮你提前了解沿途最容易偶遇的树木、鸟类与野生动物。",
            drivingSafetyTip: "自然保护区与乡村公路夜间行车请放慢车速，避免惊扰野生动物。",
            curatedSpecies: []
        )
    }

    private nonisolated static func tasmaniaSubregionProfile(
        lat: Double,
        lon: Double,
        stopName: String
    ) -> EcosystemRegionProfile {
        let lowerName = stopName.lowercased()

        // 1. 摇篮山 / Tullah 西部温带雨林与高山荒原区
        if lon < 146.3 && lat > -42.4 && lat < -41.3 || lowerName.contains("tullah") || lowerName.contains("摇篮山") || lowerName.contains("cradle") {
            return EcosystemRegionProfile(
                regionTitle: "塔州西部温带雨林 · 高山荒原区",
                biomeBadge: "冈瓦纳温带雨林 · 高山沼泽",
                roadsideBrief: "世界遗产级古老温带雨林！路边随处可见覆满苔藓的南极山毛榉、塔州特有龙血草（Pandani），以及大概率近距离散步的塔州袋熊。",
                drivingSafetyTip: "摇篮山与 Tullah 周边盘山路多雾湿滑，黄昏后袋熊、沙袋鼠与袋獾极易上路，强烈建议天黑前抵达住处。",
                curatedSpecies: [
                    EcosystemSpeciesItem(
                        id: "tas-wombat",
                        commonName: "塔斯马尼亚袋熊",
                        scientificName: "Vombatus ursinus",
                        category: .wildlife,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "傍晚与清晨在 Ronny Creek 木栈道及路边草甸几乎必见，请保持 2 米以上距离勿投喂。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-pandani",
                        commonName: "塔州龙血草（Pandani）",
                        scientificName: "Richea pandanifolia",
                        category: .plant,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "塔州特有史前植物，外形像迷你棕榈树，鸽子湖步道与公路两侧成片分布。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-myrtle",
                        commonName: "南极山毛榉（Myrtle Beech）",
                        scientificName: "Nothofagus cunninghamii",
                        category: .plant,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "温带雨林主角，细密深绿小叶配上厚厚苔藓树干，阴雨天极具电影感。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-currawong",
                        commonName: "黑噪鸦（Black Currawong）",
                        scientificName: "Strepera fuliginosa",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "塔州特有鸟类，亮黄色眼睛配漆黑羽毛，停车场和观景台常能近距离看到。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-echidna",
                        commonName: "短吻针鼹",
                        scientificName: "Tachyglossus aculeatus",
                        category: .wildlife,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "常在晴朗午后慢悠悠横穿步道或路肩，受惊时会原地缩成刺球。"
                    )
                ]
            )
        }

        // 2. 西北海岸 Stanley 火山岬角与海岸牧场区
        if lon < 146.0 && lat >= -41.3 || lowerName.contains("stanley") || lowerName.contains("斯坦利") {
            return EcosystemRegionProfile(
                regionTitle: "塔州西北海岸 · The Nut 火山岬角区",
                biomeBadge: "玄武岩海岸 · 企鹅栖息地",
                roadsideBrief: "海风吹拂的海岸灌丛与牧场交界带：日落后码头栈道大概率能看到小蓝企鹅归巢，悬崖上空常有楔尾雕和海鸥盘旋。",
                drivingSafetyTip: "夜间观察小蓝企鹅请关闭闪光灯、使用红光或保持低亮度，沿海公路夜间常有沙袋鼠。",
                curatedSpecies: [
                    EcosystemSpeciesItem(
                        id: "tas-penguin",
                        commonName: "小蓝企鹅",
                        scientificName: "Eudyptula minor",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "日落后 30–60 分钟在 Stanley Godfrey's Beach 观景台大概率看到摇摇摆摆上岸归巢。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-pacific-gull",
                        commonName: "太平洋鸥",
                        scientificName: "Larus pacificus",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "体型硕大、嘴尖带红斑，渔港与海滩最常见的霸气海鸟。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-pademelon",
                        commonName: "塔州丛林小袋鼠（Pademelon）",
                        scientificName: "Thylogale billardierii",
                        category: .wildlife,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "体型圆润矮小，黄昏时常出现在 The Nut 脚下草地与民宿院子附近。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-banksia",
                        commonName: "银班克木（Silver Banksia）",
                        scientificName: "Banksia marginata",
                        category: .plant,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "淡黄色瓶刷状花序，海岸步道与沙丘边缘非常常见，常吸引吸蜜鸟。"
                    )
                ]
            )
        }

        // 3. 东海岸 Maria Island / Triabunna 离岛保护区
        if lon > 147.6 && lat > -42.9 && lat < -42.3 || lowerName.contains("maria") || lowerName.contains("triabunna") {
            return EcosystemRegionProfile(
                regionTitle: "东海岸 · Maria Island 野生动物天堂",
                biomeBadge: "无车自然保护岛 · 干硬叶林与海岸",
                roadsideBrief: "全岛无私家车！下船步行 5 分钟就能遇到满地散步的袋熊、塔州特有水鸡、巴伦角鹅和成片高耸的塔斯马尼亚蓝桉。",
                drivingSafetyTip: "岛上严禁投喂和触摸袋熊；前往 Triabunna 码头的东海岸公路注意清晨与傍晚野生动物。",
                curatedSpecies: [
                    EcosystemSpeciesItem(
                        id: "tas-maria-wombat",
                        commonName: "塔斯马尼亚袋熊",
                        scientificName: "Vombatus ursinus",
                        category: .wildlife,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "Maria Island 堪称“袋熊自由岛”，达灵顿草坪和彩绘悬崖沿途几乎 100% 偶遇。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-nativehen",
                        commonName: "塔斯马尼亚水鸡（Turbo Chook）",
                        scientificName: "Tribonyx mortierii",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "不会飞但跑得飞快的塔州特有鸟，在草地上成群结队巡逻，非常好认。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-cape-barren-goose",
                        commonName: "巴伦角鹅",
                        scientificName: "Cereopsis novaehollandiae",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "灰白羽毛配亮黄绿色喙基，码头附近草坪常见，带幼鸟时请勿靠近。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-blue-gum",
                        commonName: "塔斯马尼亚蓝桉（州树）",
                        scientificName: "Eucalyptus globulus",
                        category: .plant,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "塔州官方州树，树干高大挺拔、幼叶泛银蓝色，是濒危雨燕鹦鹉的筑巢树。"
                    )
                ]
            )
        }

        // 4. 塔斯曼半岛海崖与南大洋生态区
        if lat <= -42.9 && lon >= 147.6 || lowerName.contains("koonya") || lowerName.contains("pennicott") || lowerName.contains("塔斯曼") {
            return EcosystemRegionProfile(
                regionTitle: "塔斯曼半岛 · 南大洋海崖生态区",
                biomeBadge: "300米海蚀玄武岩崖 · 海洋与巨桉林",
                roadsideBrief: "3小时游船大概率近距离看到晒太阳的澳洲海狗群、海豚和海鹰；半岛公路沿途穿行于高耸的湿桉树林和树蕨谷。",
                drivingSafetyTip: "出海风浪较大且紫外线强，备防风防水外套；半岛夜间公路袋鼠与负鼠活动密集。",
                curatedSpecies: [
                    EcosystemSpeciesItem(
                        id: "tas-fur-seal",
                        commonName: "澳洲海狗（Australian Fur Seal）",
                        scientificName: "Arctocephalus pusillus",
                        category: .wildlife,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "Pennicott 游船驶过礁石群时大概率成群可见，会在海面举起鳍足晒太阳。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-sea-eagle",
                        commonName: "白腹海雕",
                        scientificName: "Icthyophaga leucogaster",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: true,
                        spottingHint: "翼展超过 2 米，常在塔斯曼半岛高耸海崖上升气流中盘旋滑翔。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-tree-fern",
                        commonName: "软树蕨（Man Fern）",
                        scientificName: "Dicksonia antarctica",
                        category: .plant,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: false,
                        isThreatened: false,
                        spottingHint: "阴凉溪谷与公路弯道内侧大片生长，像撑开的史前巨伞。"
                    ),
                    EcosystemSpeciesItem(
                        id: "tas-green-rosella",
                        commonName: "绿玫瑰鹦鹉（Green Rosella）",
                        scientificName: "Platycercus caledonicus",
                        category: .bird,
                        observationCount: nil,
                        imageURL: nil,
                        isEndemic: true,
                        isThreatened: false,
                        spottingHint: "塔州特有鹦鹉，黄绿色腹部配蓝色飞羽，林间公路和住宿院子经常飞过。"
                    )
                ]
            )
        }

        // 5. 霍巴特 / 朗塞斯顿城市与河谷桉树林区
        return EcosystemRegionProfile(
            regionTitle: "塔斯马尼亚河谷与干桉树林生态区",
            biomeBadge: "蓝桉林 · 河口湿地 · 塔州特有鸟类",
            roadsideBrief: "从霍巴特到朗塞斯顿的沿途公路穿行在典型塔州桉树林与牧场之间，路边高频见到塔州水鸡、绿玫瑰鹦鹉、黑天鹅及红颈袋鼠。",
            drivingSafetyTip: "出城后进入 100km/h 公路段，日落前后野生动物活跃，尽量避免夜间长途赶路。",
            curatedSpecies: [
                EcosystemSpeciesItem(
                    id: "tas-blue-gum-main",
                    commonName: "塔斯马尼亚蓝桉",
                    scientificName: "Eucalyptus globulus",
                    category: .plant,
                    observationCount: nil,
                    imageURL: nil,
                    isEndemic: true,
                    isThreatened: false,
                    spottingHint: "霍巴特及东南部公路两侧最标志性的高大乔木，树皮呈灰白色条状剥落。"
                ),
                EcosystemSpeciesItem(
                    id: "tas-green-rosella-main",
                    commonName: "绿玫瑰鹦鹉",
                    scientificName: "Platycercus caledonicus",
                    category: .bird,
                    observationCount: nil,
                    imageURL: nil,
                    isEndemic: true,
                    isThreatened: false,
                    spottingHint: "塔州特有种，公园、山坡林道和咖啡馆户外区都能看到，叫声清脆。"
                ),
                EcosystemSpeciesItem(
                    id: "tas-wallaby",
                    commonName: "红颈袋鼠（Bennett's Wallaby）",
                    scientificName: "Notamacropus rufogriseus",
                    category: .wildlife,
                    observationCount: nil,
                    imageURL: nil,
                    isEndemic: false,
                    isThreatened: false,
                    spottingHint: "公路两侧牧场边缘与国家公园草地极常见，清晨和傍晚最活跃。"
                ),
                EcosystemSpeciesItem(
                    id: "tas-black-swan",
                    commonName: "黑天鹅",
                    scientificName: "Cygnus atratus",
                    category: .bird,
                    observationCount: nil,
                    imageURL: nil,
                    isEndemic: false,
                    isThreatened: false,
                    spottingHint: "河口湿地与浅水海湾常成群浮游，日落逆光非常适合拍剪影。"
                )
            ]
        )
    }
}

// MARK: - iNaturalist 解码模型

private struct INatSpeciesCountsResponse: Decodable {
    let results: [INatSpeciesCountRow]
}

private struct INatSpeciesCountRow: Decodable {
    let count: Int
    let taxon: INatTaxon
}

private struct INatTaxon: Decodable {
    let id: Int
    let name: String
    let preferredCommonName: String?
    let endemic: Bool?
    let threatened: Bool?
    let defaultPhoto: INatPhoto?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case preferredCommonName = "preferred_common_name"
        case endemic
        case threatened
        case defaultPhoto = "default_photo"
    }
}

private struct INatPhoto: Decodable {
    let mediumUrl: String?
    let squareUrl: String?

    enum CodingKeys: String, CodingKey {
        case mediumUrl = "medium_url"
        case squareUrl = "square_url"
    }
}
