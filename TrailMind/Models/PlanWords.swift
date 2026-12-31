import Foundation

/// What the phone itself reads from someone's own words. It lights up the kind of tour while they
/// write and fills the sentence when they would rather tap. The planner still reads the words.
struct PlanWords: Equatable, Sendable {
    private(set) var shape: TrailRouteType?
    /// The number of days, when the words name one.
    private(set) var days: Int?
    private(set) var startsHere = false
    private(set) var place: String?
    /// "ab Goslar" is the start itself, "im Harz" only where to look for one.
    private(set) var isExactStart = false
    private(set) var destination: String?
    /// The places as they are written, with the word before them.
    private var said: [String] = []

    init(_ text: String) {
        let folded = " " + LocationLanguageContext.normalizedWords(text) + " "
        startsHere = Self.matches(Self.here, folded)
        readPlaces(in: text)
        if let days = MultiDayPromptReading.requestedDays(in: text) {
            shape = .multiDay
            if Self.matches(Self.countedDays, folded) { self.days = days }
        } else if Self.matches(Self.loop, folded) {
            shape = .loop
        } else if !MultiDayPromptReading.statesSingleDay(in: text), let days = Self.days(folded) {
            shape = .multiDay
            self.days = days
        } else if (destination != nil && (place != nil || startsHere)) || Self.matches(Self.oneWay, folded) {
            shape = .pointToPoint
        }
    }

    // MARK: Kind

