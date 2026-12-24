import CoreLocation
import Foundation
#if canImport(WeatherKit)
import WeatherKit
#endif

// MARK: - 行程天气与穿衣建议数据模型

enum TripWeatherSource: String, Codable, Sendable {
    case appleWeather = "Apple 天气"
    case openMeteoFallback = "实时气象"

    var isAppleWeather: Bool {
        self == .appleWeather
    }
}

struct TripWeatherStop: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let visitDate: Date?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct TripCurrentWeather: Codable, Sendable {
    let temperatureC: Double
    let apparentTemperatureC: Double
    let humidityPercent: Int
    let windSpeedKmh: Double
    let uvIndex: Int
    let conditionTitle: String
    let symbolName: String
    let isDay: Bool
}

struct TripDailyWeather: Identifiable, Codable, Sendable {
    let id: String
    let date: Date
    let lowTempC: Double
    let highTempC: Double
    let precipitationProbability: Int
    let windSpeedMaxKmh: Double
    let uvIndexMax: Int
    let conditionTitle: String
    let symbolName: String
    let outfitTag: String
}

struct TripOutfitAdvice: Codable, Sendable {
    let headline: String
    let compactSummary: String
    let baseLayer: String
    let midLayer: String
    let outerLayer: String
    let bottomAndShoes: String
    let gearTags: [String]
}

struct TripWeatherReport: Codable, Sendable {
    let stop: TripWeatherStop
    let source: TripWeatherSource
    let current: TripCurrentWeather
    let daily: [TripDailyWeather]
    let todayOutfit: TripOutfitAdvice
    let tripWindowSummary: String?
    let attributionLegalURL: URL?
    let fetchedAt: Date
    let isFromOfflineCache: Bool

    init(
        stop: TripWeatherStop,
        source: TripWeatherSource,
        current: TripCurrentWeather,
        daily: [TripDailyWeather],
        todayOutfit: TripOutfitAdvice,
        tripWindowSummary: String?,
        attributionLegalURL: URL?,
        fetchedAt: Date,
        isFromOfflineCache: Bool = false
    ) {
        self.stop = stop
        self.source = source
        self.current = current
        self.daily = daily
        self.todayOutfit = todayOutfit
        self.tripWindowSummary = tripWindowSummary
        self.attributionLegalURL = attributionLegalURL
        self.fetchedAt = fetchedAt
        self.isFromOfflineCache = isFromOfflineCache
    }

    func markedAsOfflineCache() -> TripWeatherReport {
        TripWeatherReport(
            stop: stop,
            source: source,
            current: current,
            daily: daily,
            todayOutfit: todayOutfit,
            tripWindowSummary: tripWindowSummary,
            attributionLegalURL: attributionLegalURL,
            fetchedAt: fetchedAt,
            isFromOfflineCache: true
        )
    }
}

// MARK: - 行程天气服务（Apple WeatherKit 优先 + 零配置 Open-Meteo 无缝降级）

