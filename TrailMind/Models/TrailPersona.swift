import Foundation

/// The personal side of onboarding: who is hiking and why. Stored on this iPhone only;
/// planning defaults live in `HikingPreferenceProfileV1`.
nonisolated struct TrailPersona: Codable, Equatable, Sendable {
    enum Goal: String, Codable, CaseIterable, Identifiable, Sendable {
        case weekendTours = "weekend-tours"
        case travel
        case family
        case fitness
        case discoverNearby = "discover-nearby"
        var id: String { rawValue }
    }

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

    var avatarID: String?
    var displayName: String?
    var goals: Set<Goal> = []
    var experience: ExperienceLevel?
    var companions: Set<Companion> = []

    static let maximumNameLength = 30

    /// Trims the name to a short single line; an empty name is no name.
    static func cleanedName(_ raw: String) -> String? {
        let line = raw.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? nil : String(line.prefix(maximumNameLength))
    }
}

/// Keeps the persona in UserDefaults; it carries nothing that leaves the device.
nonisolated enum TrailPersonaStore {
    static let key = "wanderful.trailPersona.v1"

    static func load(from defaults: UserDefaults = .standard) -> TrailPersona {
        guard let data = defaults.data(forKey: key),
              let persona = try? JSONDecoder().decode(TrailPersona.self, from: data) else {
            return TrailPersona()
        }
        return persona
    }

    static func save(_ persona: TrailPersona, to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(persona) else { return }
        defaults.set(data, forKey: key)
    }
}
