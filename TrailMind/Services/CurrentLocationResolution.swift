import CoreLocation
import MapKit

@MainActor
protocol CurrentPlaceProviding: AnyObject {
    func currentPlace() async throws -> LocationCandidate
}

/// "Near me" must start from the device position. Geocoding a self-reference
/// such as "me" finds unrelated places (the ISO code ME is Montenegro).
@MainActor
final class CurrentLocationAwareResolver: LocationResolving {
    private let base: any LocationResolving
    private let currentPlace: any CurrentPlaceProviding

    init(base: any LocationResolving, currentPlace: any CurrentPlaceProviding) {
        self.base = base
        self.currentPlace = currentPlace
    }

    func resolve(_ context: LocationQueryContext) async throws -> LocationResolution {
        guard context.requestedField != .endLocationQuery,
              Self.refersToCurrentLocation(context.originalQuery)
        else {
            return try await base.resolve(context)
        }
        do {
            return .resolved(try await currentPlace.currentPlace())
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return .needsClarification(
                LocationClarification(
                    query: context.originalQuery,
                    question: "Where should the hike start?",
                    supportingText: "Wanderful can’t read your current location. Enter a nearby town, valley or trailhead, or allow location access in Settings.",
                    candidates: [],
                    allowsFreeText: true
                )
            )
        }
    }

    private static let selfReferences: Set<String> = [
        "me", "myself", "here", "near me", "close to me", "around me", "near here",
        "my location", "my current location", "current location", "my position",
        "mir", "mich", "hier", "bei mir", "um mich herum", "in meiner nahe", "meiner nahe",
        "hier in der nahe", "mein standort", "meinem standort", "meinen standort",
        "aktueller standort", "aktuellem standort", "mein aktueller standort",
        "meinem aktuellen standort", "meine position", "aktuelle position"
    ]

    static func refersToCurrentLocation(_ query: String) -> Bool {
        selfReferences.contains(LocationLanguageContext.normalizedWords(query).lowercased())
    }
}

/// One-shot device position, named after the town it lies in.
@MainActor
final class DeviceCurrentPlaceProvider: NSObject, CurrentPlaceProviding {
    private let manager = CLLocationManager()
    private var authorizationWaiters: [CheckedContinuation<Void, Never>] = []
    private var locationWaiters: [CheckedContinuation<CLLocation, Error>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func currentPlace() async throws -> LocationCandidate {
        guard CLLocationManager.locationServicesEnabled() else {
            throw RouteLocationServiceError.servicesDisabled
        }
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { continuation in
                authorizationWaiters.append(continuation)
                if authorizationWaiters.count == 1 {
                    manager.requestWhenInUseAuthorization()
                }
            }
        }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            break
        case .restricted:
            throw RouteLocationServiceError.permissionRestricted
        default:
            throw RouteLocationServiceError.permissionDenied
        }

        let location = try await withCheckedThrowingContinuation { continuation in
            locationWaiters.append(continuation)
            if locationWaiters.count == 1 {
                manager.requestLocation()
            }
        }
        let mapItem = try? await MKReverseGeocodingRequest(location: location)?.mapItems.first
        return Self.candidate(for: location, mapItem: mapItem)
    }

    static func candidate(for location: CLLocation, mapItem: MKMapItem?) -> LocationCandidate {
        let coordinate = Coordinate(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            elevationMeters: location.altitude.isFinite ? location.altitude : nil
        )
        let representations = mapItem?.addressRepresentations
        let city = representations?.cityName
        let country = representations?.regionName
        let name = city ?? "Current location"
        let cityContext = representations?.cityWithContext(.full)
        return LocationCandidate(
            id: String(format: "current:%.4f,%.4f", coordinate.latitude, coordinate.longitude),
            name: name,
            displayName: cityContext ?? name,
            coordinate: coordinate,
            semanticKind: .settlement,
            locality: city,
            administrativeRegion: cityContext,
            country: country,
            countryCode: country.flatMap(LocationLanguageContext.explicitCountryCode(in:)),
            provider: .appleGeocoder
        )
    }

    private func finishLocation(_ result: Result<CLLocation, Error>) {
        let waiters = locationWaiters
        locationWaiters.removeAll()
        waiters.forEach { $0.resume(with: result) }
    }
}

extension DeviceCurrentPlaceProvider: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        let waiters = authorizationWaiters
        authorizationWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, location.horizontalAccuracy >= 0 else { return }
        finishLocation(.success(location))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finishLocation(.failure(RouteLocationServiceError.unavailable))
    }
}
