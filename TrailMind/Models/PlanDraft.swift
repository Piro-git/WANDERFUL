import Foundation

/// One tour wish, put together by tapping words of a sentence. The planner still
/// receives an ordinary sentence, so a tapped and a typed wish take the same path.
struct PlanDraft: Equatable, Sendable {
    enum Start: Equatable, Sendable { case here, place }
    enum Measure: Equatable, Sendable { case distance, duration }

    static let wishChoices: [DesiredFeature] = [.forest, .water, .viewpoint, .quiet]
    static let shapes: [TrailRouteType] = [.loop, .pointToPoint, .multiDay]
    static let maximumWishLength = 160
    static let dayRange = 2...14
    static let minuteRange = 30...600
    static let minuteStep = 30

    private(set) var activity: ActivityType
    var shape: TrailRouteType = .loop
    /// A distance and a time are alternatives; the other one follows from the pace.
    var measure: Measure = .distance
    private(set) var distanceKm: Int
    private(set) var minutes: Int
    private(set) var days = 3
    var start: Start = .here
    var startPlace = ""
    var destination = ""
    /// Date and time of the start; nil while it is open.
    var plannedStart: Date?
    private(set) var wishes: Set<DesiredFeature> = []
    var wantsFood = false
    /// A wish in the person's own words.
    var extraWish = ""

    init(activity: ActivityType = .hiking, distanceKm: Int? = nil) {
        self.activity = activity
        let distance = Self.clamped(distanceKm ?? Self.defaultDistanceKm(for: activity), for: activity)
        self.distanceKm = distance
        minutes = Self.clampedMinutes(Int(Double(distance) / Self.pace(for: activity) * 60))
    }

    /// Starts from the Trail Profile where it knows an activity, a shape or a comfortable length.
    init(profile: HikingPreferenceProfileV1?) {
        var distance: Int?
        var duration: Int?
        switch profile?.comfortableOuting {
        case let .distanceKilometers(minimum, maximum)?: distance = Int(((minimum + maximum) / 2).rounded())
        case let .durationMinutes(minimum, maximum)?: duration = Int((Double(minimum + maximum) / 2).rounded())
        case nil: break
        }
        self.init(activity: profile?.defaultActivity?.activityType ?? .hiking, distanceKm: distance)
        if let duration {
            measure = .duration
            setMinutes(duration)
        }
    }

    // MARK: Length

    static func defaultDistanceKm(for activity: ActivityType) -> Int {
        switch activity {
        case .hiking: 10
        case .trailRunning: 8
        case .biking: 25
        }
    }

    static func distanceRange(for activity: ActivityType) -> ClosedRange<Int> {
        switch activity {
        case .hiking, .trailRunning: 3...30
        case .biking: 10...100
        }
    }

    static func distanceStep(for activity: ActivityType) -> Int { activity == .biking ? 5 : 1 }

    /// Typical moving pace, used only for the "about …" hint next to the chosen length.
    static func pace(for activity: ActivityType) -> Double {
        switch activity {
        case .hiking: 4
        case .trailRunning: 9
        case .biking: 18
        }
    }

    static func clamped(_ distance: Int, for activity: ActivityType) -> Int {
        let range = distanceRange(for: activity)
        let step = distanceStep(for: activity)
        let bounded = min(max(distance, range.lowerBound), range.upperBound)
        return Int((Double(bounded) / Double(step)).rounded()) * step
    }

    private static func clampedMinutes(_ minutes: Int) -> Int {
        let bounded = min(max(minutes, minuteRange.lowerBound), minuteRange.upperBound)
        return Int((Double(bounded) / Double(minuteStep)).rounded()) * minuteStep
    }

    mutating func selectActivity(_ newActivity: ActivityType) {
        guard newActivity != activity else { return }
        let time = minutes
        self = PlanDraft(activity: newActivity).adopting(self)
        if measure == .duration { setMinutes(time) }
    }

    private func adopting(_ other: PlanDraft) -> PlanDraft {
        var draft = other
        draft.activity = activity
        draft.distanceKm = distanceKm
        draft.minutes = minutes
        return draft
    }

    mutating func setDistance(_ kilometers: Int) { distanceKm = Self.clamped(kilometers, for: activity) }
    mutating func setMinutes(_ value: Int) { minutes = Self.clampedMinutes(value) }
    mutating func setDays(_ value: Int) { days = min(max(value, Self.dayRange.lowerBound), Self.dayRange.upperBound) }

    /// Switches between "how far" and "how long", carrying the length over at walking pace.
    mutating func switchMeasure() {
        switch measure {
        case .distance:
            setMinutes(Int(Double(distanceKm) / Self.pace(for: activity) * 60))
            measure = .duration
        case .duration:
            setDistance(Int((Double(minutes) / 60 * Self.pace(for: activity)).rounded()))
            measure = .distance
        }
    }

    var estimatedMinutes: Int { Int((Double(distanceKm) / Self.pace(for: activity) * 60 / 15).rounded()) * 15 }
    var estimatedKilometers: Int { max(1, Int((Double(minutes) / 60 * Self.pace(for: activity)).rounded())) }

    mutating func toggleWish(_ wish: DesiredFeature) {
        if wishes.remove(wish) == nil { wishes.insert(wish) }
    }

    // MARK: What is still open

