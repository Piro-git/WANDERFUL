#if DEBUG
import CryptoKit
import Foundation
import Security

/// Typed storage boundary for deterministic fixture checks; live signing always
/// defaults to the same device-only Keychain service/account as before.
nonisolated protocol OwnerAccessKeychainStoring: Sendable {
    func load() throws -> Data?
    func insert(_ data: Data) -> OSStatus
}

private nonisolated struct OwnerAccessSystemKeychainStore: OwnerAccessKeychainStoring {
    let service: String
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: "owner-access-p256-v1",
         kSecAttrSynchronizable as String: false]
    }
    func load() throws -> Data? {
        var read = query
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(read as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw AppAttestServiceError.invalidKey }
        return data
    }
    func insert(_ data: Data) -> OSStatus {
        var item = query
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        item[kSecValueData as String] = data
        return SecItemAdd(item as CFDictionary, nil)
    }
}

/// Renewal and reinstallation retain the same nonsynchronizing owner identity.
/// Missing/locked/corrupt identities never rotate during an approved campaign.
actor OwnerAccessKeychainSigner: OwnerAccessSigning {
    private let storage: any OwnerAccessKeychainStoring
    private let requiresExistingKey: Bool

    init(service: String = (Bundle.main.bundleIdentifier ?? "com.wanderful.local") + ".owner-access",
         requiresExistingKey: Bool = false, storage: (any OwnerAccessKeychainStoring)? = nil) {
        self.storage = storage ?? OwnerAccessSystemKeychainStore(service: service)
        self.requiresExistingKey = requiresExistingKey
    }
    func publicKey() throws -> P256.Signing.PublicKey { try loadOrCreate().publicKey }
    func signature(for data: Data) throws -> Data { try loadOrCreate().signature(for: data).rawRepresentation }

    private func loadOrCreate() throws -> P256.Signing.PrivateKey {
        if let data = try storage.load() { return try P256.Signing.PrivateKey(rawRepresentation: data) }
        guard !requiresExistingKey else { throw AppAttestServiceError.invalidKey }
        let key = P256.Signing.PrivateKey()
        let inserted = storage.insert(key.rawRepresentation)
        if inserted == errSecDuplicateItem { return try loadOrCreate() }
        guard inserted == errSecSuccess else { throw AppAttestServiceError.invalidKey }
        return key
    }
}
#endif
