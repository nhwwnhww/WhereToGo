import Combine
import CoreLocation
import Foundation
import MapKit

struct PlaceSearchSuggestion: Identifiable {
    let completion: MKLocalSearchCompletion

    var id: String {
        "\(completion.title)|\(completion.subtitle)"
    }

    var title: String {
        completion.title
    }

    var subtitle: String {
        completion.subtitle
    }
}

struct PlaceSearchSelection: Equatable {
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    let sourceURL: String?
    let sourceProvider: String?
    let coordinateSource: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var coordinateText: String {
        String(format: "%.6f, %.6f", latitude, longitude)
    }

    init(
        name: String,
        address: String,
        latitude: Double,
        longitude: Double,
        sourceURL: String? = nil,
        sourceProvider: String? = nil,
        coordinateSource: String? = nil
    ) {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.sourceURL = sourceURL
        self.sourceProvider = sourceProvider
        self.coordinateSource = coordinateSource
    }

    init?(
        mapItem: MKMapItem,
        fallbackTitle: String,
        fallbackSubtitle: String,
        sourceURL: String? = nil,
        sourceProvider: String? = "搜索",
        coordinateSource: String? = "MapKit search"
    ) {
        let coordinate = mapItem.placemark.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate) else {
            return nil
        }

        let resolvedName = mapItem.name?.trimmedNonEmpty ?? fallbackTitle.trimmedNonEmpty ?? "地点"
        let resolvedAddress = Self.addressText(
            for: mapItem.placemark,
            resolvedName: resolvedName,
            fallbackSubtitle: fallbackSubtitle
        )

        self.name = resolvedName
        self.address = resolvedAddress
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.sourceURL = sourceURL
        self.sourceProvider = sourceProvider
        self.coordinateSource = coordinateSource
    }

    private static func addressText(
        for placemark: MKPlacemark,
        resolvedName: String,
        fallbackSubtitle: String
    ) -> String {
        if let title = placemark.title?.trimmedNonEmpty, title != resolvedName {
            return title
        }

        let street = [placemark.subThoroughfare, placemark.thoroughfare]
            .compactMap { $0?.trimmedNonEmpty }
            .joined(separator: " ")
        let parts = [
            street.trimmedNonEmpty,
            placemark.locality?.trimmedNonEmpty,
            placemark.administrativeArea?.trimmedNonEmpty,
            placemark.postalCode?.trimmedNonEmpty,
            placemark.country?.trimmedNonEmpty
        ].compactMap { $0 }
        let composedAddress = parts.joined(separator: ", ")

        return composedAddress.trimmedNonEmpty
            ?? fallbackSubtitle.trimmedNonEmpty
            ?? ""
    }
}

enum PlaceSearchState: Equatable {
    case idle
    case searching
    case results
    case noResults
    case failed(String)
}

final class PlaceSearchViewModel: NSObject, ObservableObject {
    @Published private(set) var suggestions: [PlaceSearchSuggestion] = []
    @Published private(set) var state: PlaceSearchState = .idle
    @Published private(set) var isResolvingSelection = false
    @Published private(set) var selectionErrorMessage: String?

    private let completer = MKLocalSearchCompleter()
    private var completionTask: Task<Void, Never>?
    private var activeQuery = ""
    private var activeSearch: MKLocalSearch?
    private var activeResolutionID: UUID?

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    deinit {
        completionTask?.cancel()
        activeSearch?.cancel()
    }

    func updateQuery(_ query: String) {
        completionTask?.cancel()
        activeQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        selectionErrorMessage = nil

        guard !activeQuery.isEmpty else {
            completer.queryFragment = ""
            suggestions = []
            state = .idle
            return
        }

        state = .searching
        let queryToApply = activeQuery

        completionTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 300_000_000)
            } catch {
                return
            }

            guard !Task.isCancelled, let self else { return }
            await self.applyQueryFragment(queryToApply)
        }
    }

    func clearSuggestions() {
        completionTask?.cancel()
        activeQuery = ""
        completer.queryFragment = ""
        suggestions = []
        state = .idle
    }

    @MainActor
    func resolve(_ suggestion: PlaceSearchSuggestion) async -> PlaceSearchSelection? {
        activeSearch?.cancel()
        selectionErrorMessage = nil

        let request = MKLocalSearch.Request(completion: suggestion.completion)
        let search = MKLocalSearch(request: request)
        let resolutionID = UUID()

        activeSearch = search
        activeResolutionID = resolutionID
        isResolvingSelection = true

        defer {
            if activeResolutionID == resolutionID {
                activeSearch = nil
                activeResolutionID = nil
                isResolvingSelection = false
            }
        }

        do {
            let response = try await search.start()
            guard activeResolutionID == resolutionID else {
                return nil
            }

            guard let mapItem = response.mapItems.first,
                  let selection = PlaceSearchSelection(
                    mapItem: mapItem,
                    fallbackTitle: suggestion.title,
                    fallbackSubtitle: suggestion.subtitle
                  ) else {
                selectionErrorMessage = "没有找到可保存的地点详情。"
                return nil
            }

            return selection
        } catch is CancellationError {
            return nil
        } catch {
            guard activeResolutionID == resolutionID else {
                return nil
            }
            selectionErrorMessage = Self.message(for: error, fallback: "无法获取地点详情，请稍后重试。")
            return nil
        }
    }

    private func applySuggestions(_ newSuggestions: [PlaceSearchSuggestion]) {
        guard !activeQuery.isEmpty else {
            suggestions = []
            state = .idle
            return
        }

        suggestions = newSuggestions
        state = newSuggestions.isEmpty ? .noResults : .results
    }

    private func applyFailure(_ error: Error) {
        guard !activeQuery.isEmpty else {
            return
        }

        suggestions = []
        state = .failed(Self.message(for: error, fallback: "无法获取地点建议，请检查网络后重试。"))
    }

    private static func message(for error: Error, fallback: String) -> String {
        if let mapError = error as? MKError {
            switch mapError.code {
            case .loadingThrottled:
                return "搜索请求太频繁，请稍等片刻再试。"
            case .placemarkNotFound:
                return "没有找到匹配的地点。"
            case .serverFailure:
                return "地图服务暂时不可用，请稍后重试。"
            default:
                return fallback
            }
        }

        if let locationError = error as? CLError, locationError.code == .denied {
            return "地图搜索不需要定位权限，请继续输入更具体的地点名称。"
        }

        return fallback
    }

    @MainActor
    private func applyQueryFragment(_ query: String) {
        guard activeQuery == query else { return }
        completer.queryFragment = query
    }
}

extension PlaceSearchViewModel: MKLocalSearchCompleterDelegate {
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let suggestions = completer.results.map(PlaceSearchSuggestion.init(completion:))
        DispatchQueue.main.async { [weak self] in
            self?.applySuggestions(suggestions)
        }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.applyFailure(error)
        }
    }
}

extension String {
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
