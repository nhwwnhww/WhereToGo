import CoreLocation
import Foundation

// MARK: - 行程向导模式数据模型（按行程站/天定制的预记清单 + 权威百科/官方外链）

enum GuideItemCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case wildlife = "奇异动植物"
    case geology = "地貌与化石"
    case food = "特色美食"
    case localCulture = "当地特色"
    case safety = "避坑与安全"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .all: "🧭"
        case .wildlife: "🐦"
        case .geology: "🪨"
        case .food: "🍽️"
        case .localCulture: "✨"
        case .safety: "⚠️"
        }
    }

    var systemImage: String {
        switch self {
        case .all: "safari.fill"
        case .wildlife: "bird.fill"
        case .geology: "mountain.2.fill"
        case .food: "fork.knife"
        case .localCulture: "sparkles"
        case .safety: "exclamationmark.shield.fill"
        }
    }
}

struct GuideReferenceLink: Identifiable, Hashable, Sendable {
    enum SourceKind: String, Sendable {
        case wikipedia = "维基百科"
        case iNaturalist = "iNaturalist 图鉴"
        case officialPark = "官方指南"
        case geologyDB = "地质图/化石库"
        case search = "更多资料"

        var systemImage: String {
            switch self {
            case .wikipedia: "book.closed.fill"
            case .iNaturalist: "leaf.circle.fill"
            case .officialPark: "building.columns.fill"
            case .geologyDB: "globe.asia.australia.fill"
            case .search: "safari.fill"
            }
        }
    }

    let id: String
    let title: String
    let subtitle: String
    let url: URL
    let kind: SourceKind
}

struct TripGuideChecklistItem: Identifiable, Hashable, Sendable {
    let id: String
    let stopID: String
    let stopName: String
    let dayBadge: String?
    let category: GuideItemCategory
    let title: String
    let subtitle: String
    let highlightTag: String?
    let scientificOrEnglishName: String?
    let referenceLinks: [GuideReferenceLink]
}

struct TripGuideStopSection: Identifiable, Sendable {
    let id: String
    let stop: TripWeatherStop
    let dayBadge: String?
    let briefIntro: String
    let items: [TripGuideChecklistItem]
}

struct TripGuideDayPlan: Identifiable, Sendable {
    let id: String
    let dayNumber: Int
    let date: Date
    let shortLabel: String
    let dateLabel: String
    let isToday: Bool
    let sections: [TripGuideStopSection]

    var allItems: [TripGuideChecklistItem] {
        sections.flatMap(\.items)
    }

    var primaryStopNames: String {
        let names = sections.map(\.stop.name)
        return names.joined(separator: " → ")
    }
}

// MARK: - 向导模式生成器 & 打卡进度持久化

enum TripGuideService {
    private static let checkedStoragePrefix = "qunaer.guide.checked."

    static func loadCheckedIDs(for tripID: UUID) -> Set<String> {
        let key = checkedStoragePrefix + tripID.uuidString
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
        return Set(saved)
    }

    static func saveCheckedIDs(_ ids: Set<String>, for tripID: UUID) {
        let key = checkedStoragePrefix + tripID.uuidString
        UserDefaults.standard.set(Array(ids), forKey: key)
    }

    /// 按「Day 1 / Day 2 / Day 3 ...」拆分行程向导清单，同一天自动去重并补全驻留日看点
    static func buildDayPlans(for trip: Trip, referenceDate: Date = .now) -> [TripGuideDayPlan] {
        let allSections = buildGuideSections(for: trip)
        guard !allSections.isEmpty else { return [] }

        let cal = Calendar.current
        let startDay = cal.startOfDay(for: trip.startDate)
        let endDay = cal.startOfDay(for: max(trip.endDate, trip.startDate))
        let rawDays = (cal.dateComponents([.day], from: startDay, to: endDay).day ?? 0) + 1
        let dayCount = max(1, min(rawDays, 30))

        var plans: [TripGuideDayPlan] = []
        var lastActiveSection: TripGuideStopSection? = allSections.first

        for offset in 0..<dayCount {
            guard let date = cal.date(byAdding: .day, value: offset, to: startDay) else { continue }
            let dayNum = offset + 1
            let md = date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
            let isToday = cal.isDate(date, inSameDayAs: referenceDate)

            // 找出安排在这一天的站点
            let matched = allSections.filter { section in
                guard let visitDate = section.stop.visitDate else { return false }
                return cal.isDate(visitDate, inSameDayAs: date)
            }

            let rawDaySections: [TripGuideStopSection]
            if !matched.isEmpty {
                rawDaySections = matched
                lastActiveSection = matched.last
            } else if offset == 0 {
                // 如果行程地点都没填日期，把全部站点放在 Day 1
                let undated = allSections.filter { $0.stop.visitDate == nil }
                rawDaySections = undated.isEmpty ? [allSections[0]] : undated
                lastActiveSection = rawDaySections.last
            } else if let carry = lastActiveSection {
                // 连续驻留或机动日：沿用当前驻地大区，让这一天依然有可查阅/可划掉的看点
                let carriedItems = carry.items.map { item in
                    TripGuideChecklistItem(
                        id: "d\(dayNum)-carry-\(item.id)",
                        stopID: item.stopID,
                        stopName: item.stopName,
                        dayBadge: "Day \(dayNum) · \(md)",
                        category: item.category,
                        title: item.title,
                        subtitle: item.subtitle,
                        highlightTag: item.highlightTag,
                        scientificOrEnglishName: item.scientificOrEnglishName,
                        referenceLinks: item.referenceLinks
                    )
                }
                rawDaySections = [
                    TripGuideStopSection(
                        id: "d\(dayNum)-carry-\(carry.id)",
                        stop: carry.stop,
                        dayBadge: "Day \(dayNum) · \(md)",
                        briefIntro: "延续驻留 \(carry.stop.name) 大区：\(carry.briefIntro)",
                        items: carriedItems
                    )
                ]
            } else {
                rawDaySections = []
            }

            // 同一天内如果有多个同大区站点（例如 Day 1 机场 + 市区酒店），按标题去重避免重复刷屏
            var seenTitles = Set<String>()
            let dedupedSections: [TripGuideStopSection] = rawDaySections.compactMap { section in
                let uniqueItems = section.items.filter { item in
                    seenTitles.insert(item.title).inserted
                }
                guard !uniqueItems.isEmpty else { return nil }
                return TripGuideStopSection(
                    id: section.id,
                    stop: section.stop,
                    dayBadge: "Day \(dayNum) · \(md)",
                    briefIntro: section.briefIntro,
                    items: uniqueItems
                )
            }

            guard !dedupedSections.isEmpty else { continue }
            plans.append(
                TripGuideDayPlan(
                    id: "day-\(dayNum)",
                    dayNumber: dayNum,
                    date: date,
                    shortLabel: "Day \(dayNum)",
                    dateLabel: md,
                    isToday: isToday,
                    sections: dedupedSections
                )
            )
        }

        return plans
    }

