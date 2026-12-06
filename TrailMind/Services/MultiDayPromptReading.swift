import Foundation

/// Reads a multi-day length from what the user typed or said, only when the words name the
/// outing itself: "3 Tage wandern", "3-tägige Wanderung", "Mehrtageswanderung", "3-day hike",
/// "multi-day trek". It mirrors `statedDurationDays` in the backend's `parseIntent.js`; keep both
/// in step.
///
/// It is used only when no remote reading exists (the local fallback parser), and then only ever
/// asks "multi-day tour or day route?": it never switches a request to the multi-day flow by
/// itself. A remote reading is decided by the intent step's `durationDays` alone.
///
/// Deliberately narrow: "in 3 Tagen" / "in 3 days" can name a date, so it never counts; a stated
/// single day ("Tagestour", "day hike", "1 Tag wandern") always wins, while "1 Tag Pause" in a
/// multi-day plan does not; hours, distances and fractions ("1.5 days") never count.
enum MultiDayPromptReading {
    /// Day counts outside this range are not read as a multi-day length.
    static let dayRange = 2...30

    /// The number of days the prompt plainly asks the outing to take, or nil when it does not
    /// ask for more than one day. "Mehrtägige Wanderung" without a number reads as two.
    static func requestedDays(in prompt: String) -> Int? {
        let text = folded(prompt)
        guard !text.isEmpty, !statesSingleDay(folded: text) else { return nil }
        for pattern in countedOutingPatterns {
            guard let token = firstCapture(pattern, in: text) else { continue }
            return dayCount(token).flatMap { dayRange.contains($0) ? $0 : nil }
        }
        guard matches(severalDaysOutingPattern, in: text) else { return nil }
        let plain = firstCapture(plainDayCountPattern, in: text).flatMap(dayCount)
        return plain.flatMap { dayRange.contains($0) ? $0 : nil } ?? dayRange.lowerBound
    }

    /// Whether the prompt states a single-day outing ("Tagestour", "day hike", "1 Tag wandern").
    /// A single-day word negated right before it ("keine Tagestour", "no day hike", "not a day
    /// trip") is no such statement. Mirrors `statesSingleDay` in the backend's `parseIntent.js`.
    static func statesSingleDay(in prompt: String) -> Bool {
        statesSingleDay(folded: folded(prompt))
    }

    private static func statesSingleDay(folded text: String) -> Bool {
        guard let singleDayPattern else { return false }
        let nsText = text as NSString
        return singleDayPattern.matches(in: text, range: NSRange(location: 0, length: nsText.length)).contains { match in
            !matches(singleDayNegationBefore, in: nsText.substring(to: match.range.location))
        }
    }

    /// Whether a remote day count is a whole number of days in range. Checked before any
    /// conversion, so a malformed value such as 1e100 or 2.6 is rejected instead of trapping
    /// or being rounded into a day count.
    static func wholeDays(_ value: Double?) -> Int? {
        guard let value, value.isFinite, value == value.rounded(),
              Double(dayRange.lowerBound) <= value, value <= Double(dayRange.upperBound) else { return nil }
        return Int(value)
    }

    private static let numberWords: [String: Int] = [
        "zwei": 2, "drei": 3, "vier": 4, "funf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9, "zehn": 10,
        "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10
    ]

    private static func dayCount(_ token: String) -> Int? {
        numberWords[token] ?? (token.count <= 2 ? Int(token) : nil)
    }