    // "Hunderunde" and "Laufrunde" count, "im Grunde" and "rund 10 km" do not.
    private static let loop = regex(#" (?:\p{L}*(?<!g)runden?|rund(?:weg|tour|wanderung|kurs|strecke)\p{L}*|loops?|round trip|circuit|circular) "#)
    private static let oneWay = regex(#" (?:streckenwanderung\p{L}*|streckentour\p{L}*|one way|point to point|als strecke|von a nach b) "#)
    private static let countedDays = regex(#" (?:\d{1,2}|zwei|drei|vier|funf|sechs|sieben|acht|neun|zehn|two|three|four|five|six|seven|eight|nine|ten) ?(?:tag|tage|tages|tagig|day|days)"#)
    /// "3 Tage im Harz", but neither "in 3 Tagen" nor "3 Tage später".
    private static let someDays = regex(#"(?<! in| vor| seit| letzten| nachsten| next| last| within) (\d{1,2}|zwei|drei|vier|funf|sechs|sieben|acht|neun|zehn|two|three|four|five|six|seven|eight|nine|ten) (?:tage|days) (?!spater|danach|vorher|fruher|later|before|after|ago)"#)
    private static let here = regex(#" (?:ab hier|von hier aus|starting here|ab meinem standort) |(?<! weit| weg| entfernt| km| kilometer| minuten| min| stunde| stunden| far| away| minutes| miles| hour| hours) (?:von hier|from here|von meinem standort|from my location) (?!entfernt|weg |away)"#)

    private static func days(_ folded: String) -> Int? {
        guard let match = someDays?.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)),
              let range = Range(match.range(at: 1), in: folded), let days = MultiDayPromptReading.dayCount(String(folded[range])) else { return nil }
        return MultiDayPromptReading.dayRange.contains(days) ? days : nil
    }

    // MARK: Places

    private mutating func readPlaces(in text: String) {
        for match in Self.ranges(of: Self.departure, in: text) {
            guard let start = Self.name(at: text[match.upperBound...]) else { continue }
            place = start.name
            isExactStart = true
            let goal = Self.goal(after: start.rest)
            destination = goal?.name
            said = [String(text[match.lowerBound..<(goal?.rest ?? start.rest).startIndex])]
            return
        }
        if startsHere, let match = Self.ranges(of: Self.fromHere, in: text).first {
            let goal = Self.goal(after: text[match.upperBound...])
            destination = goal?.name
            said = [String(text[match.lowerBound..<(goal?.rest.startIndex ?? match.upperBound)])]
        }
        for area in [Self.namedArea, Self.nearby, Self.within] {
            for match in Self.ranges(of: area, in: text) {
                guard let found = Self.name(at: text[match.upperBound...]) else { continue }
                place = Self.uninflected(found.name, after: text[match].trimmingCharacters(in: .whitespaces))
                said.append(String(text[match.lowerBound..<found.rest.startIndex]))
                return
            }
        }
    }

    /// The end of a journey, directly after its start: "… nach Schierke".
    private static func goal(after rest: Substring) -> (name: String, rest: Substring)? {
        guard let next = onward?.firstMatch(in: String(rest), range: NSRange(rest.startIndex..., in: rest)),
              let range = Range(next.range, in: rest) else { return nil }
        return name(at: rest[range.upperBound...])
    }

    // "in der Nähe von Goslar" and "südlich von Goslar" look around, they do not start there.
    private static let departure = regex(#"(?<![\p{L}\p{N}])(?<!(?:Nähe|Umgebung|Region|Gegend|lich|weit|entfernt|oberhalb|unterhalb|away|far|hour|hours|km) )(?:[Ss]tart(?:en|ing)?(?: in| at| am| ist|:)|[Aa]b|[Vv]on|[Vv]om|[Ff]rom)\s+"#)
    private static let fromHere = regex(#"(?<![\p{L}\p{N}])(?:[Aa]b|[Vv]on|[Ff]rom|[Ss]tarting)\s+(?:hier(?: aus)?|here|meinem Standort|my location)(?![\p{L}])"#)
    private static let onward = regex(#"^\s*(?:bis nach|bis zum|bis zur|bis|nach|zum|zur|to|→)\s+"#)
    private static let namedArea = regex(#"(?<![\p{L}\p{N}])[Ii]n der (?:Region|Gegend|Umgebung|Nähe)(?: von| um)?\s+"#)
    private static let nearby = regex(#"(?<![\p{L}\p{N}])(?:[Bb]ei|(?:[Nn]örd|[Ss]üd|[Öö]st|[Ww]est)lich von|[Rr]und um|[Uu]m|[Nn]ahe|[Nn]ear|[Aa]round|[Cc]lose to)\s+"#)
    private static let within = regex(#"(?<![\p{L}\p{N}])(?:[Ii]n der|[Ii]n den|[Ii]n the|[Ii]m|[Ii]n)\s+"#)

    /// Places are written with a capital letter. "am Main" may join two parts of a name,
    /// a day, a person or the tour itself ends it.
    private static func name(at rest: Substring) -> (name: String, rest: Substring)? {
        var words: [Substring] = [], joining: [Substring] = []
        var index = rest.startIndex, end = index
        while words.count < 5, index < rest.endIndex {
            let word = rest[index...].prefix { !$0.isWhitespace }
            let bare = word.first == nil ? word : (word.hasPrefix("St.") ? word : word.prefix { !",.;:!?()\n".contains($0) })
            guard let first = bare.first else { break }
            let folded = LocationLanguageContext.normalizedWords(String(bare))
            if first.isUppercase, !never.contains(folded), !(words.isEmpty && landscape.contains(folded)) {
                words += joining + [bare]
                joining = []
                end = bare.endIndex
            } else if words.isEmpty ? articles.contains(folded) && joining.isEmpty : joiners.contains(folded) && joining.count < 2 {
                if !words.isEmpty { joining.append(bare) }
            } else { break }
            guard bare.endIndex == word.endIndex else { break }
            index = rest[word.endIndex...].firstIndex { !$0.isWhitespace } ?? rest.endIndex
        }
        guard !words.isEmpty else { return nil }
        return (words.joined(separator: " "), rest[end...])
    }

    private static let articles: Set<String> = ["der", "die", "das", "den", "dem", "the"]
    private static let joiners: Set<String> = ["am", "an", "der", "den", "dem", "im", "in", "ob", "vor", "bei", "auf", "of", "on", "upon", "the", "de", "del", "di", "la", "le", "les", "sur", "und"]
    /// Capitalised words that are no part of a place.
    private static let never: Set<String> = [
        "ich", "wir", "i", "a", "eine", "runde", "rundweg", "rundtour", "rundwanderung", "tour", "touren", "wanderung", "wandern", "wanderungen", "route", "strecke",
        "streckenwanderung", "mehrtagestour", "tagestour", "spaziergang", "trailrun", "lauf", "laufen", "radtour", "rad", "bike", "ride", "loop", "hike", "hiking", "walk", "trail", "run", "trip",
        "km", "kilometer", "kilometern", "tag", "tage", "tagen", "day", "days", "stunde", "stunden", "uhr", "woche", "wochen", "wochenende", "weekend", "monat", "jahr", "urlaub", "ferien",
        "freund", "freunde", "freunden", "freundin", "friends", "familie", "family", "kinder", "kindern", "kids", "hund", "dog", "oma", "opa", "eltern", "gruppe", "team", "leute", "leuten",
        "montag", "dienstag", "mittwoch", "donnerstag", "freitag", "samstag", "sonnabend", "sonntag", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "januar", "februar", "marz", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "dezember", "january", "february", "march", "may", "june", "july", "october", "december",
        "fruhling", "fruhjahr", "sommer", "herbst", "winter", "spring", "summer", "autumn", "morgen", "vormittag", "mittag", "nachmittag", "abend", "nacht", "ostern", "weihnachten", "silvester",
        "ziel", "start", "ende", "einkehr", "pause", "aussicht", "ausblick", "ruhe", "sonne", "schatten", "regen", "schnee", "sonnenaufgang", "sonnenuntergang", "ubernachtung", "hohenmeter", "hohenmetern"
    ]
    /// Landscape on its own is a wish; "Bayerischer Wald" is a place.
    private static let landscape: Set<String> = [
        "wald", "waldern", "see", "seen", "wasser", "fluss", "bach", "berg", "berge", "bergen", "gebirge", "meer", "natur", "tal", "stadt", "dorf", "heide", "feld", "feldern", "wasserfall",
        "park", "region", "gegend", "umgebung", "nahe", "gebiet", "land", "freien", "grunen"
    ]

    /// "in der Sächsischen Schweiz" names the Sächsische Schweiz.
    private static func uninflected(_ name: String, after preposition: String) -> String {
        guard let first = name.split(separator: " ").first, name.contains(" "), first.hasSuffix("ischen") else { return name }
        let rest = name.dropFirst(first.count)
        switch preposition.lowercased() {
        case "im": return String(first.dropLast(2)) + "er" + String(rest)
        case "in der", "in den": return String(first.dropLast()) + String(rest)
        default: return name
        }
    }

    // MARK: The title of an outing

    /// The place an outing is named after: "Harz-Wochenende" is about the Harz.
    static func place(inTitle title: String) -> String? {
        let read = PlanWords(title)
        if let place = read.place { return place }
        let words = title.split { $0.isWhitespace || $0 == "-" || $0 == "–" || $0 == "," }
            .prefix { !["mit", "with"].contains($0.lowercased()) }
            .filter { !never.contains(LocationLanguageContext.normalizedWords(String($0))) && $0.first?.isUppercase == true
                && !["ausflug", "reise", "huttentour", "wanderwochenende", "wanderurlaub", "wandertour", "abenteuer", "adventure"].contains(LocationLanguageContext.normalizedWords(String($0))) }
        guard (1...3).contains(words.count) else { return nil }
        return words.joined(separator: " ")
    }

    // MARK: What the sentence has no word for

    /// The parts of the text that none of the tapped words can say, so nothing gets lost.
    func rest(of text: String) -> String {
        var open = text
        for phrase in said { open = open.replacingOccurrences(of: phrase, with: "\n") }
        for known in [Self.saidLength, Self.saidDays, Self.clauseStart] {
            open = known?.stringByReplacingMatches(in: open, range: NSRange(open.startIndex..., in: open), withTemplate: "\n") ?? open
        }
        let parser = RoutePromptParser()
        return open.split { ",.;!?\n".contains($0) }.compactMap { clause in
            let words = clause.split(whereSeparator: \.isWhitespace).map(String.init)
            let open = words.filter { !Self.isSaid(LocationLanguageContext.normalizedWords($0)) }
            guard !open.isEmpty else { return nil }
            // "mit schöner Aussicht" is the wish itself, "mit Aussicht auf den Brocken" says more.
            if words.count <= 3, Self.wantsFood(String(clause)) || parser.desiredFeatures(in: String(clause)).contains(where: PlanDraft.wishChoices.contains) { return nil }
            return words.drop { Self.opening.contains(LocationLanguageContext.normalizedWords($0)) }.joined(separator: " ")
        }.joined(separator: ", ")
    }

    private static func isSaid(_ word: String) -> Bool {
        word.isEmpty || !word.contains(where: \.isLetter) || filler.contains(word) || opening.contains(word) || matches(loop, " \(word) ") || matches(oneWay, " \(word) ")
    }

    static func wantsFood(_ text: String) -> Bool { matches(food, " " + LocationLanguageContext.normalizedWords(text) + " ") }

    private static let clauseStart = regex(#"\s+(?:(?:und|and)\s+)?(?=(?:mit|with|über|via|zum|zur|vorbei|entlang|gern|gerne|am|an der)\s)|(?<!sicht|blick|Blick)\s+(?=auf d(?:en|ie|as)\s)|\s+(?:und|and)\s+"#)
    private static let saidLength = regex(#"(?i)(?:(?:ungefähr|etwa|ca\.?|rund|circa|about|around)\s+)?\d+(?:[.,]\d+)?\s*(?:km|kilometern?|h|std\.?|stunden?|min\.?|minuten|hours?|minutes)(?![\p{L}])"#)
    private static let saidDays = regex(#"(?i)(?<![\p{L}\p{N}])(?:mehrtägige?[nrs]?|multi-?day|(?:\d{1,2}|zwei|drei|vier|fünf|sechs|sieben|acht|neun|zehn|two|three|four|five|six|seven|eight|nine|ten)[\s-]?(?:tägige?[nrs]?|tage|days?))(?![\p{L}])"#)
    private static let food = regex(#" (?:mit einkehr|einkehr|with a place to eat|a place to eat|food stop) "#)
    /// Words that open a wish and carry nothing themselves.
    private static let opening: Set<String> = [
        "ich", "wir", "mochte", "mochten", "will", "wollen", "wurde", "wurden", "gern", "gerne", "bitte", "eine", "einen", "ein", "machen", "mache", "gehen", "plane", "mir", "uns", "mal", "und", "dann", "da", "so",
        "i", "we", "want", "to", "would", "like", "please", "a", "an", "go", "going", "do", "plan", "me", "us", "the"
    ]
    private static let filler: Set<String> = [
        "wandern", "laufen", "fahren", "wanderung", "tour", "mehrtagestour", "route", "strecke", "als", "lang", "etwa", "ca", "ungefahr", "radtour", "trailrun", "mit", "offenem", "ziel", "in", "der", "die", "im", "zu", "fuss",
        "hike", "hiking", "walk", "run", "ride", "bike", "trail", "round", "trip", "one", "way", "for", "about", "on", "foot", "with", "open", "finish"
    ]

    // MARK: Matching

    private static func regex(_ pattern: String) -> NSRegularExpression? { try? NSRegularExpression(pattern: pattern) }

    private static func matches(_ expression: NSRegularExpression?, _ text: String) -> Bool {
        expression?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func ranges(of expression: NSRegularExpression?, in text: String) -> [Range<String.Index>] {
        (expression?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []).compactMap { Range($0.range, in: text) }
    }
}
