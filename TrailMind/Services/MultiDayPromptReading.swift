import Foundation

/// Reads a plainly stated multi-day length from what the user typed or said, so a request such
/// as "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage" reaches the multi-day flow instead of a
/// one-day loop. The intent step's `durationDays` is the primary reading; this is the
/// conservative net under it for answers without that field. It mirrors
/// `statedDurationDays` in the backend's `parseIntent.js`.
///
/// Deliberately narrow: "in 3 Tagen" / "in 3 days" can name a date rather than a length, so it
/// never counts here; a stated day trip ("Tagestour", "day hike") always wins; hours and
/// distances never count.
enum MultiDayPromptReading {
    /// Day counts outside this range are not read as a multi-day length.
    static let dayRange = 2...30

    /// The number of days the prompt plainly asks for, or nil when it does not ask for more
    /// than one day. "Mehrtägig" or "multi-day" without a number reads as two, i.e. "at least two".
    static func requestedDays(in prompt: String) -> Int? {
        let folded = prompt
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
        guard !folded.isEmpty, !matches(dayTripPattern, in: folded) else { return nil }
        if let count = firstCapture(countedPattern, in: folded) {
            guard let days = numberWords[count] ?? Int(count), dayRange.contains(days) else { return nil }
            return days
        }
        return matches(severalDaysPattern, in: folded) ? dayRange.lowerBound : nil
    }

    private static let numberWords: [String: Int] = [
        "zwei": 2, "drei": 3, "vier": 4, "funf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9, "zehn": 10,
        "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10
    ]

    private static let dayTripPattern = regex(
        #"(?<![\p{L}\p{N}])(?:tagestour\p{L}*|tageswanderung\p{L}*|tagesausflug\p{L}*|eintagig\p{L}*|"#
        + #"(?<!(?:\p{N}|two|three|four|five|six|seven|eight|nine|ten|multi|several)[ -]?)day[ -]?(?:hike|trip)\p{L}*|"#
        + #"one[ -]day|1[ -]?(?:tag|day))(?![\p{L}\p{N}])"#
    )

    // A number of days that is not a date: "in 3 Tagen", "in den nächsten 3 Tagen", "in 3 days".
    private static let countedPattern = regex(
        #"(?<![\p{L}\p{N}])(?<!\bin )(?<!\bnachsten )(?<!\bkommenden )(?<!\bvor )(?<!\bnext )"#
        + #"(\d{1,2}|zwei|drei|vier|funf|sechs|sieben|acht|neun|zehn|two|three|four|five|six|seven|eight|nine|ten)"#
        + #"[ -]?(?:tage|tagen|tages\p{L}*|tagig\p{L}*|days?)(?![\p{L}\p{N}])"#
    )

    private static let severalDaysPattern = regex(
        #"(?<![\p{L}\p{N}])(?:mehrtagig\p{L}*|mehrtages\p{L}*|mehrere tage\p{L}*|multi[ -]?day\p{L}*|several days|multiple days)(?![\p{L}\p{N}])"#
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
