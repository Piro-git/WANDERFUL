import CoreLocation
import MapKit

/// What the user picks on the "From here" sheet. The prompt always names a
/// target distance, so the planner can rank available loops against it.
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
        let bounded = min(max(distance, range.lowerBound), range.upperBound)
        return Int((Double(bounded) / Double(step)).rounded()) * step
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
    case reducedAccuracy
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
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    private var activeLookupID: UUID?
    private var manager: CLLocationManager?
    private var locationWaiter: CheckedContinuation<CLLocation, Error>?
    private var hasRequestedLocation = false
    private var reverseRequest: MKReverseGeocodingRequest?

    func currentStart() async throws -> LocationCandidate {
        try Task.checkCancellation()
        guard activeLookupID == nil else { throw CurrentLocationError.unavailable }
        let lookupID = UUID()
        activeLookupID = lookupID
        defer {
            activeLookupID = nil
            reverseRequest = nil
        }

        return try await withTaskCancellationHandler {
            let location = try await readLocation()
            try Task.checkCancellation()
            let placeName = try await placeName(near: location)
            try Task.checkCancellation()
            return Self.candidate(for: location, placeName: placeName)
        } onCancel: {
            Task { @MainActor in
                self.cancelLookup(id: lookupID)
            }
        }
    }

    private func cancelLookup(id: UUID) {
        guard id == activeLookupID else { return }
        if let manager {
            finishLocation(.failure(CancellationError()), from: manager)
        }
        reverseRequest?.cancel()
    }

    private func readLocation() async throws -> CLLocation {
        try Task.checkCancellation()
        // A fresh manager isolates each request from late callbacks after dismissal.
        let lookup = CLLocationManager()
        lookup.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        return try await withCheckedThrowingContinuation { continuation in
            manager = lookup
            locationWaiter = continuation
            lookup.delegate = self
            if lookup.authorizationStatus == .notDetermined {
                lookup.requestWhenInUseAuthorization()
            } else {
                locationManagerDidChangeAuthorization(lookup)
            }
        }
    }

    private func finishLocation(_ result: Result<CLLocation, Error>, from lookup: CLLocationManager) {
        guard manager === lookup, let waiter = locationWaiter else { return }
        lookup.delegate = nil
        lookup.stopUpdatingLocation()
        manager = nil
        locationWaiter = nil
        hasRequestedLocation = false
        waiter.resume(with: result)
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

    private func placeName(near location: CLLocation) async throws -> String {
        guard let request = MKReverseGeocodingRequest(location: location) else {
            throw CurrentLocationError.unnamedPlace
        }
        reverseRequest = request
        let item = try? await request.mapItems.first
        try Task.checkCancellation()
        let name = item?.addressRepresentations?.cityName ?? item?.name
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { throw CurrentLocationError.unnamedPlace }
        return trimmed
    }
}

extension CoreLocationCurrentLocationService: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ lookup: CLLocationManager) {
        guard manager === lookup else { return }
        switch lookup.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            guard lookup.accuracyAuthorization == .fullAccuracy else {
                finishLocation(.failure(CurrentLocationError.reducedAccuracy), from: lookup)
                return
            }
            guard !hasRequestedLocation else { return }
            hasRequestedLocation = true
            lookup.requestLocation()
        case .notDetermined:
            break
        case .restricted:
            finishLocation(.failure(CurrentLocationError.permissionRestricted), from: lookup)
        default:
            finishLocation(.failure(CurrentLocationError.permissionDenied), from: lookup)
        }
    }

    func locationManager(_ lookup: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, Self.isUsable(location) else {
            finishLocation(.failure(CurrentLocationError.unavailable), from: lookup)
            return
        }
        finishLocation(.success(location), from: lookup)
    }

    func locationManager(_ lookup: CLLocationManager, didFailWithError error: Error) {
        let reason: CurrentLocationError = (error as? CLError)?.code == .denied ? .permissionDenied : .unavailable
        finishLocation(.failure(reason), from: lookup)
    }

    static func isUsable(_ location: CLLocation, now: Date = .now) -> Bool {
        CLLocationCoordinate2DIsValid(location.coordinate)
            && (0...100).contains(location.horizontalAccuracy)
            && abs(now.timeIntervalSince(location.timestamp)) <= 30
    }
}