    /// 自动检测今天是否落在行程窗口内：命中当天自动跳到对应 Day，否则默认 Day 1
    static func defaultDayID(for dayPlans: [TripGuideDayPlan], referenceDate: Date = .now) -> String? {
        guard !dayPlans.isEmpty else { return nil }
        let cal = Calendar.current
        if let todayPlan = dayPlans.first(where: { cal.isDate($0.date, inSameDayAs: referenceDate) }) {
            return todayPlan.id
        }
        return dayPlans.first?.id
    }

    /// 根据当前行程的真实站点、日期和已收藏餐厅，生成定制化「向导模式」分站预记清单
    static func buildGuideSections(for trip: Trip) -> [TripGuideStopSection] {
        let stops = TripWeatherService.weatherStops(for: trip)
        guard !stops.isEmpty else { return [] }

        let cal = Calendar.current
        let startDay = cal.startOfDay(for: trip.startDate)
        let foodPlaces = trip.places.filter { $0.category == .restaurant }

        return stops.map { stop in
            let dayBadge: String?
            if let visitDate = stop.visitDate {
                let vDay = cal.startOfDay(for: visitDate)
                let offset = cal.dateComponents([.day], from: startDay, to: vDay).day ?? 0
                let md = visitDate.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
                dayBadge = (offset >= 0 && offset <= 60) ? "D\(offset + 1) · \(md)" : md
            } else {
                dayBadge = nil
            }

            let isTas = isTasmania(stop)
            let ecoProfile = TripEcosystemService.regionalProfile(for: stop)
            let geoProfile = TripGeologyService.regionalProfile(for: stop)
            let localBundle = localHighlights(for: stop, savedFoodPlaces: foodPlaces)

            var items: [TripGuideChecklistItem] = []

            // 1) 鸟类与奇异动植物（取最值得注意的前 3 个代表种）
            for species in ecoProfile.curatedSpecies.prefix(3) {
                items.append(
                    TripGuideChecklistItem(
                        id: "\(stop.id)-eco-\(species.id)",
                        stopID: stop.id,
                        stopName: stop.name,
                        dayBadge: dayBadge,
                        category: .wildlife,
                        title: "\(species.category.emoji) 留意：\(species.commonName)",
                        subtitle: species.spottingHint,
                        highlightTag: species.isEndemic ? "区域特有种" : "高概率偶遇",
                        scientificOrEnglishName: species.scientificName,
                        referenceLinks: speciesLinks(for: species, isTasmania: isTas)
                    )
                )
            }

            // 2) 地貌与化石亮点
            if let firstFossil = geoProfile.curatedFossils.first {
                items.append(
                    TripGuideChecklistItem(
                        id: "\(stop.id)-fossil-\(firstFossil.id)",
                        stopID: stop.id,
                        stopName: stop.name,
                        dayBadge: dayBadge,
                        category: .geology,
                        title: "🐚 化石看点：\(firstFossil.name)",
                        subtitle: firstFossil.detail,
                        highlightTag: firstFossil.ageText,
                        scientificOrEnglishName: firstFossil.formationOrLocation,
                        referenceLinks: fossilLinks(for: firstFossil, stop: stop)
                    )
                )
            }
            if let firstFeature = geoProfile.features.first {
                items.append(
                    TripGuideChecklistItem(
                        id: "\(stop.id)-geo-\(firstFeature.id)",
                        stopID: stop.id,
                        stopName: stop.name,
                        dayBadge: dayBadge,
                        category: .geology,
                        title: "🪨 地貌打卡：\(firstFeature.title)",
                        subtitle: firstFeature.description,
                        highlightTag: firstFeature.rockType,
                        scientificOrEnglishName: firstFeature.ageLabel,
                        referenceLinks: landformLinks(for: firstFeature, stop: stop)
                    )
                )
            }

            // 3) 当地特色美食（自动联动行程里收藏的餐厅 + 区域必吃）
            for food in localBundle.foods {
                items.append(
                    TripGuideChecklistItem(
                        id: "\(stop.id)-food-\(food.id)",
                        stopID: stop.id,
                        stopName: stop.name,
                        dayBadge: dayBadge,
                        category: .food,
                        title: food.title,
                        subtitle: food.subtitle,
                        highlightTag: food.tag,
                        scientificOrEnglishName: food.englishSubtitle,
                        referenceLinks: food.links
                    )
                )
            }

            // 4) 当地人文与隐藏特色
            for culture in localBundle.cultures {
                items.append(
                    TripGuideChecklistItem(
                        id: "\(stop.id)-culture-\(culture.id)",
                        stopID: stop.id,
                        stopName: stop.name,
                        dayBadge: dayBadge,
                        category: .localCulture,
                        title: culture.title,
                        subtitle: culture.subtitle,
                        highlightTag: culture.tag,
                        scientificOrEnglishName: culture.englishSubtitle,
                        referenceLinks: culture.links
                    )
                )
            }

            // 5) 避坑与安全提醒（合并地质落石/泥石流 + 自驾观兽安全）
            items.append(
                TripGuideChecklistItem(
                    id: "\(stop.id)-safety-geo",
                    stopID: stop.id,
                    stopName: stop.name,
                    dayBadge: dayBadge,
                    category: .safety,
                    title: "⚠️ 地质与路况：\(geoProfile.hazardLevel.rawValue)",
                    subtitle: "\(geoProfile.landslideAndRockfallNote) \(ecoProfile.drivingSafetyTip)",
                    highlightTag: "行车注意",
                    scientificOrEnglishName: isTas ? "TasALERT & Tasmania Parks Safety" : nil,
                    referenceLinks: safetyLinks(for: stop, isTasmania: isTas)
                )
            )

            return TripGuideStopSection(
                id: stop.id,
                stop: stop,
                dayBadge: dayBadge,
                briefIntro: localBundle.intro,
                items: items
            )
        }
    }

