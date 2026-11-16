import CoreLocation
import MapKit

/// What the user picks on the "From here" sheet. The prompt always names a
/// distance, so the three loop suggestions do not drift when nothing was typed.
struct StartFromHereRequest: Equatable, Sendable {
    var activity: ActivityType
    var distanceKm: Int

    init(activity: ActivityType, distanceKm: Int? = nil) {
        self.activity = activity
        self.distanceKm = Self.clamped(distanceKm ?? Self.defaultDistanceKm(for: activity), for: activity)
    }

    /// Starts from the Trail Profile when it knows the activity or a comfortable distance.
    init(profile: HikingPreferenceProfileV1?) {
        let activity = profile?.defaultActivity?.activityType ?? .hiking
        var distance: Int?
        if case let .distanceKilometers(minimum, maximum) = profile?.comfortableOuting {
            distance = Int(((minimum + maximum) / 2).rounded())
        }
        self.init(activity: activity, distanceKm: distance)
    }

    static func defaultDistanceKm(for activity: ActivityType) -> Int {
        switch activity {
        case .hiking: 10
        case .trailRunning: 8
        case .biking: 25
        }
    }

    static func distanceRange(for activity: ActivityType) -> ClosedRange<Int> {
        switch activity {
        case .hiking: 3...30
        case .trailRunning: 3...30
        case .biking: 10...100
        }
    }

    static func distanceStep(for activity: ActivityType) -> Int {
        activity == .biking ? 5 : 1
    }

    static func presets(for activity: ActivityType) -> [Int] {
        switch activity {
        case .hiking: [5, 10, 15, 20]
        case .trailRunning: [5, 8, 12, 16]
        case .biking: [15, 25, 40, 60]
        }
    }

    static func clamped(_ distance: Int, for activity: ActivityType) -> Int {
        let range = distanceRange(for: activity)
        let step = distanceStep(for: activity)
        let snapped = Int((Double(distance) / Double(step)).rounded()) * step
        return min(max(snapped, range.lowerBound), range.upperBound)
    }

    mutating func selectActivity(_ newActivity: ActivityType) {
        guard newActivity != activity else { return }
        activity = newActivity
        distanceKm = Self.defaultDistanceKm(for: newActivity)
    }

    /// Typical moving pace used only for the "about … h" hint on the sheet.
    var assumedPaceKmPerHour: Double {
        switch activity {
        case .hiking: 4
        case .trailRunning: 9
        case .biking: 18
        }
    }

    var estimatedMinutes: Int {
        Int((Double(distanceKm) / assumedPaceKmPerHour * 60 / 15).rounded()) * 15
    }

    /// Uses the same English prompt shape as the other one-tap ideas, which the
    /// parser and the online planner both read reliably.
    func prompt(placeName: String) -> String {
        let kind = switch activity {
        case .hiking: "hiking loop"
        case .trailRunning: "trail run loop"
        case .biking: "bike loop"
        }
        return "Plan an approximately \(distanceKm) km \(kind) from \(placeName)"
    }
}

enum CurrentLocationError: Error, Equatable, Sendable {
    case permissionDenied
    case permissionRestricted
    case unavailable
    case unnamedPlace
}

@MainActor
protocol CurrentLocationProviding: AnyObject {
    /// Reads the position once (asking for When In Use permission if needed) and
    /// names the nearest town so the request stays readable.
    func currentStart() async throws -> LocationCandidate
}

@MainActor
final class CoreLocationCurrentLocationService: NSObject, CurrentLocationProviding {
    private let manager = CLLocationManager()
    private var authorizationWaiter: CheckedContinuation<CLAuthorizationStatus, Never>?
    private var locationWaiter: CheckedContinuation<CLLocation, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    func currentStart() async throws -> LocationCandidate {
        var status = manager.authorizationStatus
        if status == .notDetermined {
            status = await withCheckedContinuation { continuation in
                authorizationWaiter = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: break
        case .restricted: throw CurrentLocationError.permissionRestricted
        default: throw CurrentLocationError.permissionDenied
        }

        let location = try await withCheckedThrowingContinuation { continuation in
            locationWaiter?.resume(throwing: CancellationError())
            locationWaiter = continuation
            manager.requestLocation()
        }
        let placeName = await Self.placeName(near: location)
        guard let placeName else { throw CurrentLocationError.unnamedPlace }
        return Self.candidate(for: location, placeName: placeName)
    }

    static func candidate(for location: CLLocation, placeName: String) -> LocationCandidate {
        let coordinate = Coordinate(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            elevationMeters: location.verticalAccuracy >= 0 ? location.altitude : nil
        )
        return LocationCandidate(
            id: String(format: "device:%.5f,%.5f", coordinate.latitude, coordinate.longitude),
            name: placeName,
            displayName: placeName,
            coordinate: coordinate,
            semanticKind: .settlement,
            locality: placeName,
            provider: .deviceLocation
        )
    }

    private static func placeName(near location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location),
              let item = try? await request.mapItems.first
        else { return nil }
        let name = item.addressRepresentations?.cityName ?? item.name
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension CoreLocationCurrentLocationService: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined, let waiter = authorizationWaiter else { return }
        authorizationWaiter = nil
        waiter.resume(returning: status)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, location.horizontalAccuracy >= 0,
              let waiter = locationWaiter
        else { return }
        locationWaiter = nil
        waiter.resume(returning: location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard let waiter = locationWaiter else { return }
        locationWaiter = nil
        if (error as? CLError)?.code == .denied {
            waiter.resume(throwing: CurrentLocationError.permissionDenied)
        } else {
            waiter.resume(throwing: CurrentLocationError.unavailable)
        }
    }
}
