import Foundation

/// Short words for comparing routes. Everything here comes from the route's own
/// measured numbers, checked stops and mapped shares.
extension RouteLocalizedCopy {
    /// The places that make a generated route, or its own title.
    var headline: String {
        guard route.dynamicRouteOutcome != nil || route.researchVariant != nil else { return title }
        var names: [String] = []
        for stop in route.dynamicResearchStops where !names.contains(stop.name) { names.append(stop.name) }
        switch names.count {
        case 0: return title
        case 1: return names[0]
        default: return names[0] + text(" and ", " und ") + names[1]
        }
    }

    /// "Königstein" from "Königstein (Sächsische Schweiz)" or "Königstein, Sachsen"
    static func shortPlace(_ name: String?) -> String? {
        let first = name?.split(whereSeparator: { $0 == "," || $0 == "(" }).first?.trimmingCharacters(in: .whitespaces) ?? ""
        return first.isEmpty ? nil : first
    }

    /// "3 Tage von Wehlen bis Schmilka". Wanderful may have chosen both ends, so they are named.
    private var trip: String? {
        let days = route.hikingDayCount ?? 1
        guard days > 1 || route.routeType == .pointToPoint else { return nil }
        let count = days > 1 ? text("\(days) days", "\(days) Tage") : nil
        guard let start = Self.shortPlace(route.waypoints.first?.name), let finish = Self.shortPlace(route.waypoints.last?.name) else { return count }
        // "Wehlen – Schmilka" above already says it.
        if headline.contains(start), headline.contains(finish) { return count }
        if start == finish { return count.map { $0 + text(" from \(start)", " ab \(start)") } }
        let way = text("from \(start) to \(finish)", "von \(start) bis \(finish)")
        return count.map { "\($0) \(way)" } ?? way.capitalizedFirst
    }

    /// "3 stops, 60 % in the woods, 46 % by the water"
    var reason: String {
        var parts: [String] = []
        let stops = route.dynamicResearchStops.count
        if stops > 0 { parts.append(stops == 1 ? text("1 stop", "1 Stopp") : text("\(stops) stops", "\(stops) Stopps")) }
        if route.isVerifiedRoutedResult {
            if let forest = route.guideStory?.forestPercent, forest >= 10 {
                parts.append(text("\(forest)% in the woods", "\(forest)\u{00A0}% im Wald"))
            }
            if let water = route.guideStory?.waterPercent, water >= 5 {
                parts.append(text("\(water)% by the water", "\(water)\u{00A0}% am Wasser"))
            }
        }
        if parts.isEmpty || (parts.count == 1 && stops > 0) {
            if let paths = route.verifiedCharacteristics?.pathAndTrackRatio, paths >= 0.1 {
                let share = Int((paths * 100).rounded())
                parts.append(text("\(share)% paths and tracks", "\(share)\u{00A0}% Pfade und Feldwege"))
            }
        }
        if let trip { parts.insert(trip, at: 0) }
        if parts.isEmpty { parts = [routeType, activity] }
        return parts.joined(separator: ", ")
    }

    /// The request in a few words, for the pill above the map.
    static func shortRequest(of route: TrailRoute, prompt: String, language: AppLanguage) -> String {
        let copy = RouteLocalizedCopy(route: route, language: language)
        guard let metadata = route.planningMetadata else { return prompt }
        var parts: [String] = []
        if let days = route.hikingDayCount, days > 1 { parts.append(copy.text("\(days) days", "\(days) Tage")) }
        // Without any size in the words, a loop is planned around an assumed one. That is no wish.
        let isAssumed = metadata.targetDurationMinutes == nil && route.routeType == .loop
            && metadata.targetDistanceKm == RoutePlanningRequest.defaultLoopDistanceKm(for: metadata.activityType)
            && prompt.range(of: #"km\b|kilomet|\bmi\b|mile|meile"#, options: [.regularExpression, .caseInsensitive]) == nil
        if let distance = metadata.requestedDistanceKm, !isAssumed {
            parts.append(copy.distance(distance))
        } else if let minutes = metadata.targetDurationMinutes {
            parts.append(RouteDisplayFormat.duration(seconds: Double(minutes) * 60, language: language))
        }
        parts += metadata.desiredFeatures.prefix(3).map {
            switch $0 {
            case .forest: copy.text("forest", "Wald")
            case .water: copy.text("water", "Wasser")
            case .viewpoint: copy.text("views", "Aussicht")
            case .quiet: copy.text("quiet", "Ruhe")
            case .sunset: copy.text("sunset", "Sonnenuntergang")
            }
        }
        // A length alone says too little.
        if metadata.desiredFeatures.isEmpty, !parts.isEmpty, route.hikingDayCount == nil {
            parts.insert(PlanSentence.word(for: route.routeType, language: language).capitalizedFirst, at: 0)
        }
        return parts.isEmpty ? prompt : parts.joined(separator: ", ")
    }

    /// A stop only this one of the proposed routes has.
    func ownStop(among routes: [TrailRoute]) -> String? {
        let others = Set(routes.filter { $0.id != route.id }.flatMap(\.dynamicResearchStops).map(\.id))
        let own = route.dynamicResearchStops.first { !others.contains($0.id) }
        return Self.shortPlace(own?.name).map { text("with \($0)", "mit \($0)") }
    }

    /// What sets this route apart from the first one.
    func switchLabel(among routes: [TrailRoute]) -> String {
        if route.researchVariant?.labels.contains(.closestMatch) == true || route.researchComparisonLabels.contains(.closestMatch) {
            return text("Best match", "Passt am besten")
        }
        switch route.hikingTripComparison {
        case .compact: return text("Compact", "Kompakt")
        case let .additionalStops(count, _, _):
            return count == 1 ? text("1 more stop", "1 Stopp mehr") : text("\(count) more stops", "\(count) Stopps mehr")
        case nil: break
        }
        guard let first = routes.first, routes.count > 1 else { return routeType }
        if let target = route.planningMetadata?.targetDistanceKm {
            let closest = routes.min { abs($0.distanceKilometers - target) < abs($1.distanceKilometers - target) }
            if closest?.id == route.id { return text("Best match", "Passt am besten") }
        }
        let reference = route.id == first.id ? routes[1] : first
        let distance = route.distanceKilometers - reference.distanceKilometers
        if abs(distance) >= max(0.3, reference.distanceKilometers * 0.04) {
            return distance < 0 ? text("Shorter", "Kürzer") : text("Longer", "Länger")
        }
        let climb = route.elevationGainMeters - reference.elevationGainMeters
        if abs(climb) >= max(20, reference.elevationGainMeters / 12) {
            return climb < 0 ? text("Flatter", "Flacher") : text("More climbing", "Mehr Anstieg")
        }
        return text("Another way", "Anderer Weg")
    }
}