    /// Lower case, no diacritics, single spaces: "eintägig" and "eintagig" read alike.
    private static func folded(_ prompt: String) -> String {
        prompt
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
            .replacingOccurrences(of: "ß", with: "ss")
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static let dayNumber = #"\d{1,2}|zwei|drei|vier|funf|sechs|sieben|acht|neun|zehn|two|three|four|five|six|seven|eight|nine|ten"#
    // A count stands alone: no letter, digit, decimal mark or fraction slash before it ("1/2 days"),
    // and no decimal or fraction after it.
    private static let dayCountGroup = #"(?<![\p{L}\p{N}.,/])(?<!/\s)("# + dayNumber + #")(?![.,/]\d)(?!\s/\s?\d)"#
    // "2 Tage später", "zwei Tage danach" say when, not how long.
    private static let notALengthAfter = #"(?!\s(?:spater|danach|darauf|zuvor|vorher|fruher|her)(?![\p{L}]))"#
    // "3-day hiking forecast": weather or tickets, not the outing.
    private static let notTheOutingAfter = #"(?![\p{L}])(?![\s-]?(?:forecast|weather|wetter|vorhersage|ticket|pass)(?![\p{L}]))"#
    // Words that make a day count describe something else: the past, a date, a stay.
    private static let contextBefore = #"(?<!\b(?:in|vor|seit|letzten|vergangenen|nachsten|kommenden|next|past|last|within|innerhalb von|innerhalb) )"#
    private static let outingNoun = #"[\p{L}-]*(?:wanderung|tour(?!ist)|trek|hike|hiking|walk|ride|riding|backpacking|bikepacking)\p{L}*"#
    private static let outingVerb = #"(?:wandern|wandere|wandert|trekken|laufen|radeln|biken|pilgern|unterwegs)"#
    private static let englishOutingVerb = #"(?<![\p{L}])(?:hike|hiking|walk|walking|trek|trekking|backpack\p{L}*|bikepack\p{L}*|ride|riding|cycle|cycling|bike|biking)"#
    // Up to four plain words between a count and its verb ("3 Tage von Eisenach nach Blankenstein wandern").
    private static let fillerWords = #"(?:\s(?!und\b|and\b|heute\b|today\b|aber\b|but\b)[\p{L}-]+){0,4}"#

    private static let countedOutingPatterns: [NSRegularExpression?] = [
        // "3-tägige Wanderung", "dreitägige Tour", "3-Tage-Rundtour", "3-day hike"
        regex(contextBefore + dayCountGroup + #"(?:[ -]?tagig\p{L}*|-tages-?|\s?tages-|[ -]tage[ -]|[ -]days?[ -])\s?(?:[\p{L}-]+\s)?"# + outingNoun + notTheOutingAfter),
        // "3 Tage wandern", "drei Tage auf dem Rennsteig wandern"
        regex(contextBefore + dayCountGroup + #"\s?tage"# + notALengthAfter + #"(?:\slang)?"# + fillerWords + #"\s"# + outingVerb + #"(?![\p{L}])"#),
        // "hike for 5 days"
        regex(englishOutingVerb + #"\s(?:for\s)?(?:about\s|around\s|roughly\s)?"# + dayCountGroup + #"\sdays(?!\s+ago)(?![\p{L}])"#),
        // "3 days of hiking"
        regex(contextBefore + dayCountGroup + #"\sdays\sof\s"# + englishOutingVerb)
    ]

    private static let severalDaysOutingPattern = regex(
        #"(?<![\p{L}\p{N}])(?:mehrtagig\p{L}*\s(?:[\p{L}-]+\s)?"# + outingNoun + #"|mehrtages-?"# + outingNoun + "|"
        + #"(?:multi|several|multiple)[ -]?day\s(?:[\p{L}-]+\s)?"# + outingNoun + "|"
        + #"(?:mehrtagig|mehrere\stage)(?:\slang)?"# + fillerWords + #"\s"# + outingVerb + #"(?![\p{L}])|"#
        + #"(?:several|multiple)\sdays\sof\s"# + englishOutingVerb + ")"
    )

    // A plain day count next to the several-days wording: "Mehrtägige Wanderung …, 3 Tage".
    private static let plainDayCountPattern = regex(contextBefore + dayCountGroup + #"\s?(?:tage|days)(?![\p{L}])"#)

    // A stated single day wins. "1 Tag Pause" in a multi-day plan is no single-day outing.
    private static let singleDayPattern = regex(
        #"(?<![\p{L}\p{N}])(?<!\p{N}-)(?:tagestour\p{L}*|tageswanderung\p{L}*|tagesausflug\p{L}*|eintagig\p{L}*|"#
        + #"(?<!(?:\p{N}|two|three|four|five|six|seven|eight|nine|ten|multi|several|multiple)[ -]?)day[ -]?(?:hike|trip|tour|walk)\p{L}*|"#
        + #"(?:1|one|ein|einen)[ -](?:tag|day)[ -]?(?:[\p{L}-]+\s)?"# + outingNoun + "|"
        + #"(?:1|ein|einen)\stag(?:\slang)?\s"# + outingVerb + #"|(?:one|a)\sday\sof\s"# + englishOutingVerb + ")"
    )

    // A single-day word negated right before it: "keine (einfache) Tagestour", "nicht als
    // Tagestour", "no day hike", "not a day trip", "isn't a day hike", "rather than a day hike",
    // "instead of a day trip". At most one word may sit between the negation and the single-day word.
    private static let singleDayNegationBefore = regex(
        #"(?<![\p{L}\p{N}])(?:kein(?:e|en|er|em|es)?|nicht\s(?:als(?:\sein(?:e|en|em)?)?|ein(?:e|en|em)?)|no|"#
        + #"not(?:\san?)?|isn'?t(?:\san?)?|rather\sthan(?:\san?)?|instead\sof(?:\san?)?)(?:\s[\p{L}-]+)?\s$"#
    )

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern)
    }

    private static func matches(_ expression: NSRegularExpression?, in text: String) -> Bool {
        expression?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func firstCapture(_ expression: NSRegularExpression?, in text: String) -> String? {
        guard let match = expression?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}