    enum Missing: Equatable, Sendable { case start, destination }

    /// A loop needs a start, the other kinds a destination as well.
    var missing: Missing? {
        if start == .place, startPlace.trimmed.isEmpty { return .start }
        if shape != .loop, destination.trimmed.isEmpty { return .destination }
        return nil
    }

    // MARK: The sentence for the planner

    /// Place and length come first: the local parser and the online planner both read that
    /// order reliably, whatever wishes follow. `here` is the name of the place at the
    /// phone's position and is used only while the tour starts here.
    func prompt(here: String, language: AppLanguage) -> String {
        let german = language == .german
        let from = start == .here ? here : startPlace.trimmed
        let own = extraWish.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(Self.maximumWishLength)
        guard shape == .loop else {
            let route = german
                ? "\(journeyName(german: true)) von \(from) nach \(destination.trimmed)"
                : "\(journeyName(german: false)) from \(from) to \(destination.trimmed)"
            // The parser reads a destination up to "mit" or "gern", so wishes start with these.
            let chosen = Self.wishChoices.filter(wishes.contains).map { Self.noun(for: $0, german: german) }
                + (wantsFood ? [german ? "Einkehr" : "a place to eat"] : [])
            let with = chosen.isEmpty ? "" : (german ? ", mit " : ", with ") + chosen.joined(separator: ", ")
            let gladly = own.isEmpty ? "" : (german ? ", gern " : ", where possible ") + own
            return route + with + gladly
        }
        let loop = switch activity {
        case .hiking: german ? "Rundwanderung" : "Hiking loop"
        case .trailRunning: german ? "Trailrun als Runde" : "Trail run loop"
        case .biking: german ? "Radtour als Runde" : "Bike loop"
        }
        let base = german ? "\(loop) ab \(from), ungefähr \(length(german: true))" : "\(loop) from \(from), about \(length(german: false))"
        let chosen = Self.wishChoices.filter(wishes.contains).map { Self.phrase(for: $0, german: german) }
            + (wantsFood ? [german ? "mit Einkehr" : "with a place to eat"] : [])
        let sentence = ([base] + chosen).joined(separator: ", ")
        return own.isEmpty ? sentence : "\(sentence). \(own)"
    }

    private func length(german: Bool) -> String {
        guard measure == .duration else { return "\(distanceKm) km" }
        guard minutes.isMultiple(of: 60) else { return german ? "\(minutes) Minuten" : "\(minutes) minutes" }
        let hours = minutes / 60
        return german ? (hours == 1 ? "1 Stunde" : "\(hours) Stunden") : (hours == 1 ? "1 hour" : "\(hours) hours")
    }

    private func journeyName(german: Bool) -> String {
        guard shape == .multiDay else {
            return switch activity {
            case .hiking: german ? "Wanderung" : "Hike"
            case .trailRunning: german ? "Trailrun" : "Trail run"
            case .biking: german ? "Radtour" : "Bike ride"
            }
        }
        return switch activity {
        case .hiking: german ? "\(days)-tägige Wanderung" : "\(days)-day hike"
        case .trailRunning: german ? "\(days)-tägige Trailrun-Tour" : "\(days)-day tour as a trail run"
        case .biking: german ? "\(days)-tägige Radtour" : "\(days)-day bike tour"
        }
    }

    private static func phrase(for wish: DesiredFeature, german: Bool) -> String {
        switch wish {
        case .forest: german ? "durch den Wald" : "through the woods"
        case .water: german ? "am Wasser entlang" : "along the water"
        case .viewpoint: german ? "mit Aussicht" : "with views"
        case .quiet: german ? "auf ruhigen Wegen" : "on quiet paths"
        case .sunset: german ? "zum Sonnenuntergang" : "at sunset"
        }
    }

    private static func noun(for wish: DesiredFeature, german: Bool) -> String {
        switch wish {
        case .forest: german ? "Wald" : "forest"
        case .water: german ? "Wasser" : "water"
        case .viewpoint: german ? "Aussicht" : "views"
        case .quiet: german ? "ruhigen Wegen" : "quiet paths"
        case .sunset: german ? "Sonnenuntergang" : "sunset"
        }
    }

    // MARK: Reading free text

    /// Takes over what the local parser can read from someone's own words. Everything it
    /// can't read stays as it was; the words themselves are never thrown away.
    mutating func adopt(words: String) {
        let text = words.trimmed
        guard !text.isEmpty else { return }
        let parser = RoutePromptParser()
        let stated = parser.hikingPreferenceExplicitness(in: text)
        if let days = MultiDayPromptReading.requestedDays(in: text) {
            shape = .multiDay
            setDays(days)
        }
        guard let parsed = try? parser.parse(text) else { return }
        if stated.activity == .specified { selectActivity(parsed.activityType) }
        if shape != .multiDay { shape = parsed.routeType }
        start = .place
        startPlace = parsed.startLocationQuery
        if let end = parsed.endLocationQuery { destination = end }
        if let kilometers = parsed.preferredDistanceKilometers {
            measure = .distance
            setDistance(Int(kilometers.rounded()))
        } else if let hours = parsed.preferredDurationHours {
            measure = .duration
            setMinutes(Int((hours * 60).rounded()))
        }
        wishes.formUnion(parsed.desiredFeatures.filter(Self.wishChoices.contains))
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
