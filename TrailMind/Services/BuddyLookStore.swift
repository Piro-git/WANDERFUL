import Foundation
import Observation

/// Remembers the person's Buddy on this device.
@Observable
final class BuddyLookStore {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    static let storageKey = "wanderful.buddyLook.v1"

    private(set) var look: BuddyLook
    /// False until the person picked a look, so a suggestion may still replace it.
    private(set) var hasChosen: Bool
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.data(forKey: Self.storageKey).flatMap { try? JSONDecoder().decode(BuddyLook.self, from: $0) }
        look = stored ?? .classic
        hasChosen = stored != nil
    }

    func choose(_ look: BuddyLook) {
        self.look = look
        hasChosen = true
        if let data = try? JSONEncoder().encode(look) { defaults.set(data, forKey: Self.storageKey) }
    }
}