actor TripWeatherService {
    static let shared = TripWeatherService()

    private struct CacheEntry {
        let report: TripWeatherReport
        let expiresAt: Date
    }

    private var cache: [String: CacheEntry] = [:]
    private let cacheTTL: TimeInterval = 20 * 60

    // MARK: - 提取行程可查天气的代表站点

    nonisolated static func weatherStops(for trip: Trip) -> [TripWeatherStop] {
        let sortedPlaces = trip.places
            .filter { $0.validCoordinate != nil }
            .sorted { lhs, rhs in
                switch (lhs.visitDate, rhs.visitDate) {
                case let (l?, r?):
                    if l != r { return l < r }
                    return lhs.createdAt < rhs.createdAt
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    return lhs.createdAt < rhs.createdAt
                }
            }

        let corePlaces = sortedPlaces.filter {
            $0.category == .hotel || $0.category == .attraction || $0.category == .transport
        }
        let candidates = corePlaces.isEmpty ? sortedPlaces : corePlaces

        // 合并距离 < 15km 的同城站点，避免列表出现 5 个霍巴特点
        var stops: [TripWeatherStop] = []
        for place in candidates {
            guard let coord = place.validCoordinate else { continue }
            let loc = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
            let isTooClose = stops.contains { existing in
                let existingLoc = CLLocation(latitude: existing.latitude, longitude: existing.longitude)
                return loc.distance(from: existingLoc) < 15_000
            }
            if isTooClose { continue }

            let shortName = Self.cleanStopDisplayName(place.name)
            let subtitle = place.address.isEmpty ? place.category.displayName : place.address
            stops.append(
                TripWeatherStop(
                    id: "\(String(format: "%.3f", coord.latitude)),\(String(format: "%.3f", coord.longitude))",
                    name: shortName,
                    subtitle: subtitle,
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    visitDate: place.visitDate
                )
            )
        }
        return stops
    }

    nonisolated static func resolveFallbackStop(for destination: String) async -> TripWeatherStop? {
        let trimmed = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let geocoder = CLGeocoder()
        guard let placemark = try? await geocoder.geocodeAddressString(trimmed).first,
              let loc = placemark.location else {
            return nil
        }
        return TripWeatherStop(
            id: "\(String(format: "%.3f", loc.coordinate.latitude)),\(String(format: "%.3f", loc.coordinate.longitude))",
            name: placemark.locality ?? trimmed,
            subtitle: trimmed,
            latitude: loc.coordinate.latitude,
            longitude: loc.coordinate.longitude,
            visitDate: nil
        )
    }

    private nonisolated static func cleanStopDisplayName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: "（") {
            let prefix = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if !prefix.isEmpty { return prefix }
        }
        if let range = trimmed.range(of: "(") {
            let prefix = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if !prefix.isEmpty { return prefix }
        }
        return trimmed.isEmpty ? "目的地" : trimmed
    }

    // MARK: - 拉取天气（优先 Apple WeatherKit，未开启 Capability 时无缝切换 Open-Meteo）

    func clearMemoryCache() {
        cache.removeAll()
    }

    func fetchReport(
        for stop: TripWeatherStop,
        tripStartDate: Date,
        tripEndDate: Date,
        forceRefresh: Bool = false
    ) async throws -> TripWeatherReport {
        if !forceRefresh, let entry = cache[stop.id], entry.expiresAt > .now {
            return entry.report
        }

        // 1) 优先尝试 Apple 原生 WeatherKit（与 iOS 自带天气 App 同源）
        #if canImport(WeatherKit)
        if let appleReport = await tryFetchAppleWeatherKit(
            stop: stop,
            tripStartDate: tripStartDate,
            tripEndDate: tripEndDate
        ) {
            cache[stop.id] = CacheEntry(report: appleReport, expiresAt: Date().addingTimeInterval(cacheTTL))
            OfflineCacheManager.shared.saveWeatherReport(appleReport)
            return appleReport
        }
        #endif

        // 2) 自动无缝降级到 Open-Meteo 实时预报（免 Key，确保首次运行零报错）
        do {
            let fallbackReport = try await fetchOpenMeteo(
                stop: stop,
                tripStartDate: tripStartDate,
                tripEndDate: tripEndDate
            )
            cache[stop.id] = CacheEntry(report: fallbackReport, expiresAt: Date().addingTimeInterval(cacheTTL))
            OfflineCacheManager.shared.saveWeatherReport(fallbackReport)
            return fallbackReport
        } catch {
            // 3) 离线或网络异常时自动读取磁盘缓存，确保无网也可正常查看天气与穿衣建议
            if let offlineReport = OfflineCacheManager.shared.loadWeatherReport(for: stop.id) {
                return offlineReport
            }
            throw error
        }
    }

    #if canImport(WeatherKit)
    private func tryFetchAppleWeatherKit(
        stop: TripWeatherStop,
        tripStartDate: Date,
        tripEndDate: Date
    ) async -> TripWeatherReport? {
        let location = CLLocation(latitude: stop.latitude, longitude: stop.longitude)
        do {
            let (current, dailyForecast) = try await WeatherKit.WeatherService.shared.weather(
                for: location,
                including: .current, .daily
            )
            let attribution = try? await WeatherKit.WeatherService.shared.attribution

            let currentModel = TripCurrentWeather(
                temperatureC: current.temperature.converted(to: .celsius).value,
                apparentTemperatureC: current.apparentTemperature.converted(to: .celsius).value,
                humidityPercent: Int((current.humidity * 100).rounded()),
                windSpeedKmh: current.wind.speed.converted(to: .kilometersPerHour).value,
                uvIndex: current.uvIndex.value,
                conditionTitle: Self.localizedConditionName(from: current.condition.description),
                symbolName: current.symbolName,
                isDay: current.isDaylight
            )

            let dailyModels: [TripDailyWeather] = dailyForecast.forecast.prefix(10).map { day in
                let low = day.lowTemperature.converted(to: .celsius).value
                let high = day.highTemperature.converted(to: .celsius).value
                let rainProb = Int((day.precipitationChance * 100).rounded())
                let windMax = day.wind.speed.converted(to: .kilometersPerHour).value
                let uvMax = day.uvIndex.value
                let tag = TripOutfitAdvisor.dailyTag(
                    lowC: low,
                    highC: high,
                    rainProb: rainProb,
                    windKmh: windMax,
                    uvIndex: uvMax
                )
                return TripDailyWeather(
                    id: Self.dayID(day.date),
                    date: day.date,
                    lowTempC: low,
                    highTempC: high,
                    precipitationProbability: rainProb,
                    windSpeedMaxKmh: windMax,
                    uvIndexMax: uvMax,
                    conditionTitle: Self.localizedConditionName(from: day.condition.description),
                    symbolName: day.symbolName,
                    outfitTag: tag
                )
            }

            let today = dailyModels.first
            let outfit = TripOutfitAdvisor.recommend(
                current: currentModel,
                todayLowC: today?.lowTempC ?? (currentModel.temperatureC - 4),
                todayHighC: today?.highTempC ?? (currentModel.temperatureC + 4),
                rainProb: today?.precipitationProbability ?? 0,
                windMaxKmh: max(currentModel.windSpeedKmh, today?.windSpeedMaxKmh ?? 0),
                uvMax: max(currentModel.uvIndex, today?.uvIndexMax ?? 0)
            )

            let tripSummary = TripOutfitAdvisor.tripWindowSummary(
                daily: dailyModels,
                tripStartDate: tripStartDate,
                tripEndDate: tripEndDate
            )

            return TripWeatherReport(
                stop: stop,
                source: .appleWeather,
                current: currentModel,
                daily: dailyModels,
                todayOutfit: outfit,
                tripWindowSummary: tripSummary,
                attributionLegalURL: attribution?.legalPageURL,
                fetchedAt: .now
            )
        } catch {
            // 未开启 WeatherKit Capability 或签名未授权时静默回退到 Open-Meteo
            return nil
        }
    }
    #endif

    private func fetchOpenMeteo(
        stop: TripWeatherStop,
        tripStartDate: Date,
        tripEndDate: Date
    ) async throws -> TripWeatherReport {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", stop.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", stop.longitude)),
            URLQueryItem(
                name: "current",
                value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
            ),
            URLQueryItem(
                name: "daily",
                value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max,uv_index_max"
            ),
            URLQueryItem(name: "forecast_days", value: "10"),
            URLQueryItem(name: "timezone", value: "auto")
        ]

        guard let url = components.url else { throw URLError(.badURL) }

        var request = URLRequest(url: url)
        request.timeoutInterval = 14
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let decoded = try JSONDecoder().decode(OpenMeteoTripResponse.self, from: data)
        let isDay = decoded.current.isDay == 1
        let todayUV = Int((decoded.daily.uvIndexMax.first ?? 4).rounded())

        let currentModel = TripCurrentWeather(
            temperatureC: decoded.current.temperature2m,
            apparentTemperatureC: decoded.current.apparentTemperature,
            humidityPercent: decoded.current.relativeHumidity2m,
            windSpeedKmh: decoded.current.windSpeed10m,
            uvIndex: todayUV,
            conditionTitle: Self.wmoConditionTitle(decoded.current.weatherCode),
            symbolName: Self.wmoSymbol(decoded.current.weatherCode, isDay: isDay),
            isDay: isDay
        )

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let count = min(
            decoded.daily.time.count,
            decoded.daily.temperature2mMin.count,
            decoded.daily.temperature2mMax.count,
            decoded.daily.weatherCode.count
        )

        var dailyModels: [TripDailyWeather] = []
        for idx in 0..<count {
            let dateStr = decoded.daily.time[idx]
            let date = dateFormatter.date(from: dateStr) ?? Date().addingTimeInterval(Double(idx) * 86400)
            let low = decoded.daily.temperature2mMin[idx]
            let high = decoded.daily.temperature2mMax[idx]
            let rainProb = idx < decoded.daily.precipitationProbabilityMax.count ? decoded.daily.precipitationProbabilityMax[idx] : 0
            let windMax = idx < decoded.daily.windSpeed10mMax.count ? decoded.daily.windSpeed10mMax[idx] : 15
            let uvMax = idx < decoded.daily.uvIndexMax.count ? Int(decoded.daily.uvIndexMax[idx].rounded()) : 4
            let code = decoded.daily.weatherCode[idx]

            let tag = TripOutfitAdvisor.dailyTag(
                lowC: low,
                highC: high,
                rainProb: rainProb,
                windKmh: windMax,
                uvIndex: uvMax
            )

            dailyModels.append(
                TripDailyWeather(
                    id: dateStr,
                    date: date,
                    lowTempC: low,
                    highTempC: high,
                    precipitationProbability: rainProb,
                    windSpeedMaxKmh: windMax,
                    uvIndexMax: uvMax,
                    conditionTitle: Self.wmoConditionTitle(code),
                    symbolName: Self.wmoSymbol(code, isDay: true),
                    outfitTag: tag
                )
            )
        }

        let today = dailyModels.first
        let outfit = TripOutfitAdvisor.recommend(
            current: currentModel,
            todayLowC: today?.lowTempC ?? (currentModel.temperatureC - 4),
            todayHighC: today?.highTempC ?? (currentModel.temperatureC + 4),
            rainProb: today?.precipitationProbability ?? 0,
            windMaxKmh: max(currentModel.windSpeedKmh, today?.windSpeedMaxKmh ?? 0),
            uvMax: max(currentModel.uvIndex, today?.uvIndexMax ?? 0)
        )

        let tripSummary = TripOutfitAdvisor.tripWindowSummary(
            daily: dailyModels,
            tripStartDate: tripStartDate,
            tripEndDate: tripEndDate
        )

        return TripWeatherReport(
            stop: stop,
            source: .openMeteoFallback,
            current: currentModel,
            daily: dailyModels,
            todayOutfit: outfit,
            tripWindowSummary: tripSummary,
            attributionLegalURL: nil,
            fetchedAt: .now
        )
    }

    // MARK: - 天气文案与图标映射

    private static func dayID(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private static func localizedConditionName(from raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("thunder") { return "雷阵雨" }
        if lower.contains("heavy rain") { return "大雨" }
        if lower.contains("rain") || lower.contains("shower") || lower.contains("drizzle") { return "降雨" }
        if lower.contains("snow") || lower.contains("sleet") || lower.contains("blizzard") { return "降雪" }
        if lower.contains("fog") || lower.contains("haze") { return "有雾" }
        if lower.contains("wind") || lower.contains("breez") { return "大风" }
        if lower.contains("mostly clear") || lower.contains("clear") || lower.contains("sun") { return "晴朗" }
        if lower.contains("partly") { return "多云" }
        if lower.contains("mostly cloudy") || lower.contains("cloudy") || lower.contains("overcast") { return "阴天" }
        return raw
    }

    private static func wmoConditionTitle(_ code: Int) -> String {
        switch code {
        case 0: "晴朗"
        case 1, 2: "多云"
        case 3: "阴天"
        case 45, 48: "有雾"
        case 51, 53, 55, 56, 57: "毛毛雨"
        case 61, 63, 80, 81: "阵雨"
        case 65, 66, 67, 82: "大雨"
        case 71, 73, 75, 77, 85, 86: "降雪"
        case 95, 96, 99: "雷阵雨"
        default: "多云"
        }
    }

    private static func wmoSymbol(_ code: Int, isDay: Bool) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.sun.fill"
        }
    }
}

