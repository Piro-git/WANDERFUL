import Foundation

/// How a tour's date relates to now. Decides which step comes next.
nonisolated enum TourMoment: Equatable, Sendable {
    /// No date, or one that has passed.
    case open
    case ahead
    /// Under way today. The day counts from one.
    case today(day: Int)

    init(start: Date?, dayCount: Int, now: Date = .now, calendar: Calendar = .current) {
        guard let start else { self = .open; return }
        let passed = OutingDay(start, calendar: calendar).days(until: OutingDay(now, calendar: calendar), calendar: calendar)
        self = passed < 0 ? .ahead : passed < max(1, dayCount) ? .today(day: passed + 1) : .open
    }

    /// The same time of day on a later day of the tour.
    static func start(ofDay day: Int, from start: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: day - 1, to: start) ?? start.addingTimeInterval(Double(day - 1) * 86_400)
    }
}

extension TrailRoute {
    /// The days of a longer hike, each as a tour of its own for its weather, its evening light and
    /// Route Guidance. Length and climb are the day's share of what the routing service measured.
    func dayRoutes(language: AppLanguage) -> [TrailRoute] {
        let stages = HikingStage.of(self)
        guard !stages.isEmpty else { return [] }
        let words = TripStageCopy(route: self, stages: stages, language: language)
        let along = HikingStage.distances(on: path)
        let walks = stages.map { Walk(path: Array(path[$0.range]), kilometers: $0.kilometers) }
        let hours = walks.reduce(0) { $0 + $1.hours }, descent = walks.reduce(0) { $0 + $1.down }
        let instructions = RouteGuidancePlan(route: self)?.instructions ?? []
        return zip(stages, walks).map { stage, walk in
            let from = along[stage.range.lowerBound], to = along[stage.range.upperBound], isLast = stage.id == stages.count
            let known = Dictionary(routeInstructions.map { ($0.id, $0) }) { first, _ in first }
            let turns = instructions.filter { $0.distanceAlongRouteMeters >= from - 1 && ($0.distanceAlongRouteMeters < to - 1 || isLast) }.compactMap { known[$0.id] }
            return day(stage, title: words.numbered(stage), turns: turns, waypoints: [words.start(of: stage), words.end(of: stage)],
                       hours: hours > 0 ? durationHours * walk.hours / hours : durationHours / Double(stages.count),
                       loss: elevationLossMeters.map { descent > 0 ? Int((Double($0) * walk.down / descent).rounded()) : 0 })
        }
    }

    private func day(_ stage: HikingStage, title: String, turns: [RouteInstruction], waypoints names: [String], hours: Double, loss: Int?) -> TrailRoute {
        let part = Array(path[stage.range]), climb = stage.ascent ?? 0, type: TrailRouteType = .pointToPoint
        let difficulty = RouteDifficulty.estimated(distanceKilometers: stage.kilometers, elevationGainMeters: climb)
        // Only a route the routing service vouches for can pass that on to its days.
        let checked: RouteProvenance = if case let .routed(source) = provenance, RouteGuidanceEligibility(route: self).isEligible {
            .routingEngineOutput(provider: source.provider, strategy: source.strategy, activity: activity, routeType: type, distanceKilometers: stage.kilometers,
                                 elevationGainMeters: climb, elevationLossMeters: loss, durationHours: hours, difficulty: difficulty, path: part,
                                 routeInstructions: turns, verifiedCharacteristics: nil)
        } else { provenance }
        let ends = zip(names, [(0.0, WaypointKind.start, part[0]), (stage.kilometers, .finish, part[part.count - 1])]).map { name, end in
            Waypoint(name: name, detail: "", distanceKilometers: end.0, kind: end.1, coordinate: end.2)
        }
        var result = TrailRoute(
            id: Self.id(ofDay: stage.id, in: id), provenance: checked, title: title, location: names[0], activity: activity,
            distanceKilometers: stage.kilometers, elevationGainMeters: climb, elevationLossMeters: loss, durationHours: hours, difficulty: difficulty,
            routeType: type, summary: summary, whyItMatches: whyItMatches, highlights: [], waypoints: ends, days: [], safetyNotes: safetyNotes,
            elevationProfile: part.compactMap(\.elevationMeters), path: part, routeInstructions: turns)
        result.dynamicResearchStops = dynamicResearchStops.filter { stage.range.contains(RouteEditDraft.index(of: $0.routeCoordinate, on: path)) }
        result.localConditions = localConditions
        return result
    }

    /// Always the same for the same day, and never the id of the whole tour.
    private static func id(ofDay day: Int, in route: UUID) -> UUID {
        var bytes = route.uuid
        bytes.14 ^= 0xD4
        bytes.15 ^= UInt8(truncatingIfNeeded: day)
        return UUID(uuid: bytes)
    }

    /// What a stretch takes on foot by the usual rule: 4 km, 300 m up or 500 m down an hour.
    /// Only used to divide the measured walking time among the days.
    private struct Walk {
        let hours: Double
        let down: Double

        init(path: [GeoPoint], kilometers: Double) {
            let heights = path.compactMap(\.elevationMeters)
            let steps = heights.count == path.count ? zip(heights, heights.dropFirst()).map { $1 - $0 } : []
            let up = steps.filter { $0 > 0 }.reduce(0, +)
            down = -steps.filter { $0 < 0 }.reduce(0, +)
            let flat = kilometers / 4, steep = up / 300 + down / 500
            hours = max(flat, steep) + min(flat, steep) / 2
        }
    }
}
