import Foundation

struct ParsedRoutePrompt: Equatable, Sendable {
    let routeType: TrailRouteType
    let startLocationQuery: String
    let endLocationQuery: String?
    let activityType: ActivityType
    let preferredDistanceKilometers: Double?
    let preferredDurationHours: Double?
    let difficulty: RouteDifficulty?
    let desiredFeatures: [DesiredFeature]
    let avoidFeatures: [AvoidFeature]

    var graphHopperProfile: String {
        switch activityType {
        case .biking:
            "bike"
        case .hiking, .trailRunning:
            "foot"
        }
    }
}

enum RoutePromptParserError: LocalizedError, Equatable {
    case invalidPrompt

    var errorDescription: String? {
        "Which area should I plan around?"
    }
}

struct RoutePromptParser: Sendable {
    private enum CaptureLayout {
        case startEnd
        case endStart
    }

    private static let loopPatterns: [NSRegularExpression] = [
        // "in der Region Harz", "in the Harz area": the plan sheet's words for a start that is still open
        try! NSRegularExpression(
            pattern: #"^.*?\bin\s+der\s+region\s+(.+?)\s*(?:[,.;!?]|\bmit\b|$)"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"^.*?\bin\s+the\s+(.+?)\s+area\b"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"^\s*.*?\b(?:rundwanderung|rundtour|wanderung|tour|hike|walk|trailrun|trail\s+run)\b.*?\b(?:in\s+den|in\s+der|in\s+the|im|in)\s+(.+?)(?:\s+(?:machen|planen|unternehmen|gehen|with|mit|for|für)\b|[.!?]|$)"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"^\s*(?:.+?\s+)?(?:rundwanderung|rundtour|runde)\s+(?:um|ab|bei)\s+(.+?)\s*$"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"^\s*(?:.+?\s+)?(?:wanderung|streckenwanderung|tour|lauf|trailrun|trail\s+run|hike|walk|run)\s+(?:um|ab|bei|around|near)\s+(.+?)\s*$"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"^\s*(?:.+?\s+)?(?:um|bei|around|near)\s+(.+?)\s+.*(?:wandern|wanderung|hike|trail\s*run|trailrun|laufen|run)\b.*$"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"^\s*(?:.+?\s+)?(?:im|in der|in den|in)\s+(.+?)\s+.*(?:wandern|wanderung|hike|laufen|trailrun|trail\s*run|run)\b.*$"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"^\s*(?:.+?\s+)?(?:loop|round\s+trip)\s+(?:around|from)\s+(.+?)\s*$"#,
            options: [.caseInsensitive]
        ),
        // "Mit dem Hund 10 km um Thale"
        try! NSRegularExpression(
            pattern: #"^\s*(?:.+?\s+)?\d+(?:[,.]\d+)?\s*(?:km|kilometer)\s+(?:rund\s+um|um|ab|bei|around|near)\s+(.+?)\s*$"#,
            options: [.caseInsensitive]
        )
    ]