// MARK: - 穿衣与装备智能推荐引擎

enum TripOutfitAdvisor {
    static func recommend(
        current: TripCurrentWeather,
        todayLowC: Double,
        todayHighC: Double,
        rainProb: Int,
        windMaxKmh: Double,
        uvMax: Int
    ) -> TripOutfitAdvice {
        let swing = todayHighC - todayLowC
        let isRainy = rainProb >= 40
        let isWindy = windMaxKmh >= 26
        let isHighUV = uvMax >= 6

        let baseLayer: String
        let midLayer: String
        let outerLayer: String
        let bottomAndShoes: String
        let headline: String
        let compactSummary: String

        if todayHighC >= 27 {
            baseLayer = "透气速干短袖 / 轻薄棉麻上衣"
            midLayer = swing >= 10 ? "车上备一件薄针织或防晒开衫（早晚微凉）" : "无需中层，保持透气散热"
            outerLayer = isRainy ? "超轻折叠防水雨衣或便携伞" : "轻薄防晒衣（室内空调/防晒用）"
            bottomAndShoes = "短裤或轻薄速干长裤 + 透气运动鞋"
            headline = isRainy ? "清凉透气穿搭 + 随身防雨" : "夏季清凉穿搭 · 重点防晒补水"
            compactSummary = isRainy ? "速干短袖 + 折叠伞/薄防水壳" : "透气短袖 + 防晒衣 · 注意补水"
        } else if todayHighC >= 19 {
            baseLayer = "速干短袖或轻薄长袖打底"
            midLayer = todayLowC <= 12 ? "薄卫衣 / 抓绒开衫（早晚温差明显）" : "薄衬衫或轻针织"
            outerLayer = (isRainy || isWindy)
                ? "防风防水冲锋衣 / 硬壳外套（海边与山口风大）"
                : "轻薄防风夹克或皮肤风衣"
            bottomAndShoes = isRainy ? "防泼水速干长裤 + 防水徒步鞋" : "舒适长裤 + 运动鞋/轻徒步鞋"
            headline = (todayLowC <= 12 || swing >= 9)
                ? "洋葱式叠穿：短袖 + 薄卫衣 + 防风外套"
                : "舒适春秋穿搭：轻薄长袖 + 外套备用"
            compactSummary = (isRainy || isWindy)
                ? "短袖/薄长袖 + 防风防水冲锋衣"
                : (todayLowC <= 12 ? "短袖 + 抓绒/卫衣（早晚较凉）" : "轻薄长袖 + 薄外套")
        } else if todayHighC >= 12 {
            baseLayer = "透气长袖打底或美利奴羊毛内衣"
            midLayer = "保暖抓绒衣 / 轻薄羽绒内胆"
            outerLayer = (isRainy || isWindy)
                ? "防风防水冲锋衣（强烈推荐硬壳防雨防风）"
                : "防风夹克或轻羽绒外套"
            bottomAndShoes = "防风长裤 + 防水防滑徒步鞋（搭配中筒袜）"
            headline = "标准三层洋葱法：长袖打底 + 抓绒 + 防风冲锋衣"
            compactSummary = isRainy ? "长袖 + 抓绒 + 防水冲锋衣" : "长袖打底 + 抓绒 + 防风外套"
        } else {
            baseLayer = "保暖内衣 / 美利奴羊毛打底衫"
            midLayer = "厚抓绒或高蓬松羽绒内胆"
            outerLayer = "防风防水硬壳冲锋衣或厚羽绒服"
            bottomAndShoes = "加绒防风长裤 + 防水高帮徒步鞋 + 保暖帽/手套"
            headline = "低温保暖防风：羊毛打底 + 厚抓绒/羽绒 + 硬壳防风"
            compactSummary = "保暖打底 + 羽绒/厚抓绒 + 防风硬壳"
        }

        var gear: [String] = []
        if isRainy {
            gear.append("降雨 \(rainProb)% · 带防水壳/伞")
        }
        if isWindy {
            gear.append("阵风 \(Int(windMaxKmh.rounded())) km/h · 备防风帽")
        }
        if isHighUV {
            gear.append("UV \(uvMax) 强紫外线 · SPF50+ 与墨镜")
        }
        if swing >= 10 {
            gear.append("昼夜温差 \(Int(swing.rounded()))° · 车内备外套")
        }
        if todayLowC <= 9 {
            gear.append("夜间最低 \(Int(todayLowC.rounded()))° · 注意防寒")
        }
        if gear.isEmpty {
            gear.append("体感舒适 · 轻装出行即可")
        }

        return TripOutfitAdvice(
            headline: headline,
            compactSummary: compactSummary,
            baseLayer: baseLayer,
            midLayer: midLayer,
            outerLayer: outerLayer,
            bottomAndShoes: bottomAndShoes,
            gearTags: gear
        )
    }

