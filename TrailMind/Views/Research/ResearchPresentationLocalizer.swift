import Foundation

/// German wording for research presentations. The projector keeps producing
/// English copy (and its tests stay valid); this pass runs afterwards, only for
/// German, and translates fixed sentences through the String Catalog and
/// interpolated sentences through explicit templates. Provider-written names and
/// anything it does not recognise stay unchanged: unknown text is never guessed.
enum ResearchPresentationLocalizer {
  static func localized(
    _ presentation: ResearchRoutePresentation,
    language: AppLanguage
  ) -> ResearchRoutePresentation {
    guard language == .german else { return presentation }
    return ResearchRoutePresentation(
      kind: presentation.kind,
      badge: presentation.badge.map {
        ResearchRouteBadge(title: german($0.title), symbol: $0.symbol)
      },
      cardFacts: presentation.cardFacts.map {
        ResearchRouteCardFact(code: $0.code, title: german($0.title), symbol: $0.symbol)
      },
      fitReasons: presentation.fitReasons.map { reason in
        ResearchFitReason(
          code: reason.code,
          title: german(reason.title),
          detail: reason.detail.map { reason.code == .shorterDuration ? measure($0) : german($0) },
          symbol: reason.symbol
        )
      },
      highlights: presentation.highlights.map {
        ResearchHighlightPresentation(
          id: $0.id,
          title: germanHighlightTitle($0.title),
          categoryLabel: germanCategory($0.categoryLabel) ?? $0.categoryLabel,
          evidenceLabel: german($0.evidenceLabel),
          symbol: $0.symbol,
          isMustHave: $0.isMustHave
        )
      },
      limitations: presentation.limitations.map {
        ResearchLimitationPresentation(
          code: $0.code,
          title: german($0.title),
          symbol: $0.symbol,
          priority: $0.priority
        )
      },
      evidenceSummary: ResearchEvidenceSummary(
        title: german(presentation.evidenceSummary.title),
        detail: german(presentation.evidenceSummary.detail),
        coverageLabel: presentation.evidenceSummary.coverageLabel.map(german),
        symbol: presentation.evidenceSummary.symbol
      )
    )
  }

  static func localized(
    _ presentation: ResearchClarificationPresentation,
    language: AppLanguage
  ) -> ResearchClarificationPresentation {
    guard language == .german else { return presentation }
    return ResearchClarificationPresentation(
      title: german(presentation.title),
      rationale: german(presentation.rationale),
      questions: presentation.questions.map(german)
    )
  }

  static func german(_ value: String) -> String {
    if let fixed = catalogGerman(value) { return fixed }
    for template in templates {
      if let result = template(value) { return result }
    }
    return value
  }

  // MARK: Catalog

  private static let germanBundle: Bundle? = {
    guard let path = Bundle.main.path(forResource: "de", ofType: "lproj") else { return nil }
    return Bundle(path: path)
  }()

  private static func catalogGerman(_ value: String) -> String? {
    guard let germanBundle else { return nil }
    let result = germanBundle.localizedString(forKey: value, value: nil, table: nil)
    return result == value ? nil : result
  }

  // MARK: Templates

  private static let templates: [@MainActor (String) -> String?] = [
    { value in
      middle(value, prefix: "Built around ", suffix: " on-route highlights")
        .map { "Rund um \($0) Highlights auf der Route" }
    },
    { value in
      middle(value, prefix: "Includes ")
        .flatMap(germanCategoryList)
        .map { "Enthält \($0)" }
    },
    { value in
      middle(value, prefix: "Approaches ", suffix: " requested must-have locations")
        .map { "Führt zu \($0) gewünschten Muss-Orten" }
    },
    { value in
      middle(value, prefix: "The route approaches ", suffix: " researched locations")
        .map { "Die Route führt an \($0) recherchierte Orte" }
    },
    { value in
      guard let activity = middle(value, prefix: "Built as a ", suffix: " loop") else { return nil }
      switch activity {
      case "hiking": return "Als Rundwanderung geplant"
      case "biking": return "Als Fahrrad-Rundtour geplant"
      case "trail running": return "Als Trailrun-Runde geplant"
      default: return nil
      }
    },
    { value in
      guard let activity = middle(value, prefix: "Built for ") else { return nil }
      switch activity {
      case "hiking": return "Für Wandern geplant"
      case "biking": return "Für Radfahren geplant"
      case "trail running": return "Für Trailrunning geplant"
      default: return nil
      }
    },
    { value in
      middle(value, suffix: " from your requested distance")
        .map { "\(measure($0)) Abweichung von deiner gewünschten Distanz" }
    },
    { value in
      middle(value, suffix: " from your requested duration")
        .map { "\(measure($0)) Abweichung von deiner gewünschten Dauer" }
    },
    { value in
      guard let both = middle(value, prefix: "Actual ", suffix: "."),
        let range = both.range(of: " versus requested ")
      else { return nil }
      let actual = String(both[..<range.lowerBound])
      let requested = String(both[range.upperBound...])
      return "Tatsächlich \(measure(actual)), gewünscht \(measure(requested))."
    },
    { value in
      middle(value, suffix: " m of verified route ascent.")
        .map { "\($0.replacingOccurrences(of: ",", with: ".")) m geprüfter Anstieg der Route." }
    },
    { value in
      guard let tail = englishApproachTail(value) else { return nil }
      return tail
    },
    { value in
      middle(value, prefix: "Passes near a selected ", suffix: "; the highlight itself is not reached.")
        .map { "Führt nahe an einem ausgewählten Highlight (\(germanCategory($0) ?? $0)) vorbei; das Highlight selbst wird nicht erreicht." }
    },
    { value in
      middle(value, prefix: "Selected ", suffix: " not reached.")
        .map { "Ausgewähltes Highlight (\(germanCategory($0) ?? $0)) wird nicht erreicht." }
    },
    { value in
      middle(value, prefix: "Access point for a selected ", suffix: " is unverified.")
        .map { "Der Zugangspunkt eines ausgewählten Highlights (\(germanCategory($0) ?? $0)) ist nicht bestätigt." }
    },
    { value in
      middle(value, suffix: " requested highlights could not be confirmed on the routed path.")
        .map { "\($0) gewünschte Highlights konnten auf dem berechneten Weg nicht bestätigt werden." }
    },
    { value in
      germanCategoryList(value)
    },
  ]

