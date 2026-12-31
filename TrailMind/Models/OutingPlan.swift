import Foundation

/// What an outing already says about the tour that is planned next, so nobody has to know
/// where to start: the area, the length of the trip and where the day before ended.
enum OutingPlan {
    /// The whole trip in one go: Wanderful suggests the start, the end of every day and the finish.
    static func wholeTrip(of outing: Outing, profile: HikingPreferenceProfileV1?, now: Date = .now) -> PlanDraft {
        var draft = begin(outing, day: 0, profile: profile, now: now)
        draft.shape = outing.dayCount > 1 ? .multiDay : .loop
        draft.setDays(outing.dayCount)
        return draft
    }

    /// One day. It continues where the last tour before it ended. On a trip of several days the
    /// first one leads on to somewhere else; Wanderful suggests both ends. "Runde" is one tap away.
    static func day(_ day: Int, of outing: Outing, profile: HikingPreferenceProfileV1?, now: Date = .now, route: (UUID) -> TrailRoute?) -> PlanDraft {
        var draft = begin(outing, day: day, profile: profile, now: now)
        guard let place = continues(day, of: outing, route: route) else {
            if outing.dayCount > 1 { draft.shape = .pointToPoint }
            return draft
        }
        draft.start = .place
        draft.startPlace = place.start.name
        draft.startsAtPlace = true
        draft.knownStart = place.start
        draft.shape = place.isBase ? .loop : .pointToPoint
        draft.comesFrom = place.isBase ? "" : place.cameFrom ?? ""
        return draft
    }

    struct Continuation: Equatable {
        let start: LocationCandidate
        /// The day before ended where it began, so the group has a base.
        let isBase: Bool
        let cameFrom: String?
    }

    /// Where the group is on the morning of a day.
    static func continues(_ day: Int, of outing: Outing, route: (UUID) -> TrailRoute?) -> Continuation? {
        for earlier in (0..<max(0, day)).reversed() {
            guard let last = outing.tours(on: earlier).compactMap({ route($0.id) }).first else { continue }
            guard let end = last.path.last, let name = placeName(last.waypoints.last?.name ?? last.location) else { return nil }
            let isLoop = last.routeType == .loop
            let start = LocationCandidate(id: String(format: "tour:%.5f,%.5f", end.latitude, end.longitude), name: name, displayName: name,
                                          coordinate: Coordinate(latitude: end.latitude, longitude: end.longitude, elevationMeters: end.elevationMeters),
                                          semanticKind: .settlement, provider: .legacyCoordinateAdapter)
            return Continuation(start: start, isBase: isLoop, cameFrom: isLoop ? nil : placeName(last.waypoints.first?.name ?? ""))
        }
        return nil
    }

    /// A place from the outing's name that is probably meant, offered as one tap.
    static func suggestedPlace(of outing: Outing) -> String? {
        outing.area == nil ? PlanWords.place(inTitle: outing.title) : nil
    }

    private static func begin(_ outing: Outing, day: Int, profile: HikingPreferenceProfileV1?, now: Date) -> PlanDraft {
        var draft = PlanDraft(profile: profile)
        if let date = outing.day(day)?.date(minutes: OutingTour.defaultStartMinutes), date > now { draft.plannedStart = date }
        let named = suggestedPlace(of: outing).flatMap { LocationLanguageContext.broadRegion(in: $0) == nil ? nil : $0 }
        if let area = outing.area ?? named {
            draft.start = .place
            draft.startPlace = area
        } else if outing.dayCount > 1 {
            // Several days need an area; the phone's position would be a guess.
            draft.start = .place
        }
        return draft
    }

    private static func placeName(_ name: String) -> String? {
        let first = name.split(separator: ",").first?.trimmingCharacters(in: .whitespaces) ?? ""
        return first.isEmpty ? nil : first
    }
}