    static func dailyTag(
        lowC: Double,
        highC: Double,
        rainProb: Int,
        windKmh: Double,
        uvIndex: Int
    ) -> String {
        let base: String
        if highC >= 26 {
            base = "短袖清凉"
        } else if highC >= 19 {
            base = lowC <= 12 ? "短袖+薄外套" : "轻薄长袖"
        } else if highC >= 12 {
            base = "抓绒+防风外套"
        } else {
            base = "羽绒/厚抓绒"
        }

        if rainProb >= 45 {
            return "\(base) · 带冲锋衣/伞"
        }
        if windKmh >= 30 {
            return "\(base) · 注意防风"
        }
        if uvIndex >= 7 {
            return "\(base) · 强防晒"
        }
        return base
    }

    static func tripWindowSummary(
        daily: [TripDailyWeather],
        tripStartDate: Date,
        tripEndDate: Date
    ) -> String? {
        guard !daily.isEmpty else { return nil }
        let cal = Calendar.current
        let startDay = cal.startOfDay(for: tripStartDate)
        let endDay = cal.startOfDay(for: tripEndDate)
        let inWindow = daily.filter { day in
            let d = cal.startOfDay(for: day.date)
            return d >= startDay && d <= endDay
        }
        let targetDays = inWindow.isEmpty ? Array(daily.prefix(7)) : inWindow
        guard let minLow = targetDays.map(\.lowTempC).min(),
              let maxHigh = targetDays.map(\.highTempC).max() else {
            return nil
        }
        let rainyDays = targetDays.filter { $0.precipitationProbability >= 40 }.count
        let scopeLabel = inWindow.isEmpty ? "未来 \(targetDays.count) 天" : "行程窗口内 \(targetDays.count) 天"
        var parts = ["\(scopeLabel)气温跨度 \(Int(minLow.rounded()))°–\(Int(maxHigh.rounded()))°"]
        if rainyDays > 0 {
            parts.append("含 \(rainyDays) 天降雨可能，建议常备防水冲锋衣")
        } else {
            parts.append("整体降水偏少，按温差做好洋葱式叠穿即可")
        }
        return parts.joined(separator: "，")
    }
}

