import Foundation
import CoreLocation

final class NativeLocationManager: NSObject, CLLocationManagerDelegate {
    static let shared = NativeLocationManager()

    var onLocationFix: ((Double, Double, Int, Double) -> Void)?

    private let manager = CLLocationManager()
    private var trackingEnabled = false
    private var lastValidLocation: CLLocation?
    private var lastMovingAt: Date = .distantPast
    private var idleWatchdog: Timer?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false

        if let bgModes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String],
           bgModes.contains("location") {
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
        }
    }

    func requestPermissionsUpfront() {
        let status = manager.authorizationStatus
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse {
            manager.requestAlwaysAuthorization()
        }
    }

    func setTrackingEnabled(_ enabled: Bool) {
        guard trackingEnabled != enabled else { return }
        trackingEnabled = enabled

        if enabled {
            requestPermissionsUpfront()
            manager.startUpdatingLocation()
            startIdleWatchdog()
        } else {
            manager.stopUpdatingLocation()
            stopIdleWatchdog()
            lastValidLocation = nil
        }
    }

    private func startIdleWatchdog() {
        stopIdleWatchdog()
        idleWatchdog = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            guard let self = self, self.trackingEnabled else { return }
            if let lastLoc = self.lastValidLocation,
               Date().timeIntervalSince(self.lastMovingAt) > 8.5 {
                self.onLocationFix?(
                    lastLoc.coordinate.latitude,
                    lastLoc.coordinate.longitude,
                    0,
                    max(5.0, lastLoc.horizontalAccuracy)
                )
            }
        }
    }

    private func stopIdleWatchdog() {
        idleWatchdog?.invalidate()
        idleWatchdog = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if status == .authorizedWhenInUse && trackingEnabled {
            manager.requestAlwaysAuthorization()
        }
        if (status == .authorizedAlways || status == .authorizedWhenInUse) && trackingEnabled {
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard trackingEnabled, let loc = locations.last else { return }
        guard loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy <= 100 else { return }

        var computedKmh: Double = 0.0
        if loc.speed >= 0 {
            computedKmh = loc.speed * 3.6
        } else if let prev = lastValidLocation {
            let dt = loc.timestamp.timeIntervalSince(prev.timestamp)
            if dt >= 0.8 && dt <= 12.0 && loc.horizontalAccuracy <= 35.0 {
                let distMeters = loc.distance(from: prev)
                if distMeters >= max(4.5, loc.horizontalAccuracy * 0.45) {
                    computedKmh = min(240.0, (distMeters / dt) * 3.6)
                }
            }
        }

        lastValidLocation = loc
        let roundedSpeed = max(0, Int(computedKmh.rounded()))
        if roundedSpeed > 2 {
            lastMovingAt = Date()
        }

        onLocationFix?(
            loc.coordinate.latitude,
            loc.coordinate.longitude,
            roundedSpeed,
            loc.horizontalAccuracy
        )
    }
}