    // MARK: - 百科与官方链接构造器（使用 URLComponents 安全构造）

    private static func isTasmania(_ stop: TripWeatherStop) -> Bool {
        stop.latitude >= -43.8 && stop.latitude <= -40.5 && stop.longitude >= 144.4 && stop.longitude <= 148.6
    }

    private static func wikiArticleURL(lang: String = "en", title: String) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "\(lang).wikipedia.org"
        c.path = "/wiki/" + title.replacingOccurrences(of: " ", with: "_")
        return c.url
    }

    private static func wikiSearchURL(lang: String = "zh", query: String) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "\(lang).wikipedia.org"
        c.path = "/wiki/Special:Search"
        c.queryItems = [URLQueryItem(name: "search", value: query)]
        return c.url
    }

    private static func iNaturalistSearchURL(query: String) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "www.inaturalist.org"
        c.path = "/taxa/search"
        c.queryItems = [URLQueryItem(name: "q", value: query)]
        return c.url
    }

    private static func webSearchURL(query: String) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "www.google.com"
        c.path = "/search"
        c.queryItems = [URLQueryItem(name: "q", value: query)]
        return c.url
    }

    private static func appleMapsURL(name: String, coordinate: CLLocationCoordinate2D) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "maps.apple.com"
        c.path = "/"
        c.queryItems = [
            URLQueryItem(name: "q", value: name),
            URLQueryItem(name: "ll", value: String(format: "%.5f,%.5f", coordinate.latitude, coordinate.longitude))
        ]
        return c.url
    }

    private static func macrostratMapURL(for stop: TripWeatherStop) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "macrostrat.org"
        c.path = String(format: "/map/loc/%.4f/%.4f", stop.longitude, stop.latitude)
        c.fragment = "z=11"
        return c.url
    }

    private static func speciesLinks(for species: EcosystemSpeciesItem, isTasmania: Bool) -> [GuideReferenceLink] {
        var links: [GuideReferenceLink] = []

        // 1) English Wikipedia：学名直达准确物种词条（维基自动重定向拉丁学名）
        if let enWiki = wikiArticleURL(lang: "en", title: species.scientificName) {
            links.append(
                GuideReferenceLink(
                    id: "wiki-en-\(species.id)",
                    title: "Wikipedia 物种词条（\(species.scientificName)）",
                    subtitle: "查看完整形态特征、分布地图与生态习性",
                    url: enWiki,
                    kind: .wikipedia
                )
            )
        }

        // 2) 中文维基百科检索（提取中文名，去掉括号内英文）
        let cleanChinese = species.commonName.components(separatedBy: "（").first ?? species.commonName
        if let zhWiki = wikiSearchURL(lang: "zh", query: cleanChinese) {
            links.append(
                GuideReferenceLink(
                    id: "wiki-zh-\(species.id)",
                    title: "中文维基百科：\(cleanChinese)",
                    subtitle: "快速浏览中文科普介绍与保护等级",
                    url: zhWiki,
                    kind: .wikipedia
                )
            )
        }

        // 3) iNaturalist 全球公民科学实拍图鉴
        if let inatURL = iNaturalistSearchURL(query: species.scientificName) {
            links.append(
                GuideReferenceLink(
                    id: "inat-\(species.id)",
                    title: "iNaturalist 实拍图鉴与分布热力图",
                    subtitle: "查看真实野外照片、辨识特征与活跃季节",
                    url: inatURL,
                    kind: .iNaturalist
                )
            )
        }

        // 4) 塔州公园署官网
        if isTasmania, let tasParks = URL(string: "https://parks.tas.gov.au/") {
            links.append(
                GuideReferenceLink(
                    id: "tasparks-wild-\(species.id)",
                    title: "Parks & Wildlife Service Tasmania 官网",
                    subtitle: "了解官方安全观察距离、护林规范与特色物种",
                    url: tasParks,
                    kind: .officialPark
                )
            )
        }

        return links
    }

    private static func fossilLinks(
        for fossil: FossilHighlightItem,
        stop: TripWeatherStop
    ) -> [GuideReferenceLink] {
        var links: [GuideReferenceLink] = []

        switch fossil.id {
        case "tas-eurydesma":
            if let u = wikiArticleURL(lang: "en", title: "Eurydesma") {
                links.append(GuideReferenceLink(id: "f-wiki-eury", title: "Wikipedia: Eurydesma（欧拉蛤化石）", subtitle: "冈瓦纳古陆早二叠世冷水冰海标志性化石", url: u, kind: .wikipedia))
            }
            if let u = URL(string: "https://parks.tas.gov.au/explore-our-parks/maria-island-national-park") {
                links.append(GuideReferenceLink(id: "f-parks-maria", title: "Tasmania Parks: Maria Island 国家公园官网", subtitle: "查看化石悬崖步道、潮汐注意与保护规定", url: u, kind: .officialPark))
            }
        case "tas-spiriferid":
            if let u = wikiArticleURL(lang: "en", title: "Spiriferida") {
                links.append(GuideReferenceLink(id: "f-wiki-spir", title: "Wikipedia: Spiriferida（石燕贝目）", subtitle: "了解展翼腕足类化石的形态与演化年代", url: u, kind: .wikipedia))
            }
        case "tas-cambrian-trilobite":
            if let u = wikiArticleURL(lang: "zh", title: "三叶虫") {
                links.append(GuideReferenceLink(id: "f-wiki-tril", title: "中文维基百科：三叶虫（寒武纪古生物）", subtitle: "了解 5 亿年前海洋霸主与化石形态", url: u, kind: .wikipedia))
            }
        default:
            if let u = wikiSearchURL(lang: "en", query: "\(fossil.formationOrLocation) fossil") {
                links.append(GuideReferenceLink(id: "f-wiki-\(fossil.id)", title: "Wikipedia 相关地层与化石检索", subtitle: "查阅 \(fossil.formationOrLocation) 的古生物记录", url: u, kind: .wikipedia))
            }
        }

        if let macroURL = macrostratMapURL(for: stop) {
            links.append(
                GuideReferenceLink(
                    id: "f-macro-\(fossil.id)",
                    title: "Macrostrat 交互式地质图（当前站点）",
                    subtitle: "查看该坐标下的基岩地层、岩性与地质年代",
                    url: macroURL,
                    kind: .geologyDB
                )
            )
        }

        if let pbdbWiki = URL(string: "https://en.wikipedia.org/wiki/Paleobiology_Database") {
            links.append(
                GuideReferenceLink(
                    id: "f-pbdb-\(fossil.id)",
                    title: "Paleobiology Database（全球化石库介绍）",
                    subtitle: "了解古生物化石科研数据库与地层分类体系",
                    url: pbdbWiki,
                    kind: .geologyDB
                )
            )
        }

        return links
    }

    private static func landformLinks(
        for feature: GeologicalLandformFeature,
        stop: TripWeatherStop
    ) -> [GuideReferenceLink] {
        var links: [GuideReferenceLink] = []

        switch feature.id {
        case "tas-fossil-cliffs":
            if let u = wikiArticleURL(lang: "en", title: "Maria Island National Park") {
                links.append(GuideReferenceLink(id: "g-wiki-maria", title: "Wikipedia: Maria Island National Park", subtitle: "全面了解玛丽亚岛的地质、历史与生态", url: u, kind: .wikipedia))
            }
            if let u = URL(string: "https://parks.tas.gov.au/explore-our-parks/maria-island-national-park") {
                links.append(GuideReferenceLink(id: "g-parks-maria", title: "Tasmania Parks 玛丽亚岛国家公园官网", subtitle: "轮渡、步道、潮汐与景区开放动态", url: u, kind: .officialPark))
            }
        case "tas-dove-lake-cirque":
            if let u = wikiArticleURL(lang: "en", title: "Cradle Mountain") {
                links.append(GuideReferenceLink(id: "g-wiki-cradle", title: "Wikipedia: Cradle Mountain（摇篮山）", subtitle: "冰川地貌形成史、侏罗纪辉绿岩与徒步历史", url: u, kind: .wikipedia))
            }
            if let u = URL(string: "https://parks.tas.gov.au/explore-our-parks/cradle-mountain/cradle-mountain-shuttle-bus-information") {
                links.append(GuideReferenceLink(id: "g-parks-cradle", title: "Tasmania Parks 摇篮山接驳车与景区官网", subtitle: "接驳巴士时刻表、门票与鸽子湖通行说明", url: u, kind: .officialPark))
            }
        case "tas-the-nut-plug":
            if let u = wikiArticleURL(lang: "en", title: "The Nut (Tasmania)") {
                links.append(GuideReferenceLink(id: "g-wiki-nut", title: "Wikipedia: The Nut（古火山栓）", subtitle: "1250 万年前火山颈地质成因与历史介绍", url: u, kind: .wikipedia))
            }
            if let u = URL(string: "https://parks.tas.gov.au/") {
                links.append(GuideReferenceLink(id: "g-parks-nut", title: "Tasmania Parks 保护区官网", subtitle: "查看国家公园与保护区步道及注意事项", url: u, kind: .officialPark))
            }
        case "tas-dolerite-cliffs":
            if let u = wikiArticleURL(lang: "en", title: "Tasman National Park") {
                links.append(GuideReferenceLink(id: "g-wiki-tasman", title: "Wikipedia: Tasman National Park（塔斯曼海崖）", subtitle: "南半球最高柱状辉绿岩海崖与海蚀地貌", url: u, kind: .wikipedia))
            }
            if let u = wikiArticleURL(lang: "en", title: "Tessellated pavement") {
                links.append(GuideReferenceLink(id: "g-wiki-tess", title: "Wikipedia: Tessellated Pavement（棋盘石）", subtitle: "揭秘天然方格海岸岩台的地质成因", url: u, kind: .wikipedia))
            }
            if let u = URL(string: "https://parks.tas.gov.au/things-to-do/60-great-short-walks") {
                links.append(GuideReferenceLink(id: "g-parks-tasman", title: "Tasmania Parks 60 条精选短途步道官网", subtitle: "塔斯曼半岛海崖步道难度与安全须知", url: u, kind: .officialPark))
            }
        case "tas-organ-pipes":
            if let u = wikiArticleURL(lang: "en", title: "Mount Wellington (Tasmania)") {
                links.append(GuideReferenceLink(id: "g-wiki-wellington", title: "Wikipedia: kunanyi / Mount Wellington", subtitle: "威灵顿山风琴管辉绿岩柱与气候特征", url: u, kind: .wikipedia))
            }
            if let u = URL(string: "https://wellingtonpark.org.au/") {
                links.append(GuideReferenceLink(id: "g-official-wellington", title: "Wellington Park 官方网站", subtitle: "查看山顶道路实时开放状态与观景台指南", url: u, kind: .officialPark))
            }
        default:
            if let u = wikiSearchURL(lang: "en", query: feature.title) {
                links.append(GuideReferenceLink(id: "g-wiki-\(feature.id)", title: "Wikipedia 查阅：\(feature.title)", subtitle: "了解更多地貌成因与地质背景", url: u, kind: .wikipedia))
            }
        }

        if let macroURL = macrostratMapURL(for: stop) {
            links.append(
                GuideReferenceLink(
                    id: "g-macro-\(feature.id)",
                    title: "Macrostrat 交互式地质图",
                    subtitle: "在世界地质图上定位该站点岩层结构",
                    url: macroURL,
                    kind: .geologyDB
                )
            )
        }

        return links
    }

    private static func safetyLinks(for stop: TripWeatherStop, isTasmania: Bool) -> [GuideReferenceLink] {
        var links: [GuideReferenceLink] = []
        if isTasmania {
            if let alert = URL(string: "https://alert.tas.gov.au/") {
                links.append(
                    GuideReferenceLink(
                        id: "safe-tasalert",
                        title: "TasALERT 塔州官方实时预警地图",
                        subtitle: "查看封路、山火、洪水与极端天气官方通报",
                        url: alert,
                        kind: .officialPark
                    )
                )
            }
            if let parks = URL(string: "https://parks.tas.gov.au/explore-our-parks/know-before-you-go/alerts") {
                links.append(
                    GuideReferenceLink(
                        id: "safe-tasparks",
                        title: "Tasmania Parks 景区安全与封路公告",
                        subtitle: "步道关闭通知与国家公园最新动态",
                        url: parks,
                        kind: .officialPark
                    )
                )
            }
            if let pass = URL(string: "https://parks.tas.gov.au/explore-our-parks/know-before-you-go/park-passes-and-entry-fees") {
                links.append(
                    GuideReferenceLink(
                        id: "safe-taspass",
                        title: "Tasmania Parks 国家公园门票（Parks Pass）",
                        subtitle: "核对车辆通票与摇篮山接驳车票价",
                        url: pass,
                        kind: .officialPark
                    )
                )
            }
        } else if let search = webSearchURL(query: "\(stop.name) road conditions safety alerts") {
            links.append(
                GuideReferenceLink(
                    id: "safe-global-\(stop.id)",
                    title: "查询 \(stop.name) 实时路况与景区公告",
                    subtitle: "出发前确认天气预警与道路通行情况",
                    url: search,
                    kind: .search
                )
            )
        }
        return links
    }

    // MARK: - 区域特色美食与当地体验知识库

    private struct LocalTip {
        let id: String
        let title: String
        let subtitle: String
        let tag: String
        let englishSubtitle: String?
        let links: [GuideReferenceLink]
    }

    private struct LocalRegionBundle {
        let intro: String
        let foods: [LocalTip]
        let cultures: [LocalTip]
    }

    private static func localHighlights(for stop: TripWeatherStop, savedFoodPlaces: [TripPlace]) -> LocalRegionBundle {
        let lat = stop.latitude
        let lon = stop.longitude
        let lower = stop.name.lowercased()
        let stopLoc = CLLocation(latitude: lat, longitude: lon)

        // 自动找出该站 25km 内用户自己收藏的餐厅，优先放进美食预记清单
        let nearbySavedFoods: [LocalTip] = savedFoodPlaces
            .compactMap { place -> (TripPlace, CLLocationDistance)? in
                guard let c = place.validCoordinate else { return nil }
                let dist = stopLoc.distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude))
                guard dist <= 25_000 else { return nil }
                return (place, dist)
            }
            .sorted { $0.1 < $1.1 }
            .prefix(2)
            .map { pair in
                let place = pair.0
                let note = place.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                var placeLinks: [GuideReferenceLink] = []
                if let gSearch = webSearchURL(query: "\(place.name) Tasmania menu reviews") {
                    placeLinks.append(
                        GuideReferenceLink(
                            id: "food-g-\(place.id.uuidString.prefix(8))",
                            title: "Google 查看菜单、营业时间与评价",
                            subtitle: "提前确认当天是否营业或需要预约",
                            url: gSearch,
                            kind: .search
                        )
                    )
                }
                if let c = place.validCoordinate,
                   let mapURL = appleMapsURL(name: place.name, coordinate: c) {
                    placeLinks.append(
                        GuideReferenceLink(
                            id: "food-map-\(place.id.uuidString.prefix(8))",
                            title: "在地图中查看位置与路线",
                            subtitle: place.address.isEmpty ? "一键查看餐厅周边与驾车时间" : place.address,
                            url: mapURL,
                            kind: .officialPark
                        )
                    )
                }
                return LocalTip(
                    id: "saved-\(place.id.uuidString.prefix(8))",
                    title: "🍽️ 已收藏餐厅：\(place.name)",
                    subtitle: note.isEmpty ? (place.address.isEmpty ? "行程内已收藏的周边推荐美食。" : place.address) : note,
                    tag: "好友/行程收藏",
                    englishSubtitle: place.address.isEmpty ? nil : place.address,
                    links: placeLinks
                )
            }

        // 塔斯马尼亚各分站专属向导
        if lat >= -43.8 && lat <= -40.5 && lon >= 144.4 && lon <= 148.6 {
            // Maria Island
            if lon > 147.6 && lat > -42.9 && lat < -42.3 || lower.contains("maria") || lower.contains("triabunna") {
                return LocalRegionBundle(
                    intro: "无车离岛生态天堂：自带干粮与饮水，岛上零商店，主打近距离偶遇袋熊与 2.9 亿年化石悬崖。",
                    foods: nearbySavedFoods + [
                        LocalTip(
                            id: "maria-picnic",
                            title: "🥪 上岛前备好干粮与热水（岛上无餐厅）",
                            subtitle: "Maria Island 全岛无商业餐饮，建议在 Triabunna 码头附近先买好三明治、咖啡和足够饮用水。",
                            tag: "必看提醒",
                            englishSubtitle: "Triabunna Ferry & Visitor Info",
                            links: [
                                URL(string: "https://encountermaria.com.au/").map {
                                    GuideReferenceLink(id: "maria-ferry", title: "Encounter Maria 渡轮官网", subtitle: "查询 Triabunna 往返船班、行李与岛上补给须知", url: $0, kind: .officialPark)
                                }
                            ].compactMap { $0 }
                        ),
                        LocalTip(
                            id: "east-oyster",
                            title: "🦪 东海岸现开太平洋生蚝",
                            subtitle: "东海岸冷水海域出产极鲜甜的太平洋生蚝，沿途路过蚝场（如 Lease 65 等）非常适合顺路打卡。",
                            tag: "东岸名物",
                            englishSubtitle: "Tasmanian Pacific Oysters",
                            links: [
                                wikiArticleURL(lang: "en", title: "Pacific oyster").map {
                                    GuideReferenceLink(id: "oyster-wiki", title: "Wikipedia: Pacific Oyster（太平洋生蚝）", subtitle: "了解冷水生蚝的风味特点与养殖文化", url: $0, kind: .wikipedia)
                                },
                                webSearchURL(query: "Tasmania East Coast oyster farm").map {
                                    GuideReferenceLink(id: "oyster-search", title: "查看东海岸沿途生蚝农场", subtitle: "顺路检索周边评分最高的生蚝打卡点", url: $0, kind: .search)
                                }
                            ].compactMap { $0 }
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "maria-darlington",
                            title: "🏛️ 达灵顿（Darlington）世界遗产流放遗址",
                            subtitle: "19 世纪砖石监舍与谷仓完整保留在海边草坪上，与野生袋熊同框非常有历史反差感。",
                            tag: "世界遗产",
                            englishSubtitle: "Darlington Probation Station (UNESCO)",
                            links: [
                                wikiArticleURL(lang: "en", title: "Darlington Probation Station").map {
                                    GuideReferenceLink(id: "darlington-wiki", title: "Wikipedia: Darlington Probation Station", subtitle: "UNESCO 世界文化遗产澳洲流放地遗址历史", url: $0, kind: .wikipedia)
                                },
                                URL(string: "https://parks.tas.gov.au/explore-our-parks/maria-island-national-park").map {
                                    GuideReferenceLink(id: "darlington-parks", title: "Tasmania Parks 达灵顿官方导览", subtitle: "历史建筑群导览图与岛上步道路线", url: $0, kind: .officialPark)
                                }
                            ].compactMap { $0 }
                        )
                    ]
                )
            }

            // 摇篮山 / Tullah
            if lon < 146.3 && lat > -42.4 && lat < -41.3 || lower.contains("tullah") || lower.contains("摇篮山") || lower.contains("cradle") {
                return LocalRegionBundle(
                    intro: "塔州西部高地与世界遗产荒原：天气瞬息万变，湖光山色、古老雨林与傍晚袋熊是绝对主角。",
                    foods: nearbySavedFoods + [
                        LocalTip(
                            id: "tas-leatherwood",
                            title: "🍯 塔州特有革木蜂蜜（Leatherwood Honey）",
                            subtitle: "只产自塔州西部古老温带雨林革木树，花香浓郁独特，沿途小镇商店都能买到正宗小罐装。",
                            tag: "西部特产",
                            englishSubtitle: "Eucryphia lucida · Leatherwood Honey",
                            links: [
                                wikiArticleURL(lang: "en", title: "Eucryphia lucida").map {
                                    GuideReferenceLink(id: "leatherwood-wiki", title: "Wikipedia: Eucryphia lucida（塔州革木）", subtitle: "了解这种仅生长在塔州西部雨林的珍稀蜜源树", url: $0, kind: .wikipedia)
                                }
                            ].compactMap { $0 }
                        ),
                        LocalTip(
                            id: "tullah-lodge-dinner",
                            title: "🍲 高地热食与提前订餐",
                            subtitle: "Tullah 与摇篮山周边夜间餐厅极少且关门早（常在 19:30–20:00 截单），建议提前确认晚餐或备好食材。",
                            tag: "避坑提醒",
                            englishSubtitle: "Tullah & Cradle Mountain Dining",
                            links: [
                                webSearchURL(query: "Cradle Mountain Tullah restaurants opening hours").map {
                                    GuideReferenceLink(id: "tullah-dining", title: "查看摇篮山 / Tullah 周边餐厅营业时间", subtitle: "提前确认截单时间避免扑空", url: $0, kind: .search)
                                }
                            ].compactMap { $0 }
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "dove-lake-loop",
                            title: "🥾 鸽子湖环湖栈道（Dove Lake Circuit）",
                            subtitle: "约 6 公里平缓环线（2 小时），必拍标志性白色船屋 Boatshed 倒影与锯齿状辉绿岩山峰。",
                            tag: "经典必走",
                            englishSubtitle: "Dove Lake Circuit · 6 km Loop",
                            links: [
                                URL(string: "https://parks.tas.gov.au/explore-our-parks/cradle-mountain/cradle-mountain-shuttle-bus-information").map {
                                    GuideReferenceLink(id: "dove-parks", title: "Tasmania Parks: 摇篮山接驳车与鸽子湖指南", subtitle: "官方接驳巴士时间、票价与通行规则", url: $0, kind: .officialPark)
                                },
                                wikiArticleURL(lang: "en", title: "Dove Lake (Tasmania)").map {
                                    GuideReferenceLink(id: "dove-wiki", title: "Wikipedia: Dove Lake（鸽子湖）", subtitle: "冰川湖背景与船屋历史故事", url: $0, kind: .wikipedia)
                                }
                            ].compactMap { $0 }
                        )
                    ]
                )
            }

            // Stanley 斯坦利
            if lon < 146.0 && lat >= -41.3 || lower.contains("stanley") || lower.contains("斯坦利") {
                return LocalRegionBundle(
                    intro: "童话般的西北火山脚渔村：下午登 The Nut 看海湾全景，晚上吃鲜甜龙虾并蹲守小蓝企鹅归巢。",
                    foods: nearbySavedFoods + [
                        LocalTip(
                            id: "stanley-crayfish",
                            title: "🦞 斯坦利南澳岩龙虾（Southern Rock Lobster）",
                            subtitle: "Stanley 是塔州西北海鲜重镇，Hursey Seafoods 的现煮岩龙虾与炸鱼薯条非常出名。",
                            tag: "当地必吃",
                            englishSubtitle: "Jasus edwardsii · Southern Rock Lobster",
                            links: [
                                wikiArticleURL(lang: "en", title: "Jasus edwardsii").map {
                                    GuideReferenceLink(id: "lobster-wiki", title: "Wikipedia: Southern Rock Lobster（南澳岩龙虾）", subtitle: "了解南半球冷水岩龙虾的生态与渔业背景", url: $0, kind: .wikipedia)
                                },
                                webSearchURL(query: "Hursey Seafoods Stanley Tasmania").map {
                                    GuideReferenceLink(id: "hursey-search", title: "查看 Hursey Seafoods 营业时间与菜单", subtitle: "确认码头海鲜店当日现煮龙虾供应", url: $0, kind: .search)
                                }
                            ].compactMap { $0 }
                        ),
                        LocalTip(
                            id: "stanley-beef",
                            title: "🥩 Cape Grim 草饲牛肉",
                            subtitle: "西北角拥有全球最纯净空气之一，Cape Grim 牧场牛肉在当地酒馆和烤肉店必点。",
                            tag: "西北名产",
                            englishSubtitle: "Cape Grim Tasmania Beef",
                            links: [
                                wikiArticleURL(lang: "en", title: "Cape Grim").map {
                                    GuideReferenceLink(id: "capegrim-wiki", title: "Wikipedia: Cape Grim（全球最纯净空气监测站）", subtitle: "了解西北角的独特海洋气流与牧场环境", url: $0, kind: .wikipedia)
                                },
                                URL(string: "https://www.stanleytasmania.com.au/eat-drink/").map {
                                    GuideReferenceLink(id: "stanley-eat", title: "Stanley 当地餐饮指南", subtitle: "查看小镇酒馆、海鲜与本地牛肉餐厅推荐", url: $0, kind: .officialPark)
                                }
                            ].compactMap { $0 }
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "stanley-historic",
                            title: "🏡 19 世纪百年渔村主街与 The Nut 缆车",
                            subtitle: "主街保留了大量维多利亚时期木屋，可乘露天吊椅缆车直上火山平顶俯瞰双月海湾。",
                            tag: "复古小镇",
                            englishSubtitle: "Stanley, Tasmania",
                            links: [
                                wikiArticleURL(lang: "en", title: "Stanley, Tasmania").map {
                                    GuideReferenceLink(id: "stanley-wiki", title: "Wikipedia: Stanley, Tasmania", subtitle: "了解百年渔村殖民历史与建筑风貌", url: $0, kind: .wikipedia)
                                },
                                URL(string: "https://www.stanleytasmania.com.au/eat-drink/").map {
                                    GuideReferenceLink(id: "stanley-local", title: "The Stanley Tasmania 城镇指南", subtitle: "浏览小镇吃住玩与主街老建筑信息", url: $0, kind: .officialPark)
                                }
                            ].compactMap { $0 }
                        )
                    ]
                )
            }

            // 塔斯曼半岛
            if lat <= -42.9 && lon >= 147.6 || lower.contains("koonya") || lower.contains("pennicott") || lower.contains("塔斯曼") {
                return LocalRegionBundle(
                    intro: "南大洋 300 米海崖奇观与历史遗迹区：出海看海狗海崖、日出拍棋盘石，感受天涯海角质感。",
                    foods: nearbySavedFoods + [
                        LocalTip(
                            id: "tasman-lavender",
                            title: "🍦 亚瑟港薰衣草冰淇淋 & 本地苹果酒",
                            subtitle: "半岛沿途有 Port Arthur Lavender 庄园的薰衣草冰淇淋，以及塔州传统精酿苹果酒（Cider）。",
                            tag: "沿途小食",
                            englishSubtitle: "Port Arthur Lavender & Tasmanian Cider",
                            links: [
                                webSearchURL(query: "Port Arthur Lavender Farm Tasmania").map {
                                    GuideReferenceLink(id: "lavender-search", title: "查看 Port Arthur Lavender 庄园与营业时间", subtitle: "确认沿途打卡位置与季节花期", url: $0, kind: .search)
                                }
                            ].compactMap { $0 }
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "tasman-arches",
                            title: "🌊 塔斯曼拱门、魔鬼厨房与棋盘石连游",
                            subtitle: "都在主路几分钟车程内，建议清晨先拍棋盘石日出，再串游海蚀拱门与 3 小时海上游船。",
                            tag: "黄金机位",
                            englishSubtitle: "Tasman Peninsula & Pennicott Cruise",
                            links: [
                                URL(string: "https://www.tasmancruises.com.au/").map {
                                    GuideReferenceLink(id: "pennicott-official", title: "Pennicott 塔斯曼岛游船官网", subtitle: "查看登船点、签到时间与海上野生动物亮点", url: $0, kind: .officialPark)
                                },
                                URL(string: "https://parks.tas.gov.au/things-to-do/60-great-short-walks").map {
                                    GuideReferenceLink(id: "tasman-parks", title: "Tasmania Parks 精选步道官网", subtitle: "查看塔斯曼半岛海崖步道与观景台须知", url: $0, kind: .officialPark)
                                }
                            ].compactMap { $0 }
                        )
                    ]
                )
            }

            // 霍巴特 / 朗塞斯顿
            return LocalRegionBundle(
                intro: "塔州美食与人文大本营：海鲜码头、历史砂岩街区、威灵顿山全景与精品烘焙一站集齐。",
                foods: nearbySavedFoods + [
                    LocalTip(
                        id: "hobart-scallop-pie",
                        title: "🥧 塔州国民小吃：咖喱扇贝派（Curried Scallop Pie）",
                        subtitle: "酥脆酥皮里塞满整颗饱满扇贝与微辣咖喱酱，霍巴特和朗塞斯顿的老牌面包房都能买到。",
                        tag: "塔州灵魂小吃",
                        englishSubtitle: "Tasmanian Curried Scallop Pie",
                        links: [
                            wikiArticleURL(lang: "en", title: "Scallop pie").map {
                                GuideReferenceLink(id: "scallop-wiki", title: "Wikipedia: Scallop Pie（塔州扇贝派）", subtitle: "了解这道塔斯马尼亚标志性美食的起源与风味", url: $0, kind: .wikipedia)
                            },
                            webSearchURL(query: "best curried scallop pie Hobart Tasmania").map {
                                GuideReferenceLink(id: "scallop-search", title: "查找霍巴特口碑最好的扇贝派面包房", subtitle: "对比本地人最爱的老字号烘焙店", url: $0, kind: .search)
                            }
                        ].compactMap { $0 }
                    ),
                    LocalTip(
                        id: "hobart-seafood",
                        title: "🐟 塔斯马尼亚三文鱼、生蚝与黑皮诺红酒",
                        subtitle: "冷水海域的肥美三文鱼刺身和本地凉爽气候酿造的 Pinot Noir 是餐桌标配。",
                        tag: "必尝风味",
                        englishSubtitle: "Tasmanian Seafood & Cool-Climate Pinot Noir",
                        links: [
                            webSearchURL(query: "Hobart Tasmania best seafood salmon oyster pinot noir").map {
                                GuideReferenceLink(id: "tas-food-search", title: "查看霍巴特海鲜码头与酒庄推荐", subtitle: "浏览本地口碑最佳的海鲜餐厅与品酒点", url: $0, kind: .search)
                            }
                        ].compactMap { $0 }
                    )
                ],
                cultures: [
                    LocalTip(
                        id: "hobart-salamanca",
                        title: "🎨 萨拉曼卡（Salamanca）与 Battery Point 漫步",
                        subtitle: "1830 年代乔治亚风格砂岩仓库群，周六上午有全塔州最热闹的 Salamanca Market 市集。",
                        tag: "人文地标",
                        englishSubtitle: "Salamanca Place & Market",
                        links: [
                            URL(string: "https://www.salamancamarket.com.au/Home").map {
                                GuideReferenceLink(id: "salamanca-official", title: "Salamanca Market 官方网站", subtitle: "查看周六市集开放时间、摊位地图与交通", url: $0, kind: .officialPark)
                            },
                            wikiArticleURL(lang: "en", title: "Salamanca Place").map {
                                GuideReferenceLink(id: "salamanca-wiki", title: "Wikipedia: Salamanca Place（萨拉曼卡广场）", subtitle: "了解 19 世纪砂岩建筑群与霍巴特港口历史", url: $0, kind: .wikipedia)
                            }
                        ].compactMap { $0 }
                    )
                ]
            )
        }

        // 通用全球目的地向导兜底
        return LocalRegionBundle(
            intro: "已结合该站坐标自动整理生态物种、地质地貌与已收藏餐厅，方便行前快速掌握看点。",
            foods: nearbySavedFoods,
            cultures: [
                LocalTip(
                    id: "global-explore",
                    title: "📍 探索 \(stop.name) 周边风物",
                    subtitle: "建议出发前核对当地营业时间、日出日落光线与天气变化。",
                    tag: "行前准备",
                    englishSubtitle: stop.name,
                    links: [
                        wikiSearchURL(lang: "zh", query: stop.name).map {
                            GuideReferenceLink(id: "global-wiki-\(stop.id)", title: "维基百科查阅：\(stop.name)", subtitle: "快速了解目的地历史、地理与文化背景", url: $0, kind: .wikipedia)
                        }
                    ].compactMap { $0 }
                )
            ]
        )
    }
}
