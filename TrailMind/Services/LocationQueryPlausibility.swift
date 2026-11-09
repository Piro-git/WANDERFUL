import Foundation

/// A last check before a parsed "place" is sent to the map search or shown in a
/// "Which … did you mean?" question. Wishes ("Wasserfall sehen und ne schöne Aussicht
/// haben"), sentence fragments ("Ich möchte") and bare feature words ("Wasserfall")
/// are not places; dropping them lets the app ask "Where should it start?" instead.
enum LocationQueryPlausibility {
    /// Longer queries are sentences, not place names ("Bad Lauterberg im Harz" has five).
    static let maximumWords = 6

    /// Pronouns, verbs and fillers that never appear in a place name (folded, lowercase).
    private static let sentenceWords: Set<String> = [
        "ich", "mir", "mich", "wir", "uns", "du", "mochte", "mochten", "will", "wollen", "wurde",
        "sehen", "haben", "machen", "mache", "gehen", "wandern", "laufen", "fahren", "gerne", "gern",
        "viele", "moglichst", "wie", "es", "dabei", "und", "mit", "ne", "eine", "einen", "schone", "schonen",
        "highlights", "i", "we", "want", "would", "like", "with", "and", "lots"
    ]

    /// Feature words on their own describe what to see, not where to go.
    private static let featureWords: Set<String> = [
        "wasserfall", "wasserfalle", "aussicht", "aussichten", "natur", "wald", "see", "seen", "berg", "berge",
        "gipfel", "burg", "schloss", "fluss", "bach", "highlight", "highlights", "nahe", "umgebung",
        "waterfall", "waterfalls", "view", "views", "nature", "forest", "lake", "mountain", "mountains"
    ]

    static func isPlausible(_ query: String?) -> Bool {
        guard let query else { return false }
        let words = folded(query)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty, words.count <= maximumWords else { return false }
        if words.contains(where: sentenceWords.contains) { return false }
        if words.allSatisfy(featureWords.contains) { return false }
        return true
    }

    private static func folded(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
    }
}
