import CoreLocation
import Foundation

// MARK: - 沿途地质地貌、泥石流/落石风险与化石分布数据模型

enum GeohazardRiskLevel: String, Sendable {
    case low = "风险较低"
    case moderate = "注意落石/湿滑"
    case elevated = "雨后警惕滑坡"

    var systemImage: String {
        switch self {
        case .low: "checkmark.shield.fill"
        case .moderate: "exclamationmark.triangle.fill"
        case .elevated: "exclamationmark.octagon.fill"
        }
    }
}

enum FossilPresenceLevel: String, Sendable {
    case abundant = "肉眼可见化石"
    case documented = "周边有化石记录"
    case rareIgneous = "火成岩为主 · 罕见"

    var emoji: String {
        switch self {
        case .abundant: "🐚"
        case .documented: "🪨"
        case .rareIgneous: "🌋"
        }
    }
}

struct GeologicalLandformFeature: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let rockType: String
    let ageLabel: String
    let description: String
}

struct FossilHighlightItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let ageText: String
    let formationOrLocation: String
    let detail: String
    let isLivePBDB: Bool
}

struct LiveMacrostratUnit: Sendable {
    let unitName: String
    let rockType: String
    let ageLabel: String
    let description: String
}

struct GeologyRegionProfile: Sendable {
    let regionTitle: String
    let landformBadge: String
    let bedrockSummary: String
    let hazardLevel: GeohazardRiskLevel
    let landslideAndRockfallNote: String
    let roadAndCliffSafetyTips: [String]
    let fossilLevel: FossilPresenceLevel
    let fossilSummary: String
    let features: [GeologicalLandformFeature]
    let curatedFossils: [FossilHighlightItem]
}

struct TripGeologyReport: Sendable {
    let stop: TripWeatherStop
    let regionTitle: String
    let landformBadge: String
    let bedrockSummary: String
    let liveRockUnit: LiveMacrostratUnit?
    let hazardLevel: GeohazardRiskLevel
    let rainAmplifiedWarning: String?
    let landslideAndRockfallNote: String
    let roadAndCliffSafetyTips: [String]
    let fossilLevel: FossilPresenceLevel
    let fossilSummary: String
    let features: [GeologicalLandformFeature]
    let fossils: [FossilHighlightItem]
    let isLiveGeologyBacked: Bool
    let fetchedAt: Date
}

// MARK: - 地质、地貌与化石查询服务（Macrostrat + PBDB 公共接口 + 区域地质图鉴）

