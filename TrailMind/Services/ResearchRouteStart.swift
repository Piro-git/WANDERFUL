import CoreLocation
import Foundation

/// A place to start that the backend chose because the request named only an area or a sight,
/// or that it suggests beside the user's own start. A mapped place where people can arrive:
/// it says nothing about a bus service or a free parking space.
nonisolated struct ResearchRouteStart: Decodable, Hashable, Sendable {
    enum Kind: String, Decodable, Sendable {
        case village, station, trailhead, parking
        case busStop = "bus_stop"
    }

    /// The edge of the woods near a town is close to it. A start for a named summit can be in
    /// another valley.
    static let maximumDistanceNearTown = 8_000.0
    static let maximumDistanceForSight = 65_000.0
    /// Up to here a loop is a normal day out.
    static let normalDayMeters = 18_000.0

    let id: String
    let name: String
    let kind: Kind
    let coordinate: DynamicResearchCoordinate
    /// To the named sight and back on mapped paths, when the start was chosen for one.
    let thereAndBackMeters: Double?

    /// Reads optional evidence. Anything unexpected counts as no start.
    static func read(_ raw: Any?, near requested: Coordinate, within meters: Double) -> Self? {
        guard let object = raw as? [String: Any], JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let start = try? JSONDecoder().decode(Self.self, from: data),
              start.id.hasPrefix("osm:"), PlanningEvidenceDate.validLabel(start.name, maximum: 120), start.coordinate.isValid,
              start.thereAndBackMeters.map({ $0.isFinite && $0 > 0 }) ?? true,
              start.distance(from: requested) <= meters else { return nil }
        return start
    }

    /// Worth a hint only when the planned tour is long and this start clearly shortens it.
    static func readShorter(_ raw: Any?, than routeMeters: Double, near requested: Coordinate) -> Self? {
        guard routeMeters > normalDayMeters, let start = read(raw, near: requested, within: maximumDistanceForSight),
              let meters = start.thereAndBackMeters, meters <= routeMeters * 0.8 else { return nil }
        return start
    }

    @MainActor var point: Coordinate { Coordinate(latitude: coordinate.latitude, longitude: coordinate.longitude) }

    func distance(from other: Coordinate) -> Double {
        CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }

    /// "Haltestelle Deutsch Evern Petersberg": people see what kind of place it is.
    func label(_ language: AppLanguage) -> String {
        let plain = name.replacingOccurrences(of: ", ", with: " ")
        let folded = plain.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        func named(_ prefix: String, unless words: [String]) -> String {
            words.contains(where: folded.contains) ? plain : prefix + " " + plain
        }
        let german = language == .german
        switch kind {
        case .village, .trailhead:
            return plain
        case .busStop:
            return named(german ? "Haltestelle" : "Bus stop", unless: ["haltestelle", "bus stop", "busbahnhof"])
        case .station:
            return named(german ? "Bahnhof" : "Station", unless: ["bahnhof", "bhf", "station", "hbf"])
        case .parking:
            return named(german ? "Parkplatz" : "Parking", unless: ["parkplatz", "parking", "car park", "parkeren"])
        }
    }

    /// The same request, starting here. The place is already known, so it is not looked up again.
    @MainActor func candidate(_ language: AppLanguage) -> LocationCandidate {
        LocationCandidate(id: id, name: label(language), displayName: label(language), coordinate: point,
                          semanticKind: kind == .village ? .settlement : .trailhead, provider: .legacyCoordinateAdapter)
    }

    func prompt(_ original: String, _ language: AppLanguage) -> String {
        let place = label(language)
        return original.trimmingCharacters(in: .whitespacesAndNewlines) +
            (language == .german ? " – aber mit Start in \(place)" : " – but starting in \(place)")
    }
}
