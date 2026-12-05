import Foundation

/// The personal side of onboarding: how often and with whom someone heads out. It shapes the
/// prepared first-route wish and stays on this iPhone; planning defaults live in
/// `HikingPreferenceProfileV1`.
nonisolated struct TrailPersona: Codable, Equatable, Sendable {
    enum ExperienceLevel: String, Codable, CaseIterable, Identifiable, Sendable {
        case beginner
        case occasional
        case regular
        case veryActive = "very-active"
        var id: String { rawValue }
    }

    enum Companion: String, Codable, CaseIterable, Identifiable, Sendable {
        case solo
        case partner
        case children
        case dog
        case group
        var id: String { rawValue }
    }

    var experience: ExperienceLevel?
    var companions: Set<Companion> = []

    init(experience: ExperienceLevel? = nil, companions: Set<Companion> = []) {
        self.experience = experience
        self.companions = companions
    }

    private enum CodingKeys: String, CodingKey {
        case experience, companions
    }

    /// Earlier versions also stored `goals`, which nothing used; that key is ignored.
    /// Unknown answer values decode as unanswered instead of discarding the persona.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        experience = (try? container.decodeIfPresent(String.self, forKey: .experience))
            .flatMap(ExperienceLevel.init(rawValue:))
        let companionValues = (try? container.decodeIfPresent([String].self, forKey: .companions)) ?? []
        companions = Set(companionValues.compactMap(Companion.init(rawValue:)))
    }
}

/// Keeps the persona in UserDefaults. Nothing in it leaves the device.
nonisolated enum TrailPersonaStore {
    static let key = "wanderful.trailPersona.v1"

    static func load(from defaults: UserDefaults = .standard) -> TrailPersona {
        guard let data = defaults.data(forKey: key),
              let persona = try? JSONDecoder().decode(TrailPersona.self, from: data) else {
            return TrailPersona()
        }
        // Rewrite a persona saved by an earlier version without the retired answers
        // (goals) whenever it is loaded. Nothing reads them, and they never leave the
        // device; a profile reset removes them in any case.
        if let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           stored["goals"] != nil {
            save(persona, to: defaults)
        }
        return persona
    }

    static func save(_ persona: TrailPersona, to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(persona) else { return }
        defaults.set(data, forKey: key)
    }

    static func clear(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}

/// The wish from the last onboarding screen. Home plans it once, then clears it.
struct OnboardingFirstRoute: Equatable, Sendable {
    enum Start: Equatable, Sendable {
        /// Read the device position once, with When In Use permission.
        case nearMe
        case place(String)
    }

    let wish: String
    let start: Start
    let language: AppLanguage

    /// `nil` when the wish is empty or a typed start place is missing.
    init?(wish: String, start: Start, language: AppLanguage) {
        let wish = wish.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wish.isEmpty else { return nil }
        switch start {
        case .nearMe:
            self.start = .nearMe
        case let .place(name):
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            self.start = .place(name)
        }
        self.wish = wish
        self.language = language
    }

    /// The typed place, or the town the device position was named after.
    func prompt(startName: String) -> String {
        Self.prompt(wish: wish, startName: startName, language: language)
    }

    /// The start goes before the first "with …" clause so the parser keeps the place
    /// apart from requested features (the same shape Home's example ideas use).
    static func prompt(wish: String, startName: String, language: AppLanguage) -> String {
        let start = (language == .german ? " ab " : " from ") + startName
        let markers = [", with ", " with ", ", mit ", " mit "]
        let firstFeature = markers
            .compactMap { wish.range(of: $0, options: .caseInsensitive)?.lowerBound }
            .min()
        guard let firstFeature else { return wish + start }
        return String(wish[..<firstFeature]) + start + String(wish[firstFeature...])
    }
}
