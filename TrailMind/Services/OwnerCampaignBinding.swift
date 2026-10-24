#if DEBUG
import CryptoKit
import Foundation
import CoreFoundation

/// Immutable local acceptance binding. Plan-body hashes deliberately use the backend's
/// canonical parsed-JSON algorithm in the offline verifier, never raw Swift JSON bytes.
nonisolated struct OwnerCampaignBinding: Sendable {
    enum Failure: Error { case invalidBinding, expired, invalidResponse, invalidRequest }
    let manifestFileSHA256: String
    let manifestSHA256: String
    let campaignID: String
    let origin: String
    let keyID: String
    let expiresAt: Date
    let stage: String
    let backendCommit: String
    let backendTree: String
    let nativeCommit: String
    let intentSHA256: String
    let prompt: String
    let locale: String
    let approvalSHA256: String

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func isHex(_ value: String, count: Int = 64) -> Bool {
        value.utf8.count == count && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    // Only manifest/intent objects use this helper: their numbers must be safe
    // integers. Arbitrary plan coordinates MUST NOT be hashed with this helper.
    static func integerCanonicalData(_ object: Any) throws -> Data {
        func valid(_ value: Any) -> Bool {
            if value is NSNull || value is String { return true }
            if let number = value as? NSNumber {
                if CFGetTypeID(number) == CFBooleanGetTypeID() { return true }
                let n = number.doubleValue
                return n.isFinite && n.rounded() == n && abs(n) <= 9_007_199_254_740_991
            }
            if let array = value as? [Any] { return array.allSatisfy(valid) }
            if let object = value as? [String: Any] { return object.values.allSatisfy(valid) }
            return false
        }
        guard valid(object) else { throw Failure.invalidBinding }
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    /// Metadata must be independently reviewed and signed into this exact private app.
    /// The file contains {manifest, intent}; no bearer/signature/secret is accepted.
    init(package: Data, metadata: [String: String], now: Date) throws {
        guard package.count <= 32_768,
              let pin = metadata["WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256"], Self.isHex(pin), Self.sha256(package) == pin,
              let stage = metadata["WANDERFUL_OWNER_CAMPAIGN_STAGE"], ["http", "phone"].contains(stage),
              let approval = metadata["WANDERFUL_OWNER_CAMPAIGN_APPROVAL_SHA256"], Self.isHex(approval),
              let envelope = try JSONSerialization.jsonObject(with: package) as? [String: Any],
              Set(envelope.keys) == ["manifest", "intent"],
              let m = envelope["manifest"] as? [String: Any], m["schemaVersion"] as? Int == 2,
              let intent = envelope["intent"] as? [String: Any], Set(intent.keys) == ["prompt", "locale", "userLocationHint"],
              let prompt = intent["prompt"] as? String, !prompt.isEmpty, prompt.utf8.count <= 8_000,
              intent["userLocationHint"] is NSNull,
              let input = m["input"] as? [String: Any], let intentHash = input["intentSHA256"] as? String,
              intentHash == Self.sha256(try Self.integerCanonicalData(intent)),
              input["promptSHA256"] as? String == Self.sha256(Data(prompt.utf8)),
              let constraintHash = input["constraintsSHA256"] as? String, Self.isHex(constraintHash),
              let locale = input["locale"] as? String, ["de", "en"].contains(locale), intent["locale"] as? String == locale,
              let native = m["native"] as? [String: Any],
              let nativeCommit = native["commit"] as? String, Self.isHex(nativeCommit, count: 40),
              nativeCommit == metadata["WANDERFUL_NATIVE_SOURCE_COMMIT"],
              native["bundleId"] as? String == metadata["CFBundleIdentifier"],
              ["com.trailmind.app.local", "com.piroscheibe.wanderful.local"].contains(metadata["CFBundleIdentifier"] ?? ""),
              native["version"] as? String == metadata["CFBundleShortVersionString"],
              native["buildNumber"] as? String == metadata["CFBundleVersion"],
              metadata["TRAILMIND_APP_ENVIRONMENT"] == "local",
              let origin = m["origin"] as? String, origin == metadata["WANDERFUL_OWNER_ACCESS_ORIGIN"],
              let deployment = m["deployment"] as? [String: Any], deployment["url"] as? String == origin,
              let key = m["keyId"] as? String,
              let source = m["source"] as? [String: Any],
              let commit = source["commit"] as? String, Self.isHex(commit, count: 40),
              let tree = source["backendTree"] as? String, Self.isHex(tree, count: 40),
              let proof = source["proofSHA256"] as? String, Self.isHex(proof),
              let rawExpiry = m["expiresAt"] as? String,
              let expiry = Self.date(rawExpiry),
              let clientExpiry = Double(metadata["WANDERFUL_OWNER_ACCESS_EXPIRES_AT"] ?? ""),
              abs(expiry.timeIntervalSince1970 - clientExpiry) < 0.001,
              let id = m["campaignId"] as? String, id.range(of: "^workflow-[a-z0-9-]{8,100}$", options: .regularExpression) != nil,
              let limits = m["limits"] as? [String: Any], limits["google"] as? Int == 20, limits["graphhopper"] as? Int == 6,
              limits["runMs"] as? Int == 180_000, limits["totalMs"] as? Int == 360_000,
              let http = limits["http"] as? [String: Int], http == ["google": 10, "graphhopper": 3],
              let phone = limits["phone"] as? [String: Int], phone == http else { throw Failure.invalidBinding }
        _ = try OwnerAccessProof.clientData(origin: origin, keyID: key,
            challengeID: OwnerAccessProof.base64URL(Data(repeating: 0, count: 24)),
            challenge: Data(repeating: 0, count: 32), nonce: Data(repeating: 0, count: 32))
        guard expiry > now, expiry <= now.addingTimeInterval(1_800) else { throw Failure.expired }
        self.manifestFileSHA256 = pin
        self.manifestSHA256 = try Self.sha256(Self.integerCanonicalData(m))
        self.campaignID = id; self.origin = origin; self.keyID = key; self.expiresAt = expiry; self.stage = stage
        self.backendCommit = commit; self.backendTree = tree; self.nativeCommit = nativeCommit
        self.intentSHA256 = intentHash; self.prompt = prompt; self.locale = locale; self.approvalSHA256 = approval
    }

    func validateHTTPActivation(arguments: [String], metadata: [String: String], permit: Data, now: Date) throws {
        guard stage == "http", now < expiresAt,
              arguments.contains("--wanderful-native-http-probe"),
              metadata["WANDERFUL_NATIVE_HTTP_PROBE_ENABLED"] == "true",
              let pin = metadata["WANDERFUL_NATIVE_HTTP_PROBE_PERMIT_SHA256"], Self.isHex(pin),
              permit.count <= 2_048, Self.sha256(permit) == pin,
              let value = try JSONSerialization.jsonObject(with: permit) as? [String: Any],
              Set(value.keys) == ["schemaVersion", "packageSHA256", "approvalSHA256", "expiresAt", "executionApproved"],
              value["schemaVersion"] as? Int == 1, value["executionApproved"] as? Bool == true,
              value["packageSHA256"] as? String == manifestFileSHA256,
              value["approvalSHA256"] as? String == approvalSHA256,
              let raw = value["expiresAt"] as? String, Self.date(raw) == expiresAt else { throw Failure.invalidBinding }
    }

    func validateRequest(_ request: URLRequest, now: Date) throws {
        guard now < expiresAt else { throw Failure.expired }
        guard let url = request.url, request.httpMethod == "POST",
              ["/api/owner-access/challenge", "/api/owner-access/route-session", "/api/private-owner/parse-intent", "/api/private-owner/llm-plan-route"].contains(url.path),
              url.absoluteString == origin + url.path, let body = request.httpBody, body.count <= 16_384 else { throw Failure.invalidRequest }
        if url.path == "/api/private-owner/parse-intent" {
            guard let object = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  Self.sha256(try Self.integerCanonicalData(object)) == intentSHA256 else { throw Failure.invalidRequest }
        }
    }

    func validateResponse(_ response: HTTPURLResponse, request: URLRequest, now: Date) throws {
        try validateRequest(request, now: now)
        guard response.url == request.url, response.mimeType == "application/json",
              response.value(forHTTPHeaderField: "X-Wanderful-Campaign-Binding") == manifestSHA256,
              response.value(forHTTPHeaderField: "X-Wanderful-Source-Commit") == backendCommit,
              response.value(forHTTPHeaderField: "X-Wanderful-Backend-Tree") == backendTree,
              response.value(forHTTPHeaderField: "X-Wanderful-Campaign-Stage") == stage else { throw Failure.invalidResponse }
    }

    static func date(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }
}
#endif
