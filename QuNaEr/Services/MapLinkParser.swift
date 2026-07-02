import CoreLocation
import Foundation
import MapKit

enum MapLinkParser {
    enum ImportError: LocalizedError {
        case unrecognized
        case shortLinkFailed

        var errorDescription: String? {
            switch self {
            case .unrecognized:
                "无法识别该地图链接，请尝试搜索地点名称或手动输入地址。"
            case .shortLinkFailed:
                "无法打开地图短链接，请检查网络后重试。"
            }
        }
    }

    private struct ParsedLink {
        var name: String?
        var address: String?
        var coordinate: CLLocationCoordinate2D?
        let sourceURL: String
        let provider: String

        var searchText: String? {
            name ?? address
        }
    }

    static func importPlace(from text: String) async throws -> PlaceSearchSelection {
        guard let originalURL = normalizedURL(from: text) else {
            throw ImportError.unrecognized
        }

        let resolvedURL = try await resolvedURLIfNeeded(originalURL)
        guard var parsedLink = parseInternal(resolvedURL) ?? parseInternal(originalURL) else {
            throw ImportError.unrecognized
        }

        parsedLink = ParsedLink(
            name: parsedLink.name,
            address: parsedLink.address,
            coordinate: parsedLink.coordinate,
            sourceURL: resolvedURL.absoluteString,
            provider: parsedLink.provider
        )

        if let searchText = parsedLink.searchText,
           let selection = try? await searchPlace(for: searchText, parsedLink: parsedLink) {
            return selection
        }

        if let coordinate = parsedLink.coordinate {
            return PlaceSearchSelection(
                name: parsedLink.name ?? parsedLink.address ?? "地图位置",
                address: parsedLink.address ?? parsedLink.name ?? "",
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                sourceURL: parsedLink.sourceURL,
                sourceProvider: parsedLink.provider,
                coordinateSource: "Map link"
            )
        }

        throw ImportError.unrecognized
    }

    static func parse(_ url: URL) -> ParsedMapLink? {
        guard let parsedLink = parseInternal(url) else {
            return nil
        }

        return ParsedMapLink(
            name: parsedLink.name,
            address: parsedLink.address,
            coordinate: parsedLink.coordinate,
            sourceURL: parsedLink.sourceURL,
            provider: parsedLink.provider
        )
    }

    private static func parseInternal(_ url: URL) -> ParsedLink? {
        guard let provider = provider(for: url) else {
            return nil
        }

        let queryItems = queryItems(for: url)
        var name: String?
        var address: String?
        var coordinate: CLLocationCoordinate2D?

        let queryCoordinate = firstCoordinate(
            queryItems["ll"],
            queryItems["center"],
            queryItems["q"],
            queryItems["query"]
        )
        coordinate = queryCoordinate ?? coordinateAfterAt(in: url.absoluteString)

        if let q = queryItems["q"]?.cleanedMapText {
            if coordinateFromText(q) == nil {
                name = q
            }
        }

        if let query = queryItems["query"]?.cleanedMapText, coordinateFromText(query) == nil {
            name = name ?? query
        }

        if let queryAddress = queryItems["address"]?.cleanedMapText {
            address = queryAddress
        }

        let pathName = placeNameFromPath(url.path)
        name = name ?? pathName

        guard name != nil || address != nil || coordinate != nil else {
            return nil
        }

        return ParsedLink(
            name: name,
            address: address,
            coordinate: coordinate,
            sourceURL: url.absoluteString,
            provider: provider
        )
    }

    private static func normalizedURL(from text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<"), trimmed.hasSuffix(">") {
            trimmed.removeFirst()
            trimmed.removeLast()
        }

        guard !trimmed.isEmpty else {
            return nil
        }

        if URL(string: trimmed)?.scheme != nil {
            return URL(string: trimmed)
        }