  /// "Matches your required X experience. <tail>" and its two siblings.
  private static func englishApproachTail(_ value: String) -> String? {
    let tail = " The mapped route approaches this location; current access and visibility are unverified."
    guard value.hasSuffix(tail) else { return nil }
    let head = String(value.dropLast(tail.count))
    let germanTail = " Die Route führt an diesen Ort; aktueller Zugang und Sichtbarkeit sind nicht geprüft."
    if let category = middle(head, prefix: "Matches your required ", suffix: " experience."),
      let word = germanCategory(category) {
      return "Passt zu deinem geforderten Erlebnis: \(word)." + germanTail
    }
    if let category = middle(head, prefix: "Matches your preference for ", suffix: "."),
      let word = germanCategory(category) {
      return "Passt zu deinem Wunsch: \(word)." + germanTail
    }
    if let category = middle(head, prefix: "Recorded as a ", suffix: " in the available place evidence."),
      let word = germanCategory(category) {
      return "In den vorhandenen Ortsdaten als \(word) erfasst." + germanTail
    }
    return nil
  }

  // MARK: Helpers

  private static func middle(
    _ value: String,
    prefix: String = "",
    suffix: String = ""
  ) -> String? {
    guard value.hasPrefix(prefix), value.hasSuffix(suffix),
      value.count > prefix.count + suffix.count
    else { return nil }
    let start = value.index(value.startIndex, offsetBy: prefix.count)
    let end = value.index(value.endIndex, offsetBy: -suffix.count)
    return String(value[start..<end])
  }

  private static let categoryWords: [String: String] = [
    "viewpoint": "Aussichtspunkt",
    "waterfall": "Wasserfall",
    "peak": "Gipfel",
    "lake": "See",
    "alpine hut": "Alpenhütte",
    "wilderness hut": "Wildnishütte",
    "landmark": "Wahrzeichen",
    "highlight": "Highlight",
  ]

  private static func germanCategory(_ value: String) -> String? {
    categoryWords[value]
  }

  private static func germanHighlightTitle(_ value: String) -> String {
    // The projector falls back to the capitalised category when a place has no name.
    categoryWords.first { $0.key.capitalized == value }?.value ?? value
  }

  /// Parses "a", "a and b", "a, b, and c" where every item is a category word.
  private static func germanCategoryList(_ value: String) -> String? {
    let items: [String]
    if value.contains(", ") {
      items = value.replacingOccurrences(of: ", and ", with: ", ").components(separatedBy: ", ")
    } else {
      items = value.components(separatedBy: " and ")
    }
    let words = items.compactMap(germanCategory)
    guard !items.isEmpty, words.count == items.count else { return nil }
    switch words.count {
    case 1: return words[0]
    case 2: return "\(words[0]) und \(words[1])"
    default: return words.dropLast().joined(separator: ", ") + " und " + words.last!
    }
  }

  /// "0.3 km" -> "0,3 km"; "2 hr 30 min" -> "2 Std. 30 min"; "3 days" -> "3 Tage".
  private static func measure(_ value: String) -> String {
    if value.hasSuffix(" km") {
      return value.replacingOccurrences(of: ".", with: ",")
    }
    return value
      .replacingOccurrences(of: " hr", with: " Std.")
      .replacingOccurrences(of: " days", with: " Tage")
  }
}
