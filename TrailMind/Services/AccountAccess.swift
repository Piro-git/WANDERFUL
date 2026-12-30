import Foundation

@MainActor
final class AccountAccessCache {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    typealias Access = (store: AccountStore, authenticator: AppleAccountAuthenticator)
    private var cachedAccess: Access?

    func access(orCreate make: () -> Access?) -> Access? {
        if let cachedAccess { return cachedAccess }
        guard let access = make() else { return nil }
        cachedAccess = access
        return access
    }
}

/// Deliberately opt-in: a configured research backend alone never enables accounts.
@MainActor enum WanderfulAccountAccess {
    private static let cache = AccountAccessCache()

    static func isEnabled(info: [String: Any]) -> Bool {
        info["WANDERFUL_ACCOUNT_ENABLED"] as? String == "true" &&
            info["WANDERFUL_APPLE_SIGN_IN_ENABLED"] as? String == "true"
    }

    /// Whether this build offers accounts, for screens that describe data handling.
    static var isAvailable: Bool { make() != nil }

    static func make(bundle: Bundle = .main) -> (store: AccountStore, authenticator: AppleAccountAuthenticator)? {
        guard isEnabled(info: bundle.infoDictionary ?? [:]),
              let backend = backend(bundle: bundle) else {
            return nil
        }
        return cache.access(orCreate: {
            AccountStoreFactory.make(capability: .init(enabled: true), backend: backend)
                .map { ($0, AppleAccountAuthenticator()) }
        })
    }

    static func baseURL(bundle: Bundle = .main) -> URL? { backend(bundle: bundle)?.configuredValue?.baseURL }

    private static func backend(bundle: Bundle) -> WanderfulServiceConfiguration<WanderfulBackendConfiguration>? {
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        // The personal phone build is a local lane, whose ordinary backend is loopback only.
        if let owner = OwnerPhoneTestConfiguration.load(bundle: bundle) {
            return .configured(.init(baseURL: owner.baseURL))
        }
        #endif
        return WanderfulAppConfigurationSnapshot.configuration?.backend
    }
}