        return URL(string: "https://\(trimmed)")
    }

    private static func resolvedURLIfNeeded(_ url: URL) async throws -> URL {
        guard isShortLink(url) else {
            return url
        }

        do {
            let (_, response) = try await URLSession.shared.data(from: url)
            return response.url ?? url
        } catch {
            throw ImportError.shortLinkFailed
        }
    }

    private static func searchPlace(for query: String, parsedLink: ParsedLink) async throws -> PlaceSearchSelection? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query

        if let coordinate = parsedLink.coordinate {
            request.region = MKCoordinateRegion(
                center: coordinate,
                latitudinalMeters: 2_500,
                longitudinalMeters: 2_500
            )
        }

        let response = try await MKLocalSearch(request: request).start()
        guard let mapItem = response.mapItems.first,
              let searchedSelection = PlaceSearchSelection(
                mapItem: mapItem,
                fallbackTitle: parsedLink.name ?? query,
                fallbackSubtitle: parsedLink.address ?? "",
                sourceURL: parsedLink.sourceURL,
                sourceProvider: parsedLink.provider,
                coordinateSource: parsedLink.coordinate == nil ? "MapKit search" : "Map link"
              ) else {
            return nil
        }

        guard let coordinate = parsedLink.coordinate else {
            return searchedSelection
        }

        return PlaceSearchSelection(
            name: searchedSelection.name,
            address: searchedSelection.address,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            sourceURL: parsedLink.sourceURL,
            sourceProvider: parsedLink.provider,
            coordinateSource: "Map link"
        )
    }

    private static func provider(for url: URL) -> String? {
        guard let host = url.host?.lowercased() else {
            return nil
        }

        if host == "maps.apple.com" {
            return "Apple Maps"
        }

        if host.contains("google.") || host == "maps.app.goo.gl" || host == "goo.gl" {
            return "Google Maps"
        }

        return nil
    }

    private static func isShortLink(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else {
            return false
        }

        return host == "maps.app.goo.gl" || (host == "goo.gl" && url.path.hasPrefix("/maps"))
    }

    private static func queryItems(for url: URL) -> [String: String] {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return [:]
        }

        return items.reduce(into: [:]) { result, item in
            guard let value = item.value, !value.isEmpty else { return }
            result[item.name.lowercased()] = value
        }
    }

    private static func placeNameFromPath(_ path: String) -> String? {
        let decodedPath = path.removingPercentEncoding ?? path
        let parts = decodedPath
            .split(separator: "/")
            .map { String($0).replacingOccurrences(of: "+", with: " ") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let mapsIndex = parts.firstIndex(of: "maps") else {
            return nil
        }

        let meaningfulParts = Array(parts.dropFirst(mapsIndex + 1))
        if let placeName = part(after: "place", in: meaningfulParts) {
            return placeName
        }

        if let searchName = part(after: "search", in: meaningfulParts) {
            return searchName
        }

        if let dirIndex = meaningfulParts.firstIndex(of: "dir") {
            return meaningfulParts
                .dropFirst(dirIndex + 1)
                .last(where: isMeaningfulPathText)
        }

        return nil
    }

    private static func part(after marker: String, in parts: [String]) -> String? {
        guard let index = parts.firstIndex(of: marker) else {
            return nil
        }

        let nextIndex = parts.index(after: index)
        guard parts.indices.contains(nextIndex) else {
            return nil
        }

        let value = parts[nextIndex]
        return isMeaningfulPathText(value) ? value : nil
    }

    private static func isMeaningfulPathText(_ value: String) -> Bool {
        !value.hasPrefix("@") && !value.hasPrefix("data=") && !value.hasPrefix("!")
    }

    private static func firstCoordinate(_ values: String?...) -> CLLocationCoordinate2D? {
        for value in values {
            if let coordinate = coordinateFromText(value) {
                return coordinate
            }
        }

        return nil
    }

    private static func coordinateAfterAt(in text: String) -> CLLocationCoordinate2D? {
        guard let atRange = text.range(of: "@") else {
            return nil
        }

        return coordinateFromText(String(text[atRange.upperBound...]))
    }

    private static func coordinateFromText(_ text: String?) -> CLLocationCoordinate2D? {
        guard let text else {
            return nil
        }

        let cleaned = text.cleanedMapText
        let pattern = #"(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)"#
        guard
            let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
            let latitudeRange = Range(match.range(at: 1), in: cleaned),
            let longitudeRange = Range(match.range(at: 2), in: cleaned),
            let latitude = Double(cleaned[latitudeRange]),
            let longitude = Double(cleaned[longitudeRange]),
            (-90...90).contains(latitude),
            (-180...180).contains(longitude)
        else {
            return nil
        }

        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct ParsedMapLink {
    let name: String?
    let address: String?
    let coordinate: CLLocationCoordinate2D?
    let sourceURL: String
    let provider: String
}

private extension String {
    var cleanedMapText: String {
        (removingPercentEncoding ?? self)
            .replacingOccurrences(of: "+", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
