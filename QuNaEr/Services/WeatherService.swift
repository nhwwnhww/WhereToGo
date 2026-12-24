import CoreLocation
import Foundation

struct LiveWeatherSnapshot: Equatable {
    let temperatureC: Double
    let cloudCoverPercent: Int
    let precipitationProbability: Int
    let weatherCode: Int
    let isDay: Bool
    let fetchedAt: Date

    var conditionTitle: String {
        switch weatherCode {
        case 0:
            "晴朗"
        case 1, 2:
            "少云"
        case 3:
            "阴天"
        case 45, 48:
            "有雾"
        case 51, 53, 55, 56, 57:
            "毛毛雨"
        case 61, 63, 65, 66, 67, 80, 81, 82:
            "降雨"
        case 71, 73, 75, 77, 85, 86:
            "降雪"
        case 95, 96, 99:
            "雷雨"
        default:
            "多云"
        }
    }

    var systemImage: String {
        switch weatherCode {
        case 0:
            isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2:
            isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3:
            "cloud.fill"
        case 45, 48:
            "cloud.fog.fill"
        case 51...67, 80...82:
            "cloud.rain.fill"
        case 71...77, 85, 86:
            "cloud.snow.fill"
        case 95...99:
            "cloud.bolt.rain.fill"
        default:
            "cloud.fill"
        }
    }

    var isRainy: Bool {
        (51...67).contains(weatherCode) || (80...82).contains(weatherCode) || (95...99).contains(weatherCode) || precipitationProbability >= 60
    }

    var photographyWeatherHint: String {
        if isRainy {
            return "有降雨概率（\(precipitationProbability)%），建议优先室内美术馆/咖啡馆人像或雨景倒影。"
        }
        if cloudCoverPercent >= 25 && cloudCoverPercent <= 65 {
            return "云量 \(cloudCoverPercent)% 恰到好处，日出/日落出火烧云概率高，光线层次丰富。"
        }
        if cloudCoverPercent < 25 {
            return "天空通透（云量 \(cloudCoverPercent)%），适合蓝调建筑、星空长曝与清晰远景。"
        }
        return "云层较厚（\(cloudCoverPercent)%），天然柔光箱效果，拍人像肤色很舒服。"
    }
}

/// 基于 Open-Meteo 的免费免 Key 实时天气服务。
enum WeatherService {
    static func fetchCurrentWeather(for coordinate: CLLocationCoordinate2D) async throws -> LiveWeatherSnapshot {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,cloud_cover,weather_code,is_day"),
            URLQueryItem(name: "hourly", value: "precipitation_probability"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "auto")
        ]

        guard let url = components.url else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
        let currentHour = Calendar.current.component(.hour, from: .now)
        let rainProb: Int
        if let probs = decoded.hourly?.precipitationProbability, currentHour < probs.count {
            rainProb = probs[currentHour]
        } else {
            rainProb = 0
        }

        return LiveWeatherSnapshot(
            temperatureC: decoded.current.temperature2m,
            cloudCoverPercent: decoded.current.cloudCover,
            precipitationProbability: rainProb,
            weatherCode: decoded.current.weatherCode,
            isDay: decoded.current.isDay == 1,
            fetchedAt: .now
        )
    }
}

private struct OpenMeteoResponse: Decodable {
    let current: OpenMeteoCurrent
    let hourly: OpenMeteoHourly?
}

private struct OpenMeteoCurrent: Decodable {
    let temperature2m: Double
    let cloudCover: Int
    let weatherCode: Int
    let isDay: Int

    enum CodingKeys: String, CodingKey {
        case temperature2m = "temperature_2m"
        case cloudCover = "cloud_cover"
        case weatherCode = "weather_code"
        case isDay = "is_day"
    }
}

private struct OpenMeteoHourly: Decodable {
    let precipitationProbability: [Int]?

    enum CodingKeys: String, CodingKey {
        case precipitationProbability = "precipitation_probability"
    }
}
