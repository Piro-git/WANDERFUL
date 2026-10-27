import Foundation

/// Owner phone-test builds only: remembers which app-side check rejected the last
/// researched route, so the fallback notice can name it. Stores a fixed stage
/// label, never route, place or prompt data. A no-op in every other build.
nonisolated enum OwnerPhoneTestDiagnostics {
    #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
    private static let lock = NSLock()
    nonisolated(unsafe) private static var lastStage: String?
    #endif

    static func recordResearchRejection(stage: String) {
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        lock.withLock { lastStage = stage }
        #endif
    }

    /// Returns and clears the recorded stage.
    static func takeResearchRejection() -> String? {
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        lock.withLock {
            defer { lastStage = nil }
            return lastStage
        }
        #else
        nil
        #endif
    }
}
