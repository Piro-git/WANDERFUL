import Foundation

/// The wish as a readable sentence whose coloured words can be tapped.
struct PlanSentence {
    enum Token: Hashable, Sendable {
        case shape, activity, length, start, destination, date, wish(DesiredFeature), food, extra, more

        var identifier: String {
            switch self {
            case .shape: "shape"
            case .activity: "activity"
            case .length: "length"
            case .start: "start"
            case .destination: "destination"
            case .date: "date"
            case let .wish(wish): "wish.\(wish.rawValue)"
            case .food: "wish.food"
            case .extra: "wish.extra"
            case .more: "more"
            }
        }
    }

    /// A linking word with the tappable word that follows it, so a line never ends on "mit".
    struct Unit: Identifiable {
        let token: Token
        var lead = ""
        let word: String
        var trail = ""
        /// Still to be filled in.
        var isOpen = false
        var id: String { token.identifier }
    }

    let units: [Unit]

    init(draft: PlanDraft, language: AppLanguage, now: Date = .now) {
        let german = language == .german
        func text(_ english: String, _ german_: String) -> String { german ? german_ : english }
        var units = [
            Unit(token: .shape, lead: text("A", "Eine"), word: Self.word(for: draft.shape, language: language)),
            Unit(token: .activity, word: Self.phrase(for: draft.activity, language: language), trail: draft.shape == .pointToPoint ? "" : ",")
        ]
        if draft.shape != .pointToPoint {
            units.append(Unit(token: .length, word: Self.length(of: draft, language: language)))
        }
        let place = draft.startPlace.trimmingCharacters(in: .whitespacesAndNewlines)
        units.append(Unit(
            token: .start,
            lead: draft.shape == .loop ? text("from", "ab") : text("from", "von"),
            word: draft.start == .here ? text("here", "hier") : (place.isEmpty ? text("a place", "einem Ort") : place),
            isOpen: draft.start == .place && place.isEmpty
        ))
        if draft.shape != .loop {
            let destination = draft.destination.trimmingCharacters(in: .whitespacesAndNewlines)
            units.append(Unit(token: .destination, lead: text("to", "nach"),
                              word: destination.isEmpty ? "…" : destination, isOpen: destination.isEmpty))
        }
        units.append(Self.dateUnit(draft.plannedStart, language: language, now: now))
        var wishes = PlanDraft.wishChoices.filter(draft.wishes.contains).map {
            Unit(token: .wish($0), word: Self.word(for: $0, language: language))
        }
        if draft.wantsFood { wishes.append(Unit(token: .food, word: text("a food stop", "Einkehr"))) }
        let extra = draft.extraWish.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty { wishes.append(Unit(token: .extra, word: extra)) }
        for index in wishes.indices {
            if index == 0 { wishes[index].lead = text("with", "mit") }
            else if index == wishes.count - 1 { wishes[index].lead = text("and", "und") }
            if index < wishes.count - 2 { wishes[index].trail = "," }
        }
        self.units = units + wishes
    }

    /// The sentence without markup, for VoiceOver and for the pill above the results.
    var plainText: String {
        units.map { [$0.lead, $0.word + $0.trail].filter { !$0.isEmpty }.joined(separator: " ") }.joined(separator: " ")
    }

    static func word(for shape: TrailRouteType, language: AppLanguage) -> String {
        let german = language == .german
        return switch shape {
        case .loop: german ? "Runde" : "loop"
        case .pointToPoint: german ? "Strecke" : "route"
        case .multiDay: german ? "Mehrtagestour" : "multi-day tour"
        }
    }

    static func phrase(for activity: ActivityType, language: AppLanguage) -> String {
        let german = language == .german
        return switch activity {
        case .hiking: german ? "zu Fuß" : "on foot"
        case .trailRunning: german ? "als Trailrun" : "as a trail run"
        case .biking: german ? "mit dem Rad" : "by bike"
        }
    }

    static func word(for wish: DesiredFeature, language: AppLanguage) -> String {
        let german = language == .german
        return switch wish {
        case .forest: german ? "Wald" : "woods"
        case .water: german ? "Wasser" : "water"
        case .viewpoint: german ? "Aussicht" : "views"
        case .quiet: german ? "Ruhe" : "quiet"
        case .sunset: german ? "Sonnenuntergang" : "sunset"
        }
    }

    static func length(of draft: PlanDraft, language: AppLanguage) -> String {
        if draft.shape == .multiDay { return language == .german ? "\(draft.days) Tage" : "\(draft.days) days" }
        return draft.measure == .distance ? "\(draft.distanceKm) km" : duration(minutes: draft.minutes, language: language)
    }

    /// "4 Std.", "2½ Std." or "45 Min."
    static func duration(minutes: Int, language: AppLanguage) -> String {
        let hours = minutes / 60
        let german = language == .german
        let fraction = switch minutes % 60 { case 15: "¼"; case 30: "½"; case 45: "¾"; default: "" }
        guard hours > 0 else { return german ? "\(minutes) Min." : "\(minutes) min" }
        return "\(hours)\(fraction) \(german ? "Std." : "h")"
    }

    private static func dateUnit(_ date: Date?, language: AppLanguage, now: Date) -> Unit {
        let german = language == .german
        guard let date else { return Unit(token: .date, word: german ? "irgendwann" : "any day") }
        let word = dayWord(for: date, language: language, now: now)
        return Unit(token: .date, lead: word.needsArticle ? (german ? "am" : "on") : "", word: word.text)
    }

    static func dayWord(for date: Date, language: AppLanguage, now: Date) -> (text: String, needsArticle: Bool) {
        let german = language == .german
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return (german ? "heute" : "today", false)
        case 1: return (german ? "morgen" : "tomorrow", false)
        case 2...6: return (date.formatted(.dateTime.weekday(.wide).locale(language.locale)), true)
        default: return (date.formatted(.dateTime.day().month(.wide).locale(language.locale)), true)
        }
    }
}
