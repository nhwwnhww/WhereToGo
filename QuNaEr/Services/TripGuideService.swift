import CoreLocation
import Foundation

// MARK: - 行程向导模式数据模型（按行程站/天定制的预记清单）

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

struct TripGuideChecklistItem: Identifiable, Hashable, Sendable {
    let id: String
    let stopID: String
    let stopName: String
    let dayBadge: String?
    let category: GuideItemCategory
    let title: String
    let subtitle: String
    let highlightTag: String?
}

struct TripGuideStopSection: Identifiable, Sendable {
    let id: String
    let stop: TripWeatherStop
    let dayBadge: String?
    let briefIntro: String
    let items: [TripGuideChecklistItem]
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

            let ecoProfile = TripEcosystemService.regionalProfile(for: stop)
            let geoProfile = TripGeologyService.regionalProfile(for: stop)
            let localBundle = localHighlights(for: stop, savedFoodPlaces: foodPlaces)

            var items: [TripGuideChecklistItem] = []

            // 1) 鸟类与奇异动植物（取最值得注意的前 2–3 个代表种）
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
                        highlightTag: species.isEndemic ? "区域特有种" : "高概率偶遇"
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
                        highlightTag: firstFossil.ageText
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
                        highlightTag: firstFeature.rockType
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
                        highlightTag: food.tag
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
                        highlightTag: culture.tag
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
                    highlightTag: "行车注意"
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

    // MARK: - 区域特色美食与当地体验知识库

    private struct LocalTip {
        let id: String
        let title: String
        let subtitle: String
        let tag: String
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
                return LocalTip(
                    id: "saved-\(place.id.uuidString.prefix(8))",
                    title: "🍽️ 已收藏餐厅：\(place.name)",
                    subtitle: note.isEmpty ? (place.address.isEmpty ? "行程内已收藏的周边推荐美食。" : place.address) : note,
                    tag: "好友/行程收藏"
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
                            tag: "必看提醒"
                        ),
                        LocalTip(
                            id: "east-oyster",
                            title: "🦪 东海岸现开太平洋生蚝",
                            subtitle: "东海岸冷水海域出产极鲜甜的太平洋生蚝，沿途路过蚝场（如 Lease 65 等）非常适合顺路打卡。",
                            tag: "东岸名物"
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "maria-darlington",
                            title: "🏛️ 达灵顿（Darlington）世界遗产流放遗址",
                            subtitle: "19 世纪砖石监舍与谷仓完整保留在海边草坪上，与野生袋熊同框非常有历史反差感。",
                            tag: "世界遗产"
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
                            tag: "西部特产"
                        ),
                        LocalTip(
                            id: "tullah-lodge-dinner",
                            title: "🍲 高地热食与提前订餐",
                            subtitle: "Tullah 与摇篮山周边夜间餐厅极少且关门早（常在 19:30–20:00 截单），建议提前确认晚餐或备好食材。",
                            tag: "避坑提醒"
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "dove-lake-loop",
                            title: "🥾 鸽子湖环湖栈道（Dove Lake Circuit）",
                            subtitle: "约 6 公里平缓环线（2 小时），必拍标志性白色船屋 Boatshed 倒影与锯齿状辉绿岩山峰。",
                            tag: "经典必走"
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
                            tag: "当地必吃"
                        ),
                        LocalTip(
                            id: "stanley-beef",
                            title: "🥩 Cape Grim 草饲牛肉",
                            subtitle: "西北角拥有全球最纯净空气之一，Cape Grim 牧场牛肉在当地酒馆和烤肉店必点。",
                            tag: "西北名产"
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "stanley-historic",
                            title: "🏡 19 世纪百年渔村主街与 The Nut 缆车",
                            subtitle: "主街保留了大量维多利亚时期木屋，可乘露天吊椅缆车直上火山平顶俯瞰双月海湾。",
                            tag: "复古小镇"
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
                            tag: "沿途小食"
                        )
                    ],
                    cultures: [
                        LocalTip(
                            id: "tasman-arches",
                            title: "🌊 塔斯曼拱门、魔鬼厨房与棋盘石连游",
                            subtitle: "都在主路几分钟车程内，建议清晨先拍棋盘石日出，再串游海蚀拱门与 3 小时海上游船。",
                            tag: "黄金机位"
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
                        tag: "塔州灵魂小吃"
                    ),
                    LocalTip(
                        id: "hobart-seafood",
                        title: "🐟 塔斯马尼亚三文鱼、生蚝与黑皮诺红酒",
                        subtitle: "冷水海域的肥美三文鱼刺身和本地凉爽气候酿造的 Pinot Noir 是餐桌标配。",
                        tag: "必尝风味"
                    )
                ],
                cultures: [
                    LocalTip(
                        id: "hobart-salamanca",
                        title: "🎨 萨拉曼卡（Salamanca）与 Battery Point 漫步",
                        subtitle: "1830 年代乔治亚风格砂岩仓库群，周六上午有全塔州最热闹的 Salamanca Market 市集。",
                        tag: "人文地标"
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
                    tag: "行前准备"
                )
            ]
        )
    }
}
