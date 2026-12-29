import Foundation

/// One unbroken part of the route with the same mapped value, in walking order.
nonisolated struct RouteWaySpan: Codable, Hashable, Sendable {
    let value: String
    let meters: Double
}

/// What lies underfoot, grouped the way a hiker would name it. The groups only
/// sort OpenStreetMap values; anything unfamiliar stays "not mapped".
enum RouteSurfaceKind: String, CaseIterable, Sendable {
    case natural, gravel, unpaved, rock, wood, paving, asphalt, unknown

    init(mapped value: String) {
        switch value {
        case "ground", "dirt", "earth", "grass", "mud", "sand", "woodchips": self = .natural
        case "gravel", "fine_gravel", "compacted", "pebblestone": self = .gravel
        case "unpaved": self = .unpaved
        case "rock", "stone": self = .rock
        case "wood": self = .wood
        case "paving_stones", "sett", "cobblestone", "unhewn_cobblestone", "grass_paver": self = .paving
        case "paved", "asphalt", "concrete", "concrete:lanes", "concrete:plates": self = .asphalt
        default: self = .unknown
        }
    }
}

enum RouteWayKind: String, CaseIterable, Sendable {
    case path, track, footway, steps, cycleway, street, unknown

    init(mapped value: String) {
        switch value {
        case "path", "bridleway": self = .path
        case "track": self = .track
        case "footway", "pedestrian": self = .footway
        case "steps": self = .steps
        case "cycleway": self = .cycleway
        case "road", "residential", "living_street", "service", "unclassified", "tertiary",
             "secondary", "primary", "trunk", "motorway": self = .street
        default: self = .unknown
        }
    }
}

/// The shares of one map value along the route: `parts` for the strip, `rows` for the list.
struct RouteGroundSummary<Kind: Hashable & Sendable>: Equatable, Sendable {
    struct Part: Equatable, Sendable {
        let kind: Kind
        let meters: Double
    }

    let parts: [Part]
    /// Longest first; the unmapped rest comes last. Crumbs under 50 m stay in the strip only.
    let rows: [Part]
    let totalMeters: Double
    /// Routes saved by an older version know the shares but not where they lie.
    let isInWalkingOrder: Bool

    static var minimumRowMeters: Double { 50 }

    func share(_ part: Part) -> Double { totalMeters > 0 ? min(1, part.meters / totalMeters) : 0 }

    /// Nil when less than half of the route is mapped: too little for an honest picture.
    init?(spans: [RouteWaySpan], breakdown: [VerifiedRouteCharacteristicValue], routeMeters: Double,
          unknown: Kind, kind: (String) -> Kind) {
        guard routeMeters.isFinite, routeMeters > 0 else { return nil }
        isInWalkingOrder = !spans.isEmpty
        let mapped = isInWalkingOrder
            ? spans.map { Part(kind: kind($0.value), meters: $0.meters) }
            : breakdown.map { Part(kind: kind($0.value), meters: $0.distanceMeters) }
        guard mapped.allSatisfy({ $0.meters.isFinite && $0.meters >= 0 }) else { return nil }
        var totals: [Kind: Double] = [:]
        for part in mapped { totals[part.kind, default: 0] += part.meters }
        let known = totals.filter { $0.key != unknown }.values.reduce(0, +)
        guard known >= routeMeters / 2, known <= routeMeters * 1.02 else { return nil }
        totals[unknown] = max(0, routeMeters - known)
        let ordered = totals.map { Part(kind: $0.key, meters: $0.value) }
            .sorted { ($0.kind == unknown ? 1 : 0, -$0.meters) < ($1.kind == unknown ? 1 : 0, -$1.meters) }
        rows = ordered.filter { $0.meters >= Self.minimumRowMeters }
        totalMeters = routeMeters
        if isInWalkingOrder {
            var joined: [Part] = []
            for part in mapped where part.meters > 0 {
                if let last = joined.last, last.kind == part.kind {
                    joined[joined.count - 1] = Part(kind: part.kind, meters: last.meters + part.meters)
                } else {
                    joined.append(part)
                }
            }
            parts = joined
        } else {
            parts = ordered.filter { $0.meters > 0 }
        }
    }
}

extension VerifiedRouteCharacteristics {
    var ground: RouteGroundSummary<RouteSurfaceKind>? {
        RouteGroundSummary(spans: surfaceSpans, breakdown: surfaceBreakdown, routeMeters: routeDistanceMeters,
                           unknown: .unknown, kind: RouteSurfaceKind.init(mapped:))
    }

    var ways: RouteGroundSummary<RouteWayKind>? {
        RouteGroundSummary(spans: roadClassSpans, breakdown: roadClassBreakdown, routeMeters: routeDistanceMeters,
                           unknown: .unknown, kind: RouteWayKind.init(mapped:))
    }
}

/// A long part of the route in mapped woods or beside mapped water, sampled by the backend.
nonisolated struct RouteStretch: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case forest, water }
    let kind: Kind
    let fromMeters: Double
    let toMeters: Double

    /// Optional context: anything outside the measured route is dropped, never repaired.
    static func checked(_ candidates: [Self], routeMeters: Double) -> [Self] {
        guard candidates.count <= 6 else { return [] }
        return candidates.filter {
            $0.fromMeters.isFinite && $0.toMeters.isFinite && $0.fromMeters >= 0 &&
                $0.toMeters - $0.fromMeters >= 300 && $0.toMeters <= routeMeters * 1.02
        }
    }
}