    private static let patterns: [(regex: NSRegularExpression, layout: CaptureLayout)] = [
        // "Start: Ilsenburg, Ziel: Schierke"
        (
            try! NSRegularExpression(
                pattern: #"^\s*(?:(?:route|tour|wanderung|hike)\s*)?(?:start|startpunkt|von|from)\s*[:=-]?\s*(.+?)\s*(?:,|;|\||\s+)\s*(?:ziel|zielort|ende|nach|zum|zur|to)\s*[:=-]?\s*(.+?)\s*$"#,
                options: [.caseInsensitive]
            ),
            .startEnd
        ),
        // "Ilsenburg → Schierke"
        (
            try! NSRegularExpression(
                pattern: #"^\s*(.+?)\s*(?:→|->|–>|=>)\s*(.+?)\s*$"#,
                options: [.caseInsensitive]
            ),
            .startEnd
        ),
        // "nach Schierke von Ilsenburg"
        (
            try! NSRegularExpression(
                pattern: #"^\s*(?:.+?\s+)?(?:nach|zum|zur)\s+(.+?)\s+von\s+(.+?)\s*$"#,
                options: [.caseInsensitive]
            ),
            .endStart
        ),
        // "mach mir eine schöne Wanderung von Ilsenburg nach Schierke"
        (
            try! NSRegularExpression(
                pattern: #"^\s*(?:.+?\s+)?von\s+(.+?)\s+(?:nach|zum|zur|auf\s+den|auf\s+die|auf\s+das)\s+(.+?)\s*$"#,
                options: [.caseInsensitive]
            ),
            .startEnd
        ),
        // "Ilsenburg nach Schierke"
        (
            try! NSRegularExpression(
                pattern: #"^\s*(?:(?:wanderung|tour|route|strecke|radroute|radtour|lauf|trailrun)\s+)?(.+?)\s+(?:nach|zum|zur|bis)\s+(.+?)\s*$"#,
                options: [.caseInsensitive]
            ),
            .startEnd
        ),
        // "Plan a hike from Ilsenburg to Schierke"
        (
            try! NSRegularExpression(
                pattern: #"^\s*(?:.+?\s+)?from\s+(.+?)\s+to\s+(.+?)\s*$"#,
                options: [.caseInsensitive]
            ),
            .startEnd
        ),
        // "Ilsenburg to Schierke"
        (
            try! NSRegularExpression(
                pattern: #"^\s*(?:(?:hike|walk|route|tour|bike ride|run|trail run)\s+)?(.+?)\s+to\s+(.+?)\s*$"#,
                options: [.caseInsensitive]
            ),
            .startEnd
        )
    ]

    private static let trailingLocationPatterns = [
        #"\s+(?:mit|with)\s+(?:aussicht|views?|panorama|wald|forest|wasser|water|wasserfall|waterfall|ruhig|quiet|sonnenuntergang|sunset)\b.*$"#,
        #"\s+(?:mit|with)\s+(?:wenig|little|not too much)\s+(?:gleicher|same|shared|zuruck|zurück|back)\b.*$"#,
        #"\s+(?:moglichst|möglichst)\s+(?:wenig|kaum)\s+(?:gleicher|denselben|gleichen|same)\b.*$"#,
        #"\s+(?:,|;|-)?\s*(?:eher|rather)?\s*(?:easy|leicht|einfach|entspannt|relaxed|gentle)\b.*$"#,
        #"\s+(?:für|for)\s+\d+(?:[,.]\d+)?\s*(?:km|kilometer|h|std\.?|stunden?|hours?|hrs?)\b.*$"#,
        #"\s+(?:ca\.?|circa|ungefähr|ungefaehr|about|around)\s+\d+(?:[,.]\d+)?\s*(?:km|kilometer|h|std\.?|stunden?|hours?|hrs?|minutes?|minuten?|mins?)\b.*$"#,
        #"\s+(?:heute|morgen|today|tomorrow)\b.*$"#,
        // A place name ends where the sentence goes on: "Brocken machen ich möchte …",
        // "Ilsenburg über die Plessenburg", "the Brocken with waterfalls".
        #"(?:\s+|,\s*)(?:und|machen|mache|wandern|gehen|laufen|fahren|sehen|ich|wir|mit|über|ueber|via|with|and|where|wo|gerne|gern|dabei|um\s+zu)\b.*$"#
    ]

    private static let leadingLocationPatterns = [
        #"^(?:in\s+)?(?:der\s+)?(?:nähe|naehe)\s+(?:von\s+)?"#,
        #"^(?:the)\s+"#
    ]

    func parse(_ prompt: String) throws -> ParsedRoutePrompt {
        let prompt = Self.withoutRuledOutReturn(prompt)
        let candidates = promptCandidates(from: prompt)
        if candidates.count > 1 {
            for candidate in candidates {
                if let parsedPrompt = try? parseSingle(candidate) {
                    return parsedPrompt
                }
            }
        }

        return try parseSingle(prompt)
    }

    /// "nicht zurück nach Wehlen" names the one place that is not the destination.
    private static func withoutRuledOutReturn(_ prompt: String) -> String {
        prompt.replacingOccurrences(
            of: #"\s*,?\s*(?:(?:aber|but)\s+)?(?:nicht\s+(?:wieder\s+)?zurück\s+(?:nach|zum|zur|zu)|not\s+back\s+to)\s+[^,.;!?\n]+"#,
            with: "", options: [.regularExpression, .caseInsensitive])
    }

