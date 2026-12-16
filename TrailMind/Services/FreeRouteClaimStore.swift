import Foundation
import Security

/// Remembers the one route a person may open for free (including Route Guidance).
/// The stored value is only that route's `TrailRoute.id`; it holds no place, prompt or account data.
protocol FreeRouteClaimStoring: AnyObject {
    /// `.success(nil)` means no route has been claimed; a failure means the claim is unknown.
    func loadClaimedRouteID() -> Result<UUID?, FreeRouteClaimStoreError>
    func saveClaimedRouteID(_ routeID: UUID) -> Result<Void, FreeRouteClaimStoreError>
}

enum FreeRouteClaimStoreError: Error, Equatable {
    case keychain(OSStatus)
    case corruptValue
}

/// Device-only Keychain item, so reinstalling the app does not reset the free route.
final class KeychainFreeRouteClaimStore: FreeRouteClaimStoring {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    private let service: String
    private let account = "free-route-claim-v1"

    init(service: String = "com.trailmind.app.route-access") {
        self.service = service
    }

    func loadClaimedRouteID() -> Result<UUID?, FreeRouteClaimStoreError> {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return .success(nil) }
        guard status == errSecSuccess, let data = result as? Data else { return .failure(.keychain(status)) }
        guard let text = String(data: data, encoding: .utf8), let routeID = UUID(uuidString: text) else {
            return .failure(.corruptValue)
        }
        return .success(routeID)
    }

    func saveClaimedRouteID(_ routeID: UUID) -> Result<Void, FreeRouteClaimStoreError> {
        let data = Data(routeID.uuidString.utf8)
        var item = baseQuery
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        // An existing claim is never replaced; the gate then falls back to the paywall.
        return status == errSecSuccess ? .success(()) : .failure(.keychain(status))
    }

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: kCFBooleanFalse as Any]
    }
}

/// Test and preview storage; shared instances model the same Keychain across gate instances.
final class InMemoryFreeRouteClaimStore: FreeRouteClaimStoring {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    var claimedRouteID: UUID?
    var loadFailure: FreeRouteClaimStoreError?
    var saveFailure: FreeRouteClaimStoreError?
    private(set) var saveCount = 0

    init(claimedRouteID: UUID? = nil) {
        self.claimedRouteID = claimedRouteID
    }

    func loadClaimedRouteID() -> Result<UUID?, FreeRouteClaimStoreError> {
        if let loadFailure { return .failure(loadFailure) }
        return .success(claimedRouteID)
    }

    func saveClaimedRouteID(_ routeID: UUID) -> Result<Void, FreeRouteClaimStoreError> {
        if let saveFailure { return .failure(saveFailure) }
        saveCount += 1
        claimedRouteID = routeID
        return .success(())
    }
}
