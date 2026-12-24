import Combine
import CoreLocation
import Foundation

@MainActor
final class LocationService: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var currentLocation: CLLocation?
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var isUpdating: Bool = false

    private let manager = CLLocationManager()
    private var waitingContinuations: [CheckedContinuation<CLLocation?, Never>] = []
    private var lastPublishedAt: Date?

    override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 40
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    var isDeniedOrRestricted: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    func requestPermissionAndStart() {
        lastErrorMessage = nil
        switch authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            startUpdating()
        case .denied, .restricted:
            lastErrorMessage = "定位权限已关闭，可在系统设置中开启以使用附近探索与精准机位。"
        @unknown default:
            break
        }
    }

    func startUpdating() {
        guard isAuthorized else {
            requestPermissionAndStart()
            return
        }
        guard !isUpdating else { return }
        isUpdating = true
        manager.startUpdatingLocation()
    }

    func stopUpdating() {
        isUpdating = false
        manager.stopUpdatingLocation()
    }

    func requestOneTimeLocation() async -> CLLocation? {
        if let currentLocation, abs(currentLocation.timestamp.timeIntervalSinceNow) < 90 {
            return currentLocation
        }
        guard isAuthorized else {
            requestPermissionAndStart()
            return nil
        }
        return await withCheckedContinuation { continuation in
            let shouldTriggerRequest = waitingContinuations.isEmpty
            waitingContinuations.append(continuation)
            if shouldTriggerRequest {
                manager.requestLocation()
            }
        }
    }

    private func resumeAllWaiting(with location: CLLocation?) {
        guard !waitingContinuations.isEmpty else { return }
        let pending = waitingContinuations
        waitingContinuations.removeAll()
        for continuation in pending {
            continuation.resume(returning: location)
        }
    }

    static func formattedDistance(from origin: CLLocation?, to coordinate: CLLocationCoordinate2D) -> String? {
        guard let origin else { return nil }
        let target = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let meters = origin.distance(from: target)
        if meters < 1000 {
            return "\(Int(meters.rounded()))m"
        } else {
            return String(format: "%.1fkm", meters / 1000.0)
        }
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.startUpdating()
            } else if status == .denied || status == .restricted {
                self.isUpdating = false
                self.lastErrorMessage = "定位权限已关闭，可在系统设置中开启。"
                self.resumeAllWaiting(with: nil)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            let now = Date()
            let shouldPublish: Bool
            if let existing = self.currentLocation {
                let moved = latest.distance(from: existing)
                let elapsed = self.lastPublishedAt.map { now.timeIntervalSince($0) } ?? .infinity
                shouldPublish = moved >= 35 || (elapsed >= 20 && latest.horizontalAccuracy < existing.horizontalAccuracy)
            } else {
                shouldPublish = true
            }

            if shouldPublish {
                self.currentLocation = latest
                self.lastPublishedAt = now
                self.lastErrorMessage = nil
            }
            self.resumeAllWaiting(with: latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.lastErrorMessage = "暂时无法获取当前 GPS 位置，请稍后重试。"
            self.resumeAllWaiting(with: self.currentLocation)
        }
    }
}