    /// Evaluates the raw prompt itself. Callers must retain this alongside the
    /// parsed result instead of reconstructing explicitness from parser
    /// defaults such as the default hiking activity.
    func hikingPreferenceExplicitness(
        in prompt: String
    ) -> AdventureIntentPreferenceExplicitnessV1 {
        let value = normalized(prompt)
        let noGeneralPreferences = containsAny(
            value,
            [
                "no special preferences", "anything is fine",
                "keine besonderen wunsche", "keine besondere praferenz", "egal was"
            ]
        )

        let activity: AdventureIntentPreferenceFieldStateV1
        if containsAny(
            value,
            ["any activity", "no activity preference", "egal welche aktivitat"]
        ) {
            activity = .noPreference
        } else if containsAny(
            value,
            [
                "fahrrad", "radfahrt", "radtour", "radroute", "bike", "biking", "cycling",
                "trailrun", "trail run", "running", "joggen", "lauf",
                "wandern", "wanderung", "hike", "hiking", "walk"
            ]
        ) {
            activity = .specified
        } else {
            activity = .omitted
        }

        let comfort: AdventureIntentPreferenceFieldStateV1
        if containsAny(
            value,
            [
                "any distance", "any duration", "no distance preference",
                "no duration preference", "egal wie weit", "egal wie lange"
            ]
        ) {
            comfort = .noPreference
        } else if preferredDistanceKilometers(in: prompt) != nil ||
                    preferredDurationHours(in: prompt) != nil {
            comfort = .specified
        } else {
            comfort = .omitted
        }

        let routeShape: AdventureIntentPreferenceFieldStateV1
        if containsAny(
            value,
            [
                "any route shape", "no route shape preference",
                "loop or point to point", "egal welche streckenform"
            ]
        ) {
            routeShape = .noPreference
        } else if containsRouteShapeCue(value) {
            routeShape = .specified
        } else {
            routeShape = .omitted
        }

        let requestedExperiences: AdventureIntentPreferenceFieldStateV1
        if noGeneralPreferences || containsAny(
            value,
            ["no scenery preference", "keine landschaftspraferenz"]
        ) {
            requestedExperiences = .noPreference
        } else if !desiredFeatures(in: prompt).isEmpty {
            requestedExperiences = .specified
        } else {
            requestedExperiences = .omitted
        }

        let softAvoidances: AdventureIntentPreferenceFieldStateV1
        if noGeneralPreferences || containsAny(
            value,
            ["no avoidances", "nothing to avoid", "nichts vermeiden", "keine vermeidungen"]
        ) {
            softAvoidances = .noPreference
        } else if !avoidFeatures(in: prompt).isEmpty {
            softAvoidances = .specified
        } else {
            softAvoidances = .omitted
        }

        return AdventureIntentPreferenceExplicitnessV1(
            activity: activity,
            comfortableOuting: comfort,
            routeShape: routeShape,
            requestedExperiences: requestedExperiences,
            softAvoidances: softAvoidances
        )
    }

