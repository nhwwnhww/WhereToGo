import CoreLocation
import Foundation

struct WikimediaPhotoSpot: Identifiable, Equatable {
    let id: String
    let title: String
    let latitude: Double
    let longitude: Double
    let thumbnailURL: String?
    let pageURL: String?
    let artist: String?
    let license: String?
    let description: String?
    let suggestedMode: PhotoSpotMode

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var displayTitle: String {
        title
            .replacingOccurrences(of: "File:", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: ".jpg", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ".jpeg", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ".png", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 基于 Wikimedia Commons GeoSearch API 的开源摄影机位数据源（免 API Key、免冷启动）。
enum WikimediaSpotService {
    static func fetchNearbySpots(
        around coordinate: CLLocationCoordinate2D,
        radiusMeters: Int = 3000,
        limit: Int = 20
    ) async throws -> [WikimediaPhotoSpot] {
        let clampedRadius = min(max(radiusMeters, 100), 10000)
        var components = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        components.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "generator", value: "geosearch"),
            URLQueryItem(name: "ggsnamespace", value: "6"), // File namespace
            URLQueryItem(name: "ggscoord", value: "\(coordinate.latitude)|\(coordinate.longitude)"),
            URLQueryItem(name: "ggsradius", value: "\(clampedRadius)"),
            URLQueryItem(name: "ggslimit", value: "\(limit)"),
            URLQueryItem(name: "prop", value: "coordinates|imageinfo"),
            URLQueryItem(name: "iiprop", value: "url|extmetadata|mime"),
            URLQueryItem(name: "iiurlwidth", value: "640"),
            URLQueryItem(name: "iiextmetadatafilter", value: "Artist|LicenseShortName|ImageDescription")
        ]

        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.setValue("WhereToGo-iOS/2.0 (Personal Travel Photo Spot App)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            return []
        }

        let decoded = try JSONDecoder().decode(WikimediaResponse.self, from: data)
        guard let pages = decoded.query?.pages else { return [] }

        var spots: [WikimediaPhotoSpot] = []
        let ignoredTerms = ["map", "logo", "flag", "coat of arms", "diagram", "locator", "icon", "seal", "plan", "chart", "aerial", "airplane", "aircraft", "flight", "from plane", "satellite", "cemetery", "grave", "plaque", "signpost", "construction", "demolition", "bus stop"]
        for page in pages.values {
            guard
                let coord = page.coordinates?.first,
                let info = page.imageinfo?.first,
                let mime = info.mime,
                (mime == "image/jpeg" || mime == "image/png" || mime == "image/webp")
            else {
                continue
            }

            let lowerTitle = page.title.lowercased()
            let cleanTitle = lowerTitle.replacingOccurrences(of: "file:", with: "").trimmingCharacters(in: .whitespaces)
            let rawDescPreview = stripHTML(info.extmetadata?.imageDescription?.value ?? "").lowercased()
            if cleanTitle.hasPrefix("over ")
                || ignoredTerms.contains(where: { lowerTitle.contains($0) || rawDescPreview.contains($0) }) {
                continue
            }

            let rawDesc = stripHTML(info.extmetadata?.imageDescription?.value ?? "")
            let mode = inferMode(title: page.title, description: rawDesc)
            let spot = WikimediaPhotoSpot(
                id: String(page.pageid),
                title: page.title,
                latitude: coord.lat,
                longitude: coord.lon,
                thumbnailURL: info.thumburl ?? info.url,
                pageURL: info.descriptionurl,
                artist: stripHTML(info.extmetadata?.artist?.value ?? "").trimmedNonEmpty,
                license: info.extmetadata?.licenseShortName?.value.trimmedNonEmpty,
                description: rawDesc.trimmedNonEmpty,
                suggestedMode: mode
            )
            spots.append(spot)
        }

        let origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return spots.sorted { lhs, rhs in
            let d1 = origin.distance(from: CLLocation(latitude: lhs.latitude, longitude: lhs.longitude))
            let d2 = origin.distance(from: CLLocation(latitude: rhs.latitude, longitude: rhs.longitude))
            return d1 < d2
        }
    }

    private static func inferMode(title: String, description: String) -> PhotoSpotMode {
        let combined = "\(title) \(description)".lowercased()
        let portraitKeywords = ["street", "alley", "cafe", "café", "wall", "door", "stair", "bridge", "arch", "courtyard", "garden", "arcade", "laneway", "mural", "station", "library", "街", "巷", "墙", "门", "桥", "庭院", "人像"]
        let landscapeKeywords = ["sunset", "sunrise", "lookout", "view", "panorama", "skyline", "mountain", "lake", "river", "harbour", "harbor", "coast", "beach", "bay", "cliff", "tower", "horizon", "park", "waterfall", "日落", "日出", "山", "湖", "海", "全景", "观景"]

        let isPortrait = portraitKeywords.contains { combined.contains($0) }
        let isLandscape = landscapeKeywords.contains { combined.contains($0) }

        if isPortrait && isLandscape { return .both }
        if isPortrait { return .portrait }
        return .landscape
    }

    private static func stripHTML(_ string: String) -> String {
        string.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct WikimediaResponse: Decodable {
    let query: WikimediaQuery?
}

private struct WikimediaQuery: Decodable {
    let pages: [String: WikimediaPage]?
}

private struct WikimediaPage: Decodable {
    let pageid: Int
    let title: String
    let coordinates: [WikimediaCoord]?
    let imageinfo: [WikimediaImageInfo]?
}

private struct WikimediaCoord: Decodable {
    let lat: Double
    let lon: Double
}

private struct WikimediaImageInfo: Decodable {
    let url: String?
    let thumburl: String?
    let descriptionurl: String?
    let mime: String?
    let extmetadata: WikimediaExtMetadata?
}

private struct WikimediaExtMetadata: Decodable {
    let artist: WikimediaMetaValue?
    let licenseShortName: WikimediaMetaValue?
    let imageDescription: WikimediaMetaValue?

    enum CodingKeys: String, CodingKey {
        case artist = "Artist"
        case licenseShortName = "LicenseShortName"
        case imageDescription = "ImageDescription"
    }
}

private struct WikimediaMetaValue: Decodable {
    let value: String
}
