import CoreLocation
import Foundation

struct RadarRouteStop: Identifiable, Equatable {
    let id: String
    let name: String
    let roleLabel: String
    let distanceText: String?
    let coordinate: CLLocationCoordinate2D

    static func == (lhs: RadarRouteStop, rhs: RadarRouteStop) -> Bool {
        lhs.id == rhs.id
    }
}

struct ContextRadarRecommendation {
    let headline: String
    let summary: String
    let recommendedMode: ExploreMode
    let routeStops: [RadarRouteStop]
    let solar: SolarSnapshot
    let weather: LiveWeatherSnapshot?
}

/// 场景雷达（Personal Engine）：融合 GPS + 时间 + 太阳黄金时刻 + 实时天气 + 周边点位，给出当下最优建议与顺路路线。
enum ContextRadarService {
    static func buildRecommendation(
        userLocation: CLLocation,
        solar: SolarSnapshot,
        weather: LiveWeatherSnapshot?,
        nearbyPlaces: [NearbyPlaceItem],
        photoCandidates: [PhotoSpotCandidate]
    ) -> ContextRadarRecommendation {
        let hour = Calendar.current.component(.hour, from: solar.date)
        let isRainy = weather?.isRainy ?? false
        let cloudCover = weather?.cloudCoverPercent ?? 30

        let nearestFood = nearbyPlaces.first { $0.category == .restaurant }
        let nearestAttraction = nearbyPlaces.first { $0.category == .attraction }
        let nearestLandscape = photoCandidates.first { $0.mode == .landscape || $0.mode == .both }
        let nearestPortrait = photoCandidates.first { $0.mode == .portrait || $0.mode == .both }

        var stops: [RadarRouteStop] = []
        let headline: String
        let summary: String
        let recommendedMode: ExploreMode

        if isRainy {
            recommendedMode = .portrait
            headline = "有雨 · 推荐室内人文与美食"
            var text = "当前降雨概率 \(weather?.precipitationProbability ?? 60)%，户外风光光线受限，更适合美术馆/咖啡馆室内人像或找家好餐厅。"
            if let spot = nearestPortrait {
                stops.append(RadarRouteStop(id: spot.id, name: spot.title, roleLabel: "室内/人文机位", distanceText: spot.formattedDistance, coordinate: spot.coordinate))
                text += " 附近 \(spot.formattedDistance ?? "") 有「\(spot.title)」。"
            }
            if let food = nearestFood {
                stops.append(RadarRouteStop(id: food.id, name: food.name, roleLabel: "顺路美食", distanceText: food.formattedDistance, coordinate: food.coordinate))
            }
            summary = text
        } else if solar.phase == .eveningGoldenHour || solar.phase == .morningGoldenHour {
            recommendedMode = .landscape
            headline = "\(solar.phase.rawValue) · 最佳出片窗口"
            let cloudBonus = (25...65).contains(cloudCover) ? "云量 \(cloudCover)%，晚霞/朝霞概率高；" : ""
            var text = "\(cloudBonus)太阳位于\(solar.compassDirection) \(Int(solar.azimuthDegrees.rounded()))°。"
            if let spot = nearestLandscape ?? nearestPortrait {
                stops.append(RadarRouteStop(id: spot.id, name: spot.title, roleLabel: "首选机位", distanceText: spot.formattedDistance, coordinate: spot.coordinate))
                text += " 建议立刻前往「\(spot.title)」（\(spot.formattedDistance ?? "附近")）抢光线。"
            }
            if let food = nearestFood {
                stops.append(RadarRouteStop(id: food.id, name: food.name, roleLabel: "拍完去吃", distanceText: food.formattedDistance, coordinate: food.coordinate))
            }
            summary = text
        } else if solar.phase == .eveningBlueHour || solar.phase == .morningBlueHour {
            recommendedMode = .landscape
            headline = "\(solar.phase.rawValue) · 城市蓝调与建筑"
            var text = "天空冷暖对比最平衡，适合拍城市天际线、桥梁与建筑灯光。"
            if let spot = nearestLandscape ?? nearestPortrait {
                stops.append(RadarRouteStop(id: spot.id, name: spot.title, roleLabel: "蓝调机位", distanceText: spot.formattedDistance, coordinate: spot.coordinate))
                text += " 推荐「\(spot.title)」（\(spot.formattedDistance ?? "附近")）。"
            }
            summary = text
        } else if solar.phase == .night {
            recommendedMode = .nearby
            let clearSky = cloudCover < 25
            headline = clearSky ? "晴朗夜晚 · 夜景/星空或美食" : "夜色已深 · 周边美食与夜景"
            var text = clearSky
                ? "当前云量仅 \(cloudCover)%，视野通透，适合城市夜景或远离光污染拍星空。"
                : "现在适合在附近找家高分餐厅或轻松逛街夜景。"
            if let food = nearestFood {
                stops.append(RadarRouteStop(id: food.id, name: food.name, roleLabel: "附近美食", distanceText: food.formattedDistance, coordinate: food.coordinate))
                text += " 附近有「\(food.name)」（\(food.formattedDistance ?? "")）。"
            } else if let attr = nearestAttraction {
                stops.append(RadarRouteStop(id: attr.id, name: attr.name, roleLabel: "夜间逛点", distanceText: attr.formattedDistance, coordinate: attr.coordinate))
            }
            summary = text
        } else {
            // 日间光线
            let isSoftCloudy = cloudCover >= 65
            if isSoftCloudy || (hour >= 11 && hour <= 15) {
                recommendedMode = .portrait
                headline = isSoftCloudy ? "天然柔光阴天 · 人像绝佳" : "午间强光 · 适合树荫人像或室内展馆"
                var text = isSoftCloudy
                    ? "云量 \(cloudCover)% 像天然柔光箱，拍人像不刺眼。"
                    : "正午太阳高度 \(Int(solar.elevationDegrees.rounded()))°，建议选植物园树荫或美术馆建筑线条。"
                if let spot = nearestPortrait {
                    stops.append(RadarRouteStop(id: spot.id, name: spot.title, roleLabel: "人像机位", distanceText: spot.formattedDistance, coordinate: spot.coordinate))
                    text += " 附近可去「\(spot.title)」（\(spot.formattedDistance ?? "")）。"
                } else if let attr = nearestAttraction {
                    stops.append(RadarRouteStop(id: attr.id, name: attr.name, roleLabel: "附近景点", distanceText: attr.formattedDistance, coordinate: attr.coordinate))
                }
                if let next = solar.nextHighlightLabel {
                    text += " 下一光线节点：\(next)。"
                }
                summary = text
            } else {
                recommendedMode = .nearby
                headline = "日间探索 · 周边吃玩与踩点"
                var text = "光线适中，适合先逛周边景点并提前给日落风光踩点。"
                if let attr = nearestAttraction {
                    stops.append(RadarRouteStop(id: attr.id, name: attr.name, roleLabel: "周边景点", distanceText: attr.formattedDistance, coordinate: attr.coordinate))
                    text += " 推荐先去「\(attr.name)」（\(attr.formattedDistance ?? "")）。"
                }
                if let spot = nearestLandscape {
                    stops.append(RadarRouteStop(id: spot.id, name: spot.title, roleLabel: "日落踩点", distanceText: spot.formattedDistance, coordinate: spot.coordinate))
                }
                summary = text
            }
        }

        return ContextRadarRecommendation(
            headline: headline,
            summary: summary,
            recommendedMode: recommendedMode,
            routeStops: stops,
            solar: solar,
            weather: weather
        )
    }
}