    private func parseSingle(_ prompt: String) throws -> ParsedRoutePrompt {
        let fullRange = NSRange(prompt.startIndex..<prompt.endIndex, in: prompt)

        // "von A zum B … in Wasserfall sehen" names a journey; only explicit loop wording
        // lets a loop pattern read past it.
        let asksForLoop = containsAny(normalized(prompt), ["rundwanderung", "rundtour", "runde", "rundweg", "rund um", "loop", "round trip"])
        if asksForLoop, let loopPrompt = parseLoop(prompt, fullRange: fullRange) {
            return loopPrompt
        }

        for pattern in Self.patterns {
            guard
                let match = pattern.regex.firstMatch(in: prompt, range: fullRange),
                let startRange = Range(match.range(at: 1), in: prompt),
                let endRange = Range(match.range(at: 2), in: prompt)
            else {
                continue
            }

            let firstLocation = cleanLocation(String(prompt[startRange]))
            let secondLocation = cleanLocation(String(prompt[endRange]))
            let start: String
            let end: String
            switch pattern.layout {
            case .startEnd:
                start = firstLocation
                end = secondLocation
            case .endStart:
                start = secondLocation
                end = firstLocation
            }

            guard
                !start.isEmpty,
                !end.isEmpty,
                start.compare(end, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame
            else {
                continue
            }

            return ParsedRoutePrompt(
                routeType: .pointToPoint,
                startLocationQuery: start,
                endLocationQuery: end,
                activityType: activityType(in: prompt),
                preferredDistanceKilometers: preferredDistanceKilometers(in: prompt),
                preferredDurationHours: preferredDurationHours(in: prompt),
                difficulty: difficulty(in: prompt),
                desiredFeatures: desiredFeatures(in: prompt),
                avoidFeatures: avoidFeatures(in: prompt)
            )
        }

        if !asksForLoop, let loopPrompt = parseLoop(prompt, fullRange: fullRange) {
            return loopPrompt
        }

        throw RoutePromptParserError.invalidPrompt
    }

    private func promptCandidates(from prompt: String) -> [String] {
        prompt.components(separatedBy: .newlines)
            .map {
                $0.trimmingCharacters(
                    in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "#"))
                )
            }
            .filter { !$0.isEmpty }
    }

    private func parseLoop(_ prompt: String, fullRange: NSRange) -> ParsedRoutePrompt? {
        for pattern in Self.loopPatterns {
            guard
                let match = pattern.firstMatch(in: prompt, range: fullRange),
                let startRange = Range(match.range(at: 1), in: prompt)
            else {
                continue
            }

            let start = cleanLocation(String(prompt[startRange]))
            guard !start.isEmpty else {
                continue
            }

            return ParsedRoutePrompt(
                routeType: .loop,
                startLocationQuery: start,
                endLocationQuery: nil,
                activityType: activityType(in: prompt),
                preferredDistanceKilometers: preferredDistanceKilometers(in: prompt),
                preferredDurationHours: preferredDurationHours(in: prompt),
                difficulty: difficulty(in: prompt),
                desiredFeatures: desiredFeatures(in: prompt),
                avoidFeatures: avoidFeatures(in: prompt)
            )
        }

        return nil
    }

    private func cleanLocation(_ value: String) -> String {
        var cleaned = value.trimmingCharacters(
            in: CharacterSet.whitespacesAndNewlines.union(
                CharacterSet(charactersIn: #",.;:!?'"„“#"#)
            )
        )

        for pattern in Self.trailingLocationPatterns + Self.leadingLocationPatterns {
            cleaned = cleaned.replacingOccurrences(
                of: pattern,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }

        return cleaned.trimmingCharacters(
            in: CharacterSet.whitespacesAndNewlines.union(
                CharacterSet(charactersIn: #",.;:!?'"„“#"#)
            )
        )
    }

    func activityType(in prompt: String) -> ActivityType {
        let normalized = prompt.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "de_DE")
        )

        if ["fahrrad", "radfahrt", "radtour", "radroute", "bike", "biking", "cycling"].contains(where: normalized.contains) {
            return .biking
        }
        if ["trailrun", "trail run", "running", "joggen"].contains(where: normalized.contains)
            || matchesWord(
                normalized,
                // The verb "laufen" usually means walking in everyday German, so
                // only the noun and running compounds name a run.
                #"lauf|laufrunde\w*|laufstrecke\w*|lauftour\w*|dauerlauf|waldlauf|gelandelauf"#
            )
        {
            return .trailRunning
        }
        return .hiking
    }

    func preferredDistanceKilometers(in prompt: String) -> Double? {
        if let rangeValue = firstDistanceRange(in: prompt) {
            return rangeValue
        }

        return firstDouble(
            in: prompt,
            pattern: #"(?:ca\.?|circa|ungefähr|ungefaehr|about|around)?\s*(\d+(?:[,.]\d+)?)\s*(?:km|kilometer)\b"#
        )
    }

    func preferredDurationHours(in prompt: String) -> Double? {
        if let minutes = firstDouble(
            in: prompt,
            pattern: #"(?:about|around|ca\.?|circa|ungefähr|ungefaehr)?\s*(\d+(?:[,.]\d+)?)\s*(?:minutes?|minuten?|mins?)\b"#
        ) {
            return minutes / 60
        }

        return firstDouble(
            in: prompt,
            pattern: #"(\d+(?:[,.]\d+)?)\s*(?:h|std\.?|stunden?|hours?|hrs?)\b"#
        )
    }

    private func difficulty(in prompt: String) -> RouteDifficulty? {
        let normalized = normalized(prompt)

        // Negated effort wording asks for the opposite of the word it contains.
        if matchesWord(
            normalized,
            #"(?:nicht|wenig|not)\s+(?:(?:zu|so|allzu|too|so)\s+)?(?:steil|schwer|anstrengend|anspruchsvoll|steep|hard|tough|difficult)\w*"#
        ) {
            return .easy
        }
        // Whole words only: "schwer" must not match "Schwerin", nor "leicht"
        // "vielleicht".
        if matchesWord(
            normalized,
            #"anspruchsvoll\w*|fordernd\w*|schwer|schwere\w*|steil|steile\w*|sportlich\w*|challenging|hard|tough|sporty"#
        ) {
            return .challenging
        }
        if matchesWord(
            normalized,
            #"leicht\w*|einfache\w*|entspannt\w*|spaziergang\w*|easy|relaxed|gentle"#
        ) {
            return .easy
        }
        if matchesWord(
            normalized,
            #"moderat\w*|mittel|mittlere\w*|mittelschwer\w*|medium"#
        ) {
            return .moderate
        }
        return nil
    }

    private func avoidFeatures(in prompt: String) -> [AvoidFeature] {
        let normalized = normalized(prompt)
        var features: [AvoidFeature] = []

        if ["hauptstraßen", "hauptstrassen", "major roads", "busy roads", "verkehrsreich"].contains(where: normalized.contains) {
            features.append(.majorRoads)
        }
        if ["nicht zu steil", "not too steep", "wenig steil", "avoid steep", "wenig höhenmeter", "wenig hoehenmeter"].contains(where: normalized.contains) {
            features.append(.steepClimbs)
        }
        if ["wenig gleicher strecke", "wenig gleichen weg", "wenig denselben weg", "gleiche strecke zurück", "gleiche strecke zuruck", "avoid backtracking", "little backtracking", "low repeat", "repeated path"].contains(where: normalized.contains) {
            features.append(.repeatedPath)
        }
        return features
    }

    func desiredFeatures(in prompt: String) -> [DesiredFeature] {
        let normalized = normalized(prompt)
        var features: [DesiredFeature] = []

        // Whole-word matching keeps place names out of the wish list:
        // "Schwarzwald" and "Grunewald" are not forest requests, and "Seesen"
        // is not a lake.
        append(.viewpoint, to: &features, when: matchesWord(
            normalized,
            #"aussicht\w*|ausblick\w*|blick|blicke|weitblick\w*|fernblick\w*|panorama\w*|views?|viewpoints?|scenic"#
        ))
        append(.forest, to: &features, when: matchesWord(
            normalized,
            #"wald|waldes|walder|waldern|waldweg\w*|waldpfad\w*|waldig\w*|waldreich\w*|bewaldet\w*|forests?|forested|woods|wooded"#
        ))
        append(.water, to: &features, when: matchesWord(
            normalized,
            #"wasser|wasserfall\w*|bergsee\w*|stausee\w*|bach|bache|fluss|flusse|lakes?|rivers?|streams?|waterfalls?|water"#
        ) || mentionsGermanLake(normalized))
        append(.quiet, to: &features, when: requestsQuiet(normalized))
        append(.sunset, to: &features, when: matchesWord(
            normalized,
            #"sonnenuntergang\w*|abendlicht|sunsets?|golden hour"#
        ))

        return features
    }

    /// Specific kinds of place the prompt asks to visit. The local parser
    /// never promotes one to a hard requirement; that needs the remote
    /// parser's explicit-requirement check.
    func preferredResearchExperiences(in prompt: String) -> [ResearchExperience] {
        let normalized = normalized(prompt)
        var experiences: [ResearchExperience] = []
        if matchesWord(normalized, #"aussichtspunkt\w*|viewpoints?"#) {
            experiences.append(.viewpoint)
        }
        if matchesWord(normalized, #"wasserfall\w*|waterfalls?"#) {
            experiences.append(.waterfall)
        }
        if matchesWord(normalized, #"gipfel\w*|peaks?|summits?"#) {
            experiences.append(.peak)
        }
        if matchesWord(normalized, #"bergsee\w*|stausee\w*|lakes?"#)
            || mentionsGermanLake(normalized)
        {
            experiences.append(.lake)
        }
        if matchesWord(normalized, #"hutten?|berghutte\w*|einkehr\w*|huts?"#) {
            experiences.append(.alpineHut)
        }
        return experiences
    }

    /// German "See" collides with English "see", so it only counts next to a
    /// German article or connector.
    private func mentionsGermanLake(_ normalized: String) -> Bool {
        matchesWord(normalized, #"(?:am|zum|einen|einem|den|ein|mit|und)\s+see|seen"#)
    }

    /// German "ruhig" is also a modal particle ("darf ruhig steil sein"),
    /// which is not a wish for a quiet route.
    private func requestsQuiet(_ normalized: String) -> Bool {
        if matchesWord(normalized, #"einsam\w*|wenig los|quiet|peaceful|ruhige\w*"#) {
            return true
        }
        guard matchesWord(normalized, "ruhig") else { return false }
        return !matchesWord(
            normalized,
            #"(?:darf|durfen|kann|konnen|soll|sollte|gerne|auch)\s+ruhig\s+(?!sein\b|bleiben\b)\w+"#
        )
    }

    /// True when `pattern` matches starting and ending on word boundaries.
    private func matchesWord(_ value: String, _ pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(
            pattern: #"(?<![\p{L}\p{N}])(?:"# + pattern + #")(?![\p{L}\p{N}])"#,
            options: [.caseInsensitive]
        ) else {
            return false
        }
        return regex.firstMatch(
            in: value,
            range: NSRange(value.startIndex..<value.endIndex, in: value)
        ) != nil
    }

    private func append(_ value: DesiredFeature, to features: inout [DesiredFeature], when condition: Bool) {
        guard condition, !features.contains(value) else { return }
        features.append(value)
    }

    private func firstDouble(in prompt: String, pattern: String) -> Double? {
        guard
            let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
            let match = regex.firstMatch(
                in: prompt,
                range: NSRange(prompt.startIndex..<prompt.endIndex, in: prompt)
            ),
            let valueRange = Range(match.range(at: 1), in: prompt)
        else {
            return nil
        }

        return Double(prompt[valueRange].replacingOccurrences(of: ",", with: "."))
    }

    private func firstDistanceRange(in prompt: String) -> Double? {
        guard
            let regex = try? NSRegularExpression(
                pattern: #"(\d+(?:[,.]\d+)?)\s*(?:-|–|—|bis|to)\s*(\d+(?:[,.]\d+)?)\s*(?:km|kilometer)\b"#,
                options: [.caseInsensitive]
            ),
            let match = regex.firstMatch(
                in: prompt,
                range: NSRange(prompt.startIndex..<prompt.endIndex, in: prompt)
            ),
            let lowerRange = Range(match.range(at: 1), in: prompt),
            let upperRange = Range(match.range(at: 2), in: prompt),
            let lower = Double(prompt[lowerRange].replacingOccurrences(of: ",", with: ".")),
            let upper = Double(prompt[upperRange].replacingOccurrences(of: ",", with: "."))
        else {
            return nil
        }

        return (lower + upper) / 2
    }

    private func normalized(_ prompt: String) -> String {
        prompt.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "de_DE")
        )
    }

    private func containsAny(_ value: String, _ needles: [String]) -> Bool {
        needles.contains(where: value.contains)
    }

    private func containsRouteShapeCue(_ value: String) -> Bool {
        containsAny(
            value,
            [
                "rundwanderung", "rundtour", "runde", "loop", "round trip",
                " von ", " nach ", " zum ", " zur ", " bis ",
                " from ", " to ", "→", "->",
                "start:", "ziel:"
            ]
        )
    }
}