// MARK: - Open-Meteo 解码模型

private struct OpenMeteoTripResponse: Decodable {
    let current: OpenMeteoTripCurrent
    let daily: OpenMeteoTripDaily
}

private struct OpenMeteoTripCurrent: Decodable {
    let temperature2m: Double
    let apparentTemperature: Double
    let relativeHumidity2m: Int
    let weatherCode: Int
    let windSpeed10m: Double
    let isDay: Int

    enum CodingKeys: String, CodingKey {
        case temperature2m = "temperature_2m"
        case apparentTemperature = "apparent_temperature"
        case relativeHumidity2m = "relative_humidity_2m"
        case weatherCode = "weather_code"
        case windSpeed10m = "wind_speed_10m"
        case isDay = "is_day"
    }
}

private struct OpenMeteoTripDaily: Decodable {
    let time: [String]
    let weatherCode: [Int]
    let temperature2mMax: [Double]
    let temperature2mMin: [Double]
    let precipitationProbabilityMax: [Int]
    let windSpeed10mMax: [Double]
    let uvIndexMax: [Double]

    enum CodingKeys: String, CodingKey {
        case time
        case weatherCode = "weather_code"
        case temperature2mMax = "temperature_2m_max"
        case temperature2mMin = "temperature_2m_min"
        case precipitationProbabilityMax = "precipitation_probability_max"
        case windSpeed10mMax = "wind_speed_10m_max"
        case uvIndexMax = "uv_index_max"
    }
}
