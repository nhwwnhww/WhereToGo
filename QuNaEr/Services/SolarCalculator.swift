import CoreLocation
import Foundation

enum LightPhase: String {
    case night = "夜间"
    case morningBlueHour = "清晨蓝调"
    case morningGoldenHour = "清晨黄金时刻"
    case daylight = "日间光线"
    case eveningGoldenHour = "傍晚黄金时刻"
    case eveningBlueHour = "傍晚蓝调"

    var systemImage: String {
        switch self {
        case .night:
            "moon.stars.fill"
        case .morningBlueHour, .eveningBlueHour:
            "twilight"
        case .morningGoldenHour, .eveningGoldenHour:
            "sun.horizon.fill"
        case .daylight:
            "sun.max.fill"
        }
    }

    var shootingTip: String {
        switch self {
        case .night:
            "适合星空、车轨与城市夜景长曝光，建议三脚架。"
        case .morningBlueHour, .eveningBlueHour:
            "天空呈现深邃冷蓝色，建筑灯光与自然光最平衡。"
        case .morningGoldenHour, .eveningGoldenHour:
            "柔和暖光，风光出片率最高，人像侧逆光发丝发光。"
        case .daylight:
            "光线较硬，人像建议找建筑阴影或树荫，风光注意反差。"
        }
    }
}

struct SolarSnapshot {
    let date: Date
    let coordinate: CLLocationCoordinate2D
    let azimuthDegrees: Double
    let elevationDegrees: Double
    let sunrise: Date?
    let sunset: Date?
    let morningGoldenEnd: Date?
    let eveningGoldenStart: Date?
    let morningBlueStart: Date?
    let eveningBlueEnd: Date?

    var phase: LightPhase {
        if elevationDegrees < -6 {
            return .night
        }
        if elevationDegrees < 0 {
            return isMorning ? .morningBlueHour : .eveningBlueHour
        }
        if elevationDegrees <= 6 {
            return isMorning ? .morningGoldenHour : .eveningGoldenHour
        }
        return .daylight
    }

    var isMorning: Bool {
        let hour = Calendar.current.component(.hour, from: date)
        return hour < 12
    }

    var compassDirection: String {
        let directions = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let normalized = (azimuthDegrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let index = Int((normalized + 22.5) / 45.0) % 8
        return directions[index]
    }

    var nextHighlightLabel: String? {
        let candidates: [(String, Date?)] = [
            ("清晨蓝调", morningBlueStart),
            ("日出", sunrise),
            ("傍晚黄金", eveningGoldenStart),
            ("日落", sunset),
            ("蓝调结束", eveningBlueEnd)
        ]

        let future = candidates.compactMap { label, time -> (String, Date)? in
            guard let time, time > date else { return nil }
            return (label, time)
        }
        .sorted { $0.1 < $1.1 }

        guard let next = future.first else { return nil }
        let minutes = Int(next.1.timeIntervalSince(date) / 60)
        if minutes < 60 {
            return "\(next.0) · \(max(minutes, 1)) 分钟后"
        }
        let hours = minutes / 60
        let rem = minutes % 60
        return "\(next.0) · \(hours)小时\(rem)分后"
    }
}

/// 纯 Swift 离线太阳轨迹计算器（PhotoPills 轻量版），内置坐标与时间桶缓存以避免主线程重复运算。
enum SolarCalculator {
    private struct CacheKey: Hashable {
        let latBucket: Int
        let lonBucket: Int
        let fiveMinBucket: Int
    }

    private static let cacheLock = NSLock()
    private static var snapshotCache: [CacheKey: SolarSnapshot] = [:]

    private static let utcCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    static func snapshot(for coordinate: CLLocationCoordinate2D, date: Date = .now) -> SolarSnapshot {
        let key = CacheKey(
            latBucket: Int((coordinate.latitude * 20).rounded()),
            lonBucket: Int((coordinate.longitude * 20).rounded()),
            fiveMinBucket: Int(date.timeIntervalSince1970 / 300)
        )

        cacheLock.lock()
        if let cached = snapshotCache[key] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let (azimuth, elevation) = solarPosition(for: coordinate, date: date)

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)

        let morningBlueStart = findCrossing(from: startOfDay, hours: 0..<12, targetElevation: -6, rising: true, coordinate: coordinate)
        let sunrise = findCrossing(from: startOfDay, hours: 0..<12, targetElevation: -0.833, rising: true, coordinate: coordinate)
        let morningGoldenEnd = findCrossing(from: startOfDay, hours: 0..<13, targetElevation: 6, rising: true, coordinate: coordinate)
        let eveningGoldenStart = findCrossing(from: startOfDay, hours: 11..<24, targetElevation: 6, rising: false, coordinate: coordinate)
        let sunset = findCrossing(from: startOfDay, hours: 12..<24, targetElevation: -0.833, rising: false, coordinate: coordinate)
        let eveningBlueEnd = findCrossing(from: startOfDay, hours: 12..<24, targetElevation: -6, rising: false, coordinate: coordinate)

        let result = SolarSnapshot(
            date: date,
            coordinate: coordinate,
            azimuthDegrees: azimuth,
            elevationDegrees: elevation,
            sunrise: sunrise,
            sunset: sunset,
            morningGoldenEnd: morningGoldenEnd,
            eveningGoldenStart: eveningGoldenStart,
            morningBlueStart: morningBlueStart,
            eveningBlueEnd: eveningBlueEnd
        )

        cacheLock.lock()
        if snapshotCache.count > 24 {
            snapshotCache.removeAll(keepingCapacity: true)
        }
        snapshotCache[key] = result
        cacheLock.unlock()