actor TripGeologyService {
    static let shared = TripGeologyService()

    private struct CacheEntry {
        let report: TripGeologyReport
        let expiresAt: Date
    }

    private var cache: [String: CacheEntry] = [:]
    private let cacheTTL: TimeInterval = 60 * 60

    func fetchGeologyReport(
        for stop: TripWeatherStop,
        tripStartDate: Date,
        tripEndDate: Date,
        forceRefresh: Bool = false
    ) async -> TripGeologyReport {
        if !forceRefresh, let entry = cache[stop.id], entry.expiresAt > .now {
            return entry.report
        }

        let profile = Self.regionalProfile(for: stop)

        async let liveUnit = fetchMacrostratUnit(coord: stop.coordinate)
        async let liveFossils = fetchPBDBFossils(coord: stop.coordinate)
        async let weatherReport = try? TripWeatherService.shared.fetchReport(
            for: stop,
            tripStartDate: tripStartDate,
            tripEndDate: tripEndDate
        )

        let unit = await liveUnit
        let pbdbFossils = await liveFossils
        let weather = await weatherReport

        // 结合实时降雨概率，动态评估泥石流/落石预警等级
        let maxRecentRain = weather?.daily.prefix(3).map(\.precipitationProbability).max() ?? 0
        var finalHazard = profile.hazardLevel
        var rainWarning: String?
        if maxRecentRain >= 50 {
            if finalHazard == .low {
                finalHazard = .moderate
            } else {
                finalHazard = .elevated
            }
            rainWarning = "近 3 天降雨概率最高 \(maxRecentRain)%，山区盘山路与陡坡边坡土石易松动，请留意落石、积水与泥流。"
        }

        // 合并精选化石亮点与 PBDB 实时记录
        let combinedFossils = profile.curatedFossils + pbdbFossils
        let finalFossilLevel: FossilPresenceLevel
        if profile.fossilLevel == .abundant {
            finalFossilLevel = .abundant
        } else if !pbdbFossils.isEmpty || profile.fossilLevel == .documented {
            finalFossilLevel = .documented
        } else {
            finalFossilLevel = .rareIgneous
        }

        let bedrockText: String
        if let unit {
            bedrockText = "\(profile.bedrockSummary) 实测基岩地层：\(unit.unitName)（\(unit.ageLabel)）。"
        } else {
            bedrockText = profile.bedrockSummary
        }

        let report = TripGeologyReport(
            stop: stop,
            regionTitle: profile.regionTitle,
            landformBadge: profile.landformBadge,
            bedrockSummary: bedrockText,
            liveRockUnit: unit,
            hazardLevel: finalHazard,
            rainAmplifiedWarning: rainWarning,
            landslideAndRockfallNote: profile.landslideAndRockfallNote,
            roadAndCliffSafetyTips: profile.roadAndCliffSafetyTips,
            fossilLevel: finalFossilLevel,
            fossilSummary: profile.fossilSummary,
            features: profile.features,
            fossils: combinedFossils,
            isLiveGeologyBacked: unit != nil || !pbdbFossils.isEmpty,
            fetchedAt: .now
        )

        cache[stop.id] = CacheEntry(report: report, expiresAt: Date().addingTimeInterval(cacheTTL))
        return report
    }

    // MARK: - 1. Macrostrat 全球地质图 API（免费免 Key）

    private func fetchMacrostratUnit(coord: CLLocationCoordinate2D) async -> LiveMacrostratUnit? {
        var components = URLComponents(string: "https://macrostrat.org/api/v2/geologic_units/map")!
        components.queryItems = [
            URLQueryItem(name: "lat", value: String(format: "%.4f", coord.latitude)),
            URLQueryItem(name: "lng", value: String(format: "%.4f", coord.longitude)),
            URLQueryItem(name: "scale", value: "medium")
        ]
        guard let url = components.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("WhereToGo-iOS/1.0 (Travel Geology Guide)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(MacrostratResponse.self, from: data)
            guard let first = decoded.success?.data.first else { return nil }

            let name = first.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let lith = first.lith?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let descrip = first.descrip?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let ageStr: String
            if let bAge = first.bAge, let tAge = first.tAge, bAge > 0 {
                ageStr = String(format: "%.0f–%.0f 百万年前", bAge, tAge)
            } else if let tInt = first.tIntName, !tInt.isEmpty {
                ageStr = tInt
            } else {
                ageStr = "地质年代待定"
            }

            guard !name.isEmpty || !lith.isEmpty else { return nil }
            return LiveMacrostratUnit(
                unitName: name.isEmpty ? "区域基岩单元" : name,
                rockType: lith.isEmpty ? "复合岩层" : lith,
                ageLabel: ageStr,
                description: descrip
            )
        } catch {
            return nil
        }
    }

    // MARK: - 2. Paleobiology Database (PBDB) 全球化石数据库 API（免费免 Key）

    private func fetchPBDBFossils(coord: CLLocationCoordinate2D) async -> [FossilHighlightItem] {
        let delta = 0.35 // 约 ±35km 范围
        var components = URLComponents(string: "https://paleobiodb.org/data1.2/colls/list.json")!
        components.queryItems = [
            URLQueryItem(name: "latmin", value: String(format: "%.3f", coord.latitude - delta)),
            URLQueryItem(name: "latmax", value: String(format: "%.3f", coord.latitude + delta)),
            URLQueryItem(name: "lngmin", value: String(format: "%.3f", coord.longitude - delta)),
            URLQueryItem(name: "lngmax", value: String(format: "%.3f", coord.longitude + delta)),
            URLQueryItem(name: "show", value: "time,strat,lith"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("WhereToGo-iOS/1.0 (Travel Geology Guide)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return []
            }
            let decoded = try JSONDecoder().decode(PBDBResponse.self, from: data)
            return decoded.records.compactMap { rec -> FossilHighlightItem? in
                guard let name = rec.nam?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
                    return nil
                }
                let ageText: String
                if let eInt = rec.oei, !eInt.isEmpty {
                    if let eag = rec.eag, eag > 0 {
                        ageText = "\(eInt) · 约 \(Int(eag.rounded())) Ma"
                    } else {
                        ageText = eInt
                    }
                } else if let eag = rec.eag, eag > 0 {
                    ageText = "约 \(Int(eag.rounded())) 百万年前"
                } else {
                    ageText = "古生物记录"
                }

                let formation = rec.sfm?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "周边化石记录点"
                let lith = rec.lt1?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "沉积岩层"
                let detail = "PBDB 科研数据库实录点位，岩性以 \(lith) 为主，说明该大区地层具有古生物化石产出背景。"

                return FossilHighlightItem(
                    id: "pbdb-\(rec.oid ?? name)",
                    name: name,
                    ageText: ageText,
                    formationOrLocation: formation,
                    detail: detail,
                    isLivePBDB: true
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - 区域地质大区识别与精选图鉴

    nonisolated static func regionalProfile(for stop: TripWeatherStop) -> GeologyRegionProfile {
        let lat = stop.latitude
        let lon = stop.longitude

        // 塔斯马尼亚全岛（lat: -43.8 ... -40.5, lon: 144.4 ... 148.6）
        if lat >= -43.8 && lat <= -40.5 && lon >= 144.4 && lon <= 148.6 {
            return tasmaniaGeologyProfile(lat: lat, lon: lon, stopName: stop.name)
        }

        // 澳大利亚东岸
        if lat >= -39.5 && lat <= -10.0 && lon >= 140.0 && lon <= 154.0 {
            return GeologyRegionProfile(
                regionTitle: "澳洲东岸大分水岭与沉积盆地",
                landformBadge: "砂岩峡谷 · 海岸侵蚀台地",
                bedrockSummary: "沿线主要穿行于古生代至中生代沉积砂岩、页岩及新生代玄武岩高原，海岸常见海蚀崖与岬角砂滩。",
                hazardLevel: .low,
                landslideAndRockfallNote: "常规天气泥石流风险低；但强风暴雨后山区弯道偶有边坡落石与路面积水，注意交通警示牌。",
                roadAndCliffSafetyTips: [
                    "雨后山区路段留意路肩碎石与小型滑塌提示",
                    "海岸砂岩悬崖边缘较松脆，拍照请勿靠近悬崖边缘"
                ],
                fossilLevel: .documented,
                fossilSummary: "沉积盆地砂岩与煤系地层周边存在植物叶片（如舌羊齿）与海相贝类化石科研记录。",
                features: [
                    GeologicalLandformFeature(
                        id: "au-sandstone",
                        title: "砂岩台地与海蚀崖",
                        rockType: "石英砂岩 / 页岩",
                        ageLabel: "三叠纪–二叠纪",
                        description: "层理清晰的沉积岩在海浪与雨水侵蚀下形成壮观悬崖与天然拱门。"
                    )
                ],
                curatedFossils: []
            )
        }

        return GeologyRegionProfile(
            regionTitle: "\(stop.name) 周边地质大区",
            landformBadge: "全球地质图与化石库实时检索",
            bedrockSummary: "已接入 Macrostrat 全球地质图与 PBDB 古生物数据库，为你实时检索途经区域的基岩年代与化石记录。",
            hazardLevel: .low,
            landslideAndRockfallNote: "常规天气地质风险较低；若途经山区峡谷且遇连续降雨，请注意边坡落石与泥石流警示牌。",
            roadAndCliffSafetyTips: [
                "连续强降雨后避免在陡峭山体坡脚长时间停车",
                "进入国家公园或自然保护区时请遵守栈道边界"
            ],
            fossilLevel: .documented,
            fossilSummary: "已为你检索周边 35 公里内的古生物化石科研记录点。",
            features: [],
            curatedFossils: []
        )
    }

    private nonisolated static func tasmaniaGeologyProfile(
        lat: Double,
        lon: Double,
        stopName: String
    ) -> GeologyRegionProfile {
        let lower = stopName.lowercased()

        // 1. 东海岸 Maria Island / Triabunna（世界级化石悬崖 + 彩绘悬崖）
        if lon > 147.6 && lat > -42.9 && lat < -42.3 || lower.contains("maria") || lower.contains("triabunna") {
            return GeologyRegionProfile(
                regionTitle: "东海岸 · 二叠纪冰海化石与三叠纪彩绘砂岩区",
                landformBadge: "化石悬崖 · 铁质纹理砂岩海崖",
                bedrockSummary: "Maria Island 是全塔州地质教科书级别的露天博物馆：北岸为 2.9 亿年前二叠纪冰海沉积灰岩（Fossil Cliffs），西岸为含氧化铁条带的三叠纪彩绘砂岩（Painted Cliffs）。",
                hazardLevel: .low,
                landslideAndRockfallNote: "全岛与东海岸主路几乎无泥石流风险；但 Fossil Cliffs 和 Painted Cliffs 属于垂直风化岩壁，顶部和岩底有局部碎石剥落风险。",
                roadAndCliffSafetyTips: [
                    "Painted Cliffs 务必在退潮前后 2 小时前往，涨潮时海浪会淹没底部岩台",
                    "不要在垂直砂岩或灰岩崖壁正下方长时间停留，注意上方风化落石",
                    "严禁敲打或带走任何化石与岩石，Maria Island 全岛为严格国家公园保护区"
                ],
                fossilLevel: .abundant,
                fossilSummary: "高概率肉眼可见！Maria Island 北岸的 Fossil Cliffs 岩壁与掉落岩块上密布 2.9 亿年前的巨型双壳贝类、腕足类与海百合化石。",
                features: [
                    GeologicalLandformFeature(
                        id: "tas-fossil-cliffs",
                        title: "Fossil Cliffs（二叠纪化石悬崖）",
                        rockType: "含冰川漂砾海相石灰岩",
                        ageLabel: "早二叠世 · 约 2.9 亿年前",
                        description: "当年塔州位于南极圈附近，冰山融化掉落的砾石与海底贝壳共同压实成岩，形成罕见的“冰海化石壁”。"
                    ),
                    GeologicalLandformFeature(
                        id: "tas-painted-cliffs",
                        title: "Painted Cliffs（彩绘砂岩悬崖）",
                        rockType: "三叠纪石英砂岩（利塞冈环）",
                        ageLabel: "三叠纪 · 约 2.4 亿年前",
                        description: "地下水携带氧化铁渗透砂岩孔隙，经过漫长化学沉淀形成橙红、赭黄交织的波浪状天然油画纹理。"
                    )
                ],
                curatedFossils: [
                    FossilHighlightItem(
                        id: "tas-eurydesma",
                        name: "欧拉蛤（Eurydesma）巨型冷水双壳类",
                        ageText: "早二叠世 · 约 2.9 亿年前",
                        formationOrLocation: "Maria Island Fossil Cliffs",
                        detail: "壳体厚重如拳头大小，是冈瓦纳古陆冷水冰海的标志性指相化石，在北岸崖壁底部岩块上肉眼清晰可见。",
                        isLivePBDB: false
                    ),
                    FossilHighlightItem(
                        id: "tas-spiriferid",
                        name: "石燕贝（Spiriferid 腕足类）与海百合茎",
                        ageText: "二叠纪 · 约 2.8–2.9 亿年前",
                        formationOrLocation: "Fossil Cliffs 灰岩层",
                        detail: "呈展翼扇形纹路（石燕贝）和串珠圆环状（海百合茎），常与苔藓虫化石密集成层出现。",
                        isLivePBDB: false
                    )
                ]
            )
        }

        // 2. 摇篮山 / Tullah 西部冰川与古老石英岩山地
        if lon < 146.3 && lat > -42.4 && lat < -41.3 || lower.contains("tullah") || lower.contains("摇篮山") || lower.contains("cradle") {
            return GeologyRegionProfile(
                regionTitle: "西部高地 · 冰川冰斗湖与侏罗纪辉绿岩峰群",
                landformBadge: "更新世冰川地貌 · 陡峭山地公路",
                bedrockSummary: "由超过 6 亿年前的前寒武纪变质石英岩基底、以及 1.65 亿年前侏罗纪辉绿岩山峰组成，在末次冰期被巨大冰川雕琢出鸽子湖等深邃冰斗湖与 U 形谷。",
                hazardLevel: .moderate,
                landslideAndRockfallNote: "塔州降水最充沛的区域！一般晴天无泥石流，但连续强降雨后 Murchison Hwy / Tullah 周边盘山路存在**边坡落石、碎石滑塌与局部路面积水**风险。",
                roadAndCliffSafetyTips: [
                    "雨天经过盘山切坡路段（尤其弯道内侧）请减速，留意路面滚落的碎石块",
                    "高山碎石坡（Scree Slope）雨后极滑，徒步请穿防滑徒步鞋并留在木栈道内",
                    "若遇暴雨导致山溪暴涨，切勿强行涉水通过低洼路段"
                ],
                fossilLevel: .documented,
                fossilSummary: "摇篮山主体为古老变质石英岩与火成辉绿岩（本身不含化石），但西部 Tullah / Zeehan 周边寒武–奥陶纪海相地层有古老三叶虫与腕足类化石记录。",
                features: [
                    GeologicalLandformFeature(
                        id: "tas-dove-lake-cirque",
                        title: "鸽子湖冰斗湖与辉绿岩角峰",
                        rockType: "侏罗纪辉绿岩 + 前寒武纪石英岩",
                        ageLabel: "6 亿年前基底 / 1.8 万年前冰川雕琢",
                        description: "山峰上部锯齿状岩壁为坚硬辉绿岩，下方白色闪亮岩层为古老石英岩，湖盆是冰川刨蚀出的深槽。"
                    ),
                    GeologicalLandformFeature(
                        id: "tas-west-mineral-belt",
                        title: "Mount Read 寒武纪火山矿化带",
                        rockType: "流纹岩 / 火山碎屑岩",
                        ageLabel: "寒武纪 · 约 5 亿年前",
                        description: "Tullah 周边属于著名的塔州西部矿化带，岩层富含金属矿物，公路边坡常呈现锈红与灰绿交错色。"
                    )
                ],
                curatedFossils: [
                    FossilHighlightItem(
                        id: "tas-cambrian-trilobite",
                        name: "塔州西部寒武纪三叶虫与海相层",
                        ageText: "寒武纪 · 约 5 亿年前",
                        formationOrLocation: "西部 Dundas / Zeehan 古生代岩带",
                        detail: "周边 30–40km 沉积泥岩带曾发现保存完好的寒武纪三叶虫，是澳洲重要的早古生代科研化石区。",
                        isLivePBDB: false
                    )
                ]
            )
        }

        // 3. 西北海岸 Stanley / The Nut 古火山栓
        if lon < 146.0 && lat >= -41.3 || lower.contains("stanley") || lower.contains("斯坦利") {
            return GeologyRegionProfile(
                regionTitle: "西北海岸 · 中新世古火山颈与玄武岩岬角",
                landformBadge: "1250 万年火山栓 · 海岸连岛沙洲",
                bedrockSummary: "Stanley 标志性的平顶巨岩 The Nut 是一座距今约 1250 万年前的火山栓（Volcanic Plug）——外围柔软火山锥被海风侵蚀殆尽，只留下中心凝固的坚硬玄武岩熔岩柱。",
                hazardLevel: .low,
                landslideAndRockfallNote: "西北海岸整体泥石流风险很低；The Nut 四周为陡峭玄武岩崩积坡，大风降雨天登顶步道需防湿滑与零星碎石。",
                roadAndCliffSafetyTips: [
                    "The Nut 登顶步道坡度较陡（也可坐缆车），雨天玄武岩碎石湿滑",
                    "西北岬角常年受咆哮西风带影响，崖顶拍照注意阵风稳住重心"
                ],
                fossilLevel: .rareIgneous,
                fossilSummary: "The Nut 主体为火山岩浆凝固形成的玄武岩，本身不含化石；但西北海岸第三纪海相砂岩局部有古贝类与海洋沉积化石记录。",
                features: [
                    GeologicalLandformFeature(
                        id: "tas-the-nut-plug",
                        title: "The Nut（古火山熔岩柱）",
                        rockType: "中新世碱玄岩 / 玄武岩",
                        ageLabel: "中新世 · 约 1250 万年前",
                        description: "高达 143 米的平顶火山核心，通过沙洲（Tombolo）与陆地相连，是南半球最经典的火山栓地貌之一。"
                    )
                ],
                curatedFossils: []
            )
        }

        // 4. 塔斯曼半岛（300米海蚀柱状辉绿岩悬崖 + 棋盘石）
        if lat <= -42.9 && lon >= 147.6 || lower.contains("koonya") || lower.contains("pennicott") || lower.contains("塔斯曼") {
            return GeologyRegionProfile(
                regionTitle: "塔斯曼半岛 · 300米柱状辉绿岩海崖与棋盘石",
                landformBadge: "南半球最高海崖 · 节理岩台",
                bedrockSummary: "拥有南半球最高的海蚀悬崖（约 300 米），由 1.65 亿年前冈瓦纳古陆裂解时侵入的侏罗纪柱状辉绿岩构成；Eaglehawk Neck 还有罕见的二叠纪棋盘状海岸岩台（Tessellated Pavement）。",
                hazardLevel: .moderate,
                landslideAndRockfallNote: "半岛公路泥石流风险低，但需高度注意**海岸悬崖风化崩塌**与**海蚀平台疯狗浪（King Wave）**。",
                roadAndCliffSafetyTips: [
                    "在 Cape Hauy、Tasman Arch 等海崖观景台切勿翻越护栏，柱状节理边缘有隐性裂隙",
                    "游览棋盘石（Tessellated Pavement）和塔斯曼拱门时注意潮汐表，湿滑岩面防摔倒",
                    "Pennicott 游船航线经过外海涌浪区，晕船者建议提前半小时服药"
                ],
                fossilLevel: .documented,
                fossilSummary: "300 米高海崖为火成辉绿岩（不含化石），但半岛低海拔的二叠纪海相粉砂岩（如棋盘石周边岩层）含有古生代腕足类与贝壳化石印模。",
                features: [
                    GeologicalLandformFeature(
                        id: "tas-dolerite-cliffs",
                        title: "Cape Pillar / Totem Pole 柱状辉绿岩海崖",
                        rockType: "侏罗纪柱状辉绿岩",
                        ageLabel: "中侏罗世 · 约 1.65 亿年前",
                        description: "岩浆冷却收缩形成垂直多边形巨柱，经南大洋巨浪千万年冲击，雕琢出海蚀洞、海蚀拱门与海蚀柱。"
                    ),
                    GeologicalLandformFeature(
                        id: "tas-tessellated",
                        title: "Tessellated Pavement（棋盘石）",
                        rockType: "二叠纪海相粉砂岩",
                        ageLabel: "二叠纪 · 约 2.7 亿年前",
                        description: "地壳应力切割出近乎垂直的方格节理，经海水盐结晶风化后形成天然“地砖”奇观，日出极出片。"
                    )
                ],
                curatedFossils: [
                    FossilHighlightItem(
                        id: "tas-peninsula-brachiopods",
                        name: "二叠纪海相粉砂岩贝壳与腕足类印模",
                        ageText: "二叠纪 · 约 2.6–2.8 亿年前",
                        formationOrLocation: "塔斯曼半岛低海拔海蚀平台",
                        detail: "在粉砂岩海蚀台地的细粒岩层中偶可见贝壳溶蚀印模，反映 2.7 亿年前的浅海沉积环境。",
                        isLivePBDB: false
                    )
                ]
            )
        }

        // 5. 霍巴特 / 朗塞斯顿（威灵顿山风琴管辉绿岩 + 奔流峡谷）
        return GeologyRegionProfile(
            regionTitle: "霍巴特–朗塞斯顿 · 辉绿岩山峰与古河谷盆地",
            landformBadge: "柱状辉绿岩 · 河谷冲积盆地",
            bedrockSummary: "霍巴特背靠由侏罗纪辉绿岩构成的威灵顿山（kunanyi / Organ Pipes 风琴管岩柱），中部公路穿行于肥沃的沉积盆地与牧场，朗塞斯顿则坐拥 1.65 亿年前辉绿岩深切出的奔流峡谷（Cataract Gorge）。",
            hazardLevel: .low,
            landslideAndRockfallNote: "霍巴特与 Midland Highway 主干道整体地质稳定、无泥石流风险；仅威灵顿山盘山公路遇大风、强降雨或冬季降雪时需防山坡落石与道路结冰。",
            roadAndCliffSafetyTips: [
                "登威灵顿山（Mount Wellington）前留意山顶封路通知，风速常比市区大 2–3 倍",
                "奔流峡谷（Cataract Gorge）雨后花岗/辉绿岩河岸光滑，切勿下水或跨越警戒线"
            ],
            fossilLevel: .documented,
            fossilSummary: "山顶辉绿岩为火成岩不含化石，但霍巴特周边山腰与河谷暴露的二叠纪海相粉砂岩及三叠纪砂岩地层有丰富的贝类与植物化石记录。",
            features: [
                GeologicalLandformFeature(
                    id: "tas-organ-pipes",
                    title: "威灵顿山 Organ Pipes（风琴管辉绿岩）",
                    rockType: "侏罗纪柱状辉绿岩",
                    ageLabel: "中侏罗世 · 约 1.65 亿年前",
                    description: "整齐排列的巨型垂直岩柱，覆盖在古老的二叠–三叠纪沉积岩之上，是霍巴特最具辨识度的地质天际线。"
                ),
                GeologicalLandformFeature(
                    id: "tas-cataract-gorge",
                    title: "朗塞斯顿 Cataract Gorge（奔流峡谷）",
                    rockType: "侏罗纪辉绿岩峡谷",
                    ageLabel: "约 1.65 亿年前成岩",
                    description: "南埃斯克河（South Esk River）沿断层裂隙深切坚硬辉绿岩形成的城市级险峻峡谷。"
                )
            ],
            curatedFossils: [
                FossilHighlightItem(
                    id: "tas-hobart-permian",
                    name: "霍巴特周边二叠纪海相贝类地层",
                    ageText: "二叠纪 · 约 2.7 亿年前",
                    formationOrLocation: "Derwent 河谷与威灵顿山腰沉积岩带",
                    detail: "公路切坡与海岸露头中的浅灰色粉砂岩保存了大量冰川海相贝类与苔藓虫化石记录。",
                    isLivePBDB: false
                )
            ]
        )
    }
}

// MARK: - Macrostrat & PBDB 解码模型

private struct MacrostratResponse: Decodable {
    let success: MacrostratSuccess?
}

private struct MacrostratSuccess: Decodable {
    let data: [MacrostratMapUnit]
}

private struct MacrostratMapUnit: Decodable {
    let name: String?
    let lith: String?
    let descrip: String?
    let tIntName: String?
    let bAge: Double?
    let tAge: Double?

    enum CodingKeys: String, CodingKey {
        case name
        case lith
        case descrip
        case tIntName = "t_int_name"
        case bAge = "b_age"
        case tAge = "t_age"
    }
}

private struct PBDBResponse: Decodable {
    let records: [PBDBCollectionRecord]
}

private struct PBDBCollectionRecord: Decodable {
    let oid: String?
    let nam: String?
    let oei: String?
    let eag: Double?
    let sfm: String?
    let lt1: String?
}
