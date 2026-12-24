import CoreLocation
import MapKit
import UIKit

enum NavigationMapPreference: String, CaseIterable, Identifiable {
    case askEveryTime
    case appleMaps
    case googleMaps

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .askEveryTime:
            "每次询问"
        case .appleMaps:
            "始终使用 Apple Maps"
        case .googleMaps:
            "始终使用 Google Maps"
        }
    }
}

enum NavigationTravelMode {
    case driving
    case walking

    var appleMapsMode: String {
        switch self {
        case .driving:
            MKLaunchOptionsDirectionsModeDriving
        case .walking:
            MKLaunchOptionsDirectionsModeWalking
        }
    }

    var googleMapsMode: String {
        switch self {
        case .driving:
            "driving"
        case .walking:
            "walking"
        }
    }
}

/// 统一导航调度服务：默认弹出原生底部选择面板，支持自由选择 Apple Maps 或 Google Maps；也可在「设置」中指定默认地图。
@MainActor
enum MapNavigationService {
    static let preferenceKey = "qunaer.navigation.preferredMap"

    static var preferredMap: NavigationMapPreference {
        get {
            let raw = UserDefaults.standard.string(forKey: preferenceKey) ?? NavigationMapPreference.askEveryTime.rawValue
            return NavigationMapPreference(rawValue: raw) ?? .askEveryTime
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: preferenceKey)
        }
    }

    static func navigate(
        name: String,
        coordinate: CLLocationCoordinate2D,
        mode: NavigationTravelMode = .driving
    ) {
        let displayName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "目的地" : name

        switch preferredMap {
        case .appleMaps:
            openInAppleMaps(name: displayName, coordinate: coordinate, mode: mode)
        case .googleMaps:
            openInGoogleMaps(coordinate: coordinate, mode: mode)
        case .askEveryTime:
            presentMapChooser(name: displayName, coordinate: coordinate, mode: mode)
        }
    }

    static func openInAppleMaps(
        name: String,
        coordinate: CLLocationCoordinate2D,
        mode: NavigationTravelMode = .driving
    ) {
        let placemark = MKPlacemark(coordinate: coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = name.isEmpty ? nil : name
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: mode.appleMapsMode
        ])
    }

    static func openInGoogleMaps(
        coordinate: CLLocationCoordinate2D,
        mode: NavigationTravelMode = .driving
    ) {
        let latLng = String(format: "%.6f,%.6f", coordinate.latitude, coordinate.longitude)

        var appBuilder = URLComponents()
        appBuilder.scheme = "comgooglemaps"
        appBuilder.host = ""
        appBuilder.queryItems = [
            URLQueryItem(name: "daddr", value: latLng),
            URLQueryItem(name: "directionsmode", value: mode.googleMapsMode)
        ]

        var webBuilder = URLComponents()
        webBuilder.scheme = "https"
        webBuilder.host = "www.google.com"
        webBuilder.path = "/maps/dir/"
        webBuilder.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "destination", value: latLng),
            URLQueryItem(name: "travelmode", value: mode.googleMapsMode)
        ]

        let fallbackWebURL = webBuilder.url

        if let appURL = appBuilder.url {
            UIApplication.shared.open(appURL, options: [:]) { opened in
                if !opened, let fallbackWebURL {
                    UIApplication.shared.open(fallbackWebURL, options: [:], completionHandler: nil)
                }
            }
        } else if let fallbackWebURL {
            UIApplication.shared.open(fallbackWebURL, options: [:], completionHandler: nil)
        }
    }

    private static func presentMapChooser(
        name: String,
        coordinate: CLLocationCoordinate2D,
        mode: NavigationTravelMode
    ) {
        guard let presenter = topViewController() else {
            openInAppleMaps(name: name, coordinate: coordinate, mode: mode)
            return
        }

        let alert = UIAlertController(
            title: "选择导航地图",
            message: name,
            preferredStyle: .actionSheet
        )

        alert.addAction(UIAlertAction(title: "Apple Maps", style: .default) { _ in
            openInAppleMaps(name: name, coordinate: coordinate, mode: mode)
        })

        alert.addAction(UIAlertAction(title: "Google Maps", style: .default) { _ in
            openInGoogleMaps(coordinate: coordinate, mode: mode)
        })

        alert.addAction(UIAlertAction(title: "取消", style: .cancel))

        if let popover = alert.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(
                x: presenter.view.bounds.midX,
                y: presenter.view.bounds.maxY - 60,
                width: 1,
                height: 1
            )
            popover.permittedArrowDirections = []
        }

        presenter.present(alert, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }

        let keyWindow = scenes
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first

        var current = keyWindow?.rootViewController
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }
}