        return result
    }

    /// NOAA 简化太阳位置算法，误差约 0.1–0.5°，足够用于旅行摄影方位与黄金时刻判断。
    static func solarPosition(for coordinate: CLLocationCoordinate2D, date: Date) -> (azimuth: Double, elevation: Double) {
        let jd = julianDay(for: date)
        let jc = (jd - 2451545.0) / 36525.0

        let geomMeanLongSun = (280.46646 + jc * (36000.76983 + jc * 0.0003032)).truncatingRemainder(dividingBy: 360.0)
        let geomMeanAnomSun = 357.52911 + jc * (35999.05029 - 0.0001537 * jc)
        let eccentEarthOrbit = 0.016708634 - jc * (0.000042037 + 0.0000001267 * jc)

        let anomRad = geomMeanAnomSun.degreesToRadians
        let sunEqOfCtr = sin(anomRad) * (1.914602 - jc * (0.004817 + 0.000014 * jc))
            + sin(2 * anomRad) * (0.019993 - 0.000101 * jc)
            + sin(3 * anomRad) * 0.000289

        let sunTrueLong = geomMeanLongSun + sunEqOfCtr
        let sunAppLong = sunTrueLong - 0.00569 - 0.00478 * sin((125.04 - 1934.136 * jc).degreesToRadians)

        let meanObliqEcliptic = 23.0 + (26.0 + (21.448 - jc * (46.815 + jc * (0.00059 - jc * 0.001813))) / 60.0) / 60.0
        let obliqCorr = meanObliqEcliptic + 0.00256 * cos((125.04 - 1934.136 * jc).degreesToRadians)

        let sunDeclin = asin(sin(obliqCorr.degreesToRadians) * sin(sunAppLong.degreesToRadians)).radiansToDegrees

        let varY = pow(tan((obliqCorr / 2.0).degreesToRadians), 2)
        let eqOfTime = 4.0 * (
            varY * sin(2 * geomMeanLongSun.degreesToRadians)
            - 2.0 * eccentEarthOrbit * sin(anomRad)
            + 4.0 * eccentEarthOrbit * varY * sin(anomRad) * cos(2 * geomMeanLongSun.degreesToRadians)
            - 0.5 * varY * varY * sin(4 * geomMeanLongSun.degreesToRadians)
            - 1.25 * eccentEarthOrbit * eccentEarthOrbit * sin(2 * anomRad)
        ).radiansToDegrees

        let comps = utcCalendar.dateComponents([.hour, .minute, .second], from: date)
        let utcMinutes = Double(comps.hour ?? 0) * 60.0 + Double(comps.minute ?? 0) + Double(comps.second ?? 0) / 60.0

        let trueSolarTime = (utcMinutes + eqOfTime + 4.0 * coordinate.longitude + 1440.0).truncatingRemainder(dividingBy: 1440.0)
        let hourAngle = trueSolarTime / 4.0 < 0 ? trueSolarTime / 4.0 + 180.0 : trueSolarTime / 4.0 - 180.0

        let latRad = coordinate.latitude.degreesToRadians
        let decRad = sunDeclin.degreesToRadians
        let haRad = hourAngle.degreesToRadians

        let cosZenith = max(-1.0, min(1.0, sin(latRad) * sin(decRad) + cos(latRad) * cos(decRad) * cos(haRad)))
        let zenith = acos(cosZenith).radiansToDegrees
        let elevation = 90.0 - zenith

        let azimuth: Double
        if sin(latRad) == 0 && cos(latRad) == 0 {
            azimuth = 0
        } else {
            let denom = cos(latRad) * sin(zenith.degreesToRadians)
            let cosAz = abs(denom) > 1e-6 ? max(-1.0, min(1.0, (sin(latRad) * cosZenith - sin(decRad)) / denom)) : 0
            let rawAz = acos(cosAz).radiansToDegrees
            azimuth = hourAngle > 0 ? (rawAz + 180.0).truncatingRemainder(dividingBy: 360.0) : (540.0 - rawAz).truncatingRemainder(dividingBy: 360.0)
        }

        return (azimuth, elevation)
    }

    private static func findCrossing(
        from startOfDay: Date,
        hours: Range<Int>,
        targetElevation: Double,
        rising: Bool,
        coordinate: CLLocationCoordinate2D
    ) -> Date? {
        let step: TimeInterval = 600 // 10 min steps
        var prevDate = startOfDay.addingTimeInterval(TimeInterval(hours.lowerBound * 3600))
        var prevElev = solarPosition(for: coordinate, date: prevDate).elevation
        let endDate = startOfDay.addingTimeInterval(TimeInterval(hours.upperBound * 3600))

        var current = prevDate.addingTimeInterval(step)
        while current <= endDate {
            let elev = solarPosition(for: coordinate, date: current).elevation
            let crossed = rising ? (prevElev < targetElevation && elev >= targetElevation)
                : (prevElev > targetElevation && elev <= targetElevation)
            if crossed {
                let fraction = (targetElevation - prevElev) / (elev - prevElev)
                return prevDate.addingTimeInterval(step * max(0, min(1, fraction)))
            }
            prevDate = current
            prevElev = elev
            current = current.addingTimeInterval(step)
        }
        return nil
    }

    private static func julianDay(for date: Date) -> Double {
        date.timeIntervalSince1970 / 86400.0 + 2440587.5
    }
}

private extension Double {
    var degreesToRadians: Double { self * .pi / 180.0 }
    var radiansToDegrees: Double { self * 180.0 / .pi }
}
