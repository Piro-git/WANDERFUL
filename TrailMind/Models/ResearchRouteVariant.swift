import Foundation

/// Alternatives have independent geometry evidence, never the primary route's quality review.
nonisolated struct ResearchRouteVariant: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case alternateCircuit = "alternate_circuit", fewerStops = "fewer_stops", moreStops = "more_stops" }
    enum Label: String, Codable, Sendable { case closestMatch = "closest_match", shorter, longer, moreElevation = "more_elevation", easier }
    let geometryProvider: RouteProviderIdentity
    let variantId: String
    let kind: Kind?
    let labels: [Label]

    enum CodingKeys: String, CodingKey { case variantId, kind, labels, accepted, qualityReviewed, reviewState, geometryProvider }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        geometryProvider = try values.decode(RouteProviderIdentity.self, forKey: .geometryProvider)
        variantId = try values.decode(String.self, forKey: .variantId)
        guard PlanningEvidenceDate.validLabel(variantId, maximum: 80),
              try values.decode(Bool.self, forKey: .accepted),
              try !values.decode(Bool.self, forKey: .qualityReviewed),
              try values.decode(String.self, forKey: .reviewState) == "geometry_checked" else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unsupported route variant evidence"))
        }
        kind = Kind(rawValue: try values.decode(String.self, forKey: .kind))
        labels = try values.decode([String].self, forKey: .labels).reduce(into: []) { result, raw in
            if let label = Label(rawValue: raw), !result.contains(label) { result.append(label) }
        }
    }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(variantId, forKey: .variantId)
        try values.encode(kind?.rawValue ?? "unknown", forKey: .kind)
        try values.encode(labels.map(\.rawValue), forKey: .labels)
        try values.encode(true, forKey: .accepted)
        try values.encode(false, forKey: .qualityReviewed)
        try values.encode("geometry_checked", forKey: .reviewState)
        try values.encode(geometryProvider.rawValue, forKey: .geometryProvider)
    }
}

/// Only meaningful while both independently checked suggestions are available.
enum HikingTripComparison: Hashable {
    case compact
    case additionalStops(count: Int, kilometers: Double, climb: Int?)

    static func compare(primary: inout TrailRoute, alternative: inout TrailRoute, compareClimb: Bool) {
        guard let days = primary.hikingDayCount, days > 1, alternative.hikingDayCount == days,
              let kind = alternative.researchVariant?.kind, kind == .fewerStops || kind == .moreStops else { return }
        let (short, long) = kind == .fewerStops ? (alternative, primary) : (primary, alternative)
        let shortStops = Set(short.dynamicResearchStops.map(\.id))
        let longStops = Set(long.dynamicResearchStops.map(\.id))
        let delta = long.distanceKilometers - short.distanceKilometers
        guard shortStops.isStrictSubset(of: longStops), delta >= 0.5 else { return }
        let extra = Self.additionalStops(count: longStops.count - shortStops.count, kilometers: delta,
                                         climb: compareClimb ? long.elevationGainMeters - short.elevationGainMeters : nil)
        primary.hikingTripComparison = kind == .fewerStops ? extra : .compact
        alternative.hikingTripComparison = kind == .fewerStops ? .compact : extra
    }
}
