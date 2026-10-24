#if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
import Foundation
import CryptoKit
import Security
import XCTest
@testable import TrailMind

@MainActor
final class OwnerCampaignRuntimeTests: XCTestCase {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
    private struct Fixture {
        let runtime: OwnerCampaignRuntime
        let directory: URL
        let binding: OwnerCampaignBinding
        let metadata: [String: String]
        let intent: Data
        let permit: Data
    }
    private func fixture(arguments: [String] = ["--wanderful-native-http-probe"], allowed: Bool = true) throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/owner-campaign-binding-offline.json")
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let packageObject = try XCTUnwrap(raw["package"] as? [String: Any])
        let package = try JSONSerialization.data(withJSONObject: packageObject, options: [.sortedKeys, .withoutEscapingSlashes])
        var metadata = try XCTUnwrap(raw["metadata"] as? [String: String])
        metadata["WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256"] = OwnerCampaignBinding.sha256(package)
        let binding = try OwnerCampaignBinding(package: package, metadata: metadata, now: fixedNow)
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let permit = try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "packageSHA256": binding.manifestFileSHA256,
            "approvalSHA256": binding.approvalSHA256, "expiresAt": formatter.string(from: binding.expiresAt), "executionApproved": true])
        metadata["WANDERFUL_NATIVE_HTTP_PROBE_ENABLED"] = "true"
        metadata["WANDERFUL_NATIVE_HTTP_PROBE_PERMIT_SHA256"] = OwnerCampaignBinding.sha256(permit)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("OwnerCampaignFixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        try package.write(to: directory.appendingPathComponent("package.json"))
        try permit.write(to: directory.appendingPathComponent("http-permit.json"))
        let now = fixedNow
        let runtime = OwnerCampaignRuntime(metadata: metadata, directory: directory, arguments: arguments,
            researchConfigurationAllowed: allowed, now: { now })
        return Fixture(runtime: runtime, directory: directory, binding: binding, metadata: metadata,
            intent: try JSONSerialization.data(withJSONObject: packageObject["intent"]!), permit: permit)
    }
    private func request(_ fixture: Fixture, path: String, body: Data = Data("{}".utf8)) -> URLRequest {
        var request = URLRequest(url: URL(string: fixture.binding.origin + path)!)
        request.httpMethod = "POST"; request.httpBody = body
        request.setValue("TrailMindRouteSession NEVER_STORE_AUTH", forHTTPHeaderField: "Authorization")
        return request
    }
    private func response(_ fixture: Fixture, request: URLRequest, stage: String = "http", statusCode: Int = 200) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: nil, headerFields: [
            "Content-Type": "application/json", "X-Wanderful-Campaign-Binding": fixture.binding.manifestSHA256,
            "X-Wanderful-Source-Commit": fixture.binding.backendCommit, "X-Wanderful-Backend-Tree": fixture.binding.backendTree,
            "X-Wanderful-Campaign-Stage": stage])!
    }
    private func acceptIntent(_ fixture: Fixture) async throws {
        let request = request(fixture, path: "/api/private-owner/parse-intent", body: fixture.intent)
        try await fixture.runtime.beforeSend(request)
        let data = try JSONSerialization.data(withJSONObject: ["campaignIntentReceipt": ["schemaVersion": 1,
            "stage": "http", "intentResultSHA256": String(repeating: "5", count: 64)]])
        try await fixture.runtime.afterResponse(request, response: response(fixture, request: request), data: data)
    }
    private func planReceipt(unknown: Bool = false) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["campaignReceipt": ["schemaVersion": 1, "stage": "http", "pass": true,
            "unknown": unknown, "httpStatus": 200, "elapsedMs": 10, "planSHA256": String(repeating: "6", count: 64),
            "acceptance": ["sourceAndGeometryValidated": true, "hasLicensedPlacePhoto": true, "remoteIntent": true,
                           "planWithinNativeDeadline": true, "photoReachabilityVerified": true]]])
    }
    private func failureReceipt(_ fixture: Fixture) async throws -> [String: Any] {
        let accepted = try await fixture.runtime.finish(outcome: "failed", observation: nil)
        XCTAssertFalse(accepted)
        let file = fixture.directory.appendingPathComponent(fixture.binding.campaignID + "-http/native-result.json")
        let data = try Data(contentsOf: file)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("NEVER_STORE"))
        let receipt = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(receipt["phoneVisualAcceptance"] as? Bool, false)
        XCTAssertEqual(receipt["savePackingAcceptance"] as? Bool, false)
        return receipt
    }

    func testTransportFailureReceiptContainsOnlyClosedCategoryAndNumericCode() async throws {
        for (code, category) in [(URLError.Code.timedOut, "transport_timeout"), (.networkConnectionLost, "other")] {
            let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
            _ = try await f.runtime.claimHTTPPermit()
            let req = request(f, path: "/api/private-owner/parse-intent", body: f.intent)
            try await f.runtime.beforeSend(req)
            let error = URLError(code, userInfo: [NSLocalizedDescriptionKey: "NEVER_STORE_ERROR_TEXT",
                NSURLErrorFailingURLStringErrorKey: "https://fixture.invalid/?token=NEVER_STORE_QUERY"])
            await f.runtime.recordIntentFailure(.intentError(error))
            let receipt = try await failureReceipt(f)
            XCTAssertEqual(receipt["failureCategory"] as? String, category)
            XCTAssertEqual(receipt["failureOperation"] as? String, "intent")
            XCTAssertEqual(receipt["urlErrorCode"] as? Int, code.rawValue)
            XCTAssertTrue(receipt["httpStatus"] is NSNull)
            XCTAssertTrue(receipt["issuedIntentSHA256"] is NSNull)
        }
    }

    func testResponseBindingFailureKeepsSpecificCategoryThroughClientCatch() async throws {
        let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
        _ = try await f.runtime.claimHTTPPermit()
        let req = request(f, path: "/api/private-owner/parse-intent", body: f.intent)
        try await f.runtime.beforeSend(req)
        do {
            try await f.runtime.afterResponse(req, response: response(f, request: req, stage: "phone"),
                data: Data(#"{"private":"NEVER_STORE_RESPONSE"}"#.utf8))
            XCTFail("Wrong binding accepted")
        } catch {
            await f.runtime.recordIntentFailure(.intentError(error))
        }
        let receipt = try await failureReceipt(f)
        XCTAssertEqual(receipt["failureCategory"] as? String, "response_binding")
        XCTAssertEqual(receipt["failureOperation"] as? String, "intent")
        XCTAssertEqual(receipt["httpStatus"] as? Int, 200)
        XCTAssertTrue(receipt["urlErrorCode"] is NSNull)
    }

    func testIntentReceiptGuardHasClosedDiagnosticWithoutPersistingResponse() async throws {
        for mutation in ["missing", "schema", "stage", "hash"] {
            let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
            _ = try await f.runtime.claimHTTPPermit()
            let req = request(f, path: "/api/private-owner/parse-intent", body: f.intent)
            try await f.runtime.beforeSend(req)
            var value: [String: Any] = ["schemaVersion": 1, "stage": "http", "intentResultSHA256": String(repeating: "5", count: 64)]
            if mutation == "schema" { value["schemaVersion"] = 99 }
            if mutation == "stage" { value["stage"] = "phone" }
            if mutation == "hash" { value["intentResultSHA256"] = "NEVER_STORE_HASH_PROSE" }
            let object: [String: Any] = mutation == "missing" ? ["private": "NEVER_STORE_RESPONSE"] : ["campaignIntentReceipt": value]
            do {
                try await f.runtime.afterResponse(req, response: response(f, request: req),
                    data: JSONSerialization.data(withJSONObject: object))
                XCTFail("Invalid receipt accepted: " + mutation)
            } catch { await f.runtime.recordIntentFailure(.intentError(error)) }
            let receipt = try await failureReceipt(f)
            XCTAssertEqual(receipt["failureCategory"] as? String, "intent_receipt", mutation)
            XCTAssertEqual(receipt["httpStatus"] as? Int, 200)
            XCTAssertTrue(receipt["issuedIntentSHA256"] is NSNull)
        }
    }

    func testHTTPErrorAndMalformedJSONRecordOnlyStatusAndClosedCategory() async throws {
        for status in [503, 200] {
            let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
            _ = try await f.runtime.claimHTTPPermit()
            let req = request(f, path: "/api/private-owner/parse-intent", body: f.intent)
            try await f.runtime.beforeSend(req)
            do {
                try await f.runtime.afterResponse(req, response: response(f, request: req, statusCode: status),
                    data: Data("NEVER_STORE_NON_JSON_RESPONSE".utf8))
                XCTAssertEqual(status, 503)
            } catch { XCTAssertEqual(status, 200) }
            let receipt = try await failureReceipt(f)
            XCTAssertEqual(receipt["failureCategory"] as? String, status == 503 ? "http_status" : "other")
            XCTAssertEqual(receipt["httpStatus"] as? Int, status)
        }
    }

    func testPermittedSessionRefreshDoesNotKeepStaleFailureDiagnostic() async throws {
        let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
        _ = try await f.runtime.claimHTTPPermit()
        let req = request(f, path: "/api/private-owner/parse-intent", body: f.intent)
        try await f.runtime.beforeSend(req)
        try await f.runtime.afterResponse(req, response: response(f, request: req, statusCode: 401),
            data: Data(#"{"error":{"code":"route_session_expired"}}"#.utf8))
        // The existing same-body, explicit pre-provider session renewal remains.
        try await acceptIntent(f)
        let receipt = try await failureReceipt(f)
        XCTAssertTrue(receipt["failureCategory"] is NSNull)
        XCTAssertTrue(receipt["failureOperation"] is NSNull)
        XCTAssertTrue(receipt["httpStatus"] is NSNull)
        XCTAssertNotNil(receipt["issuedIntentSHA256"] as? String)
    }

    func testDisabledRuntimeDoesNotWriteDiagnosticFiles() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AbsentOwnerFailure-" + UUID().uuidString)
        let runtime = OwnerCampaignRuntime(metadata: [:], directory: directory, arguments: [])
        await runtime.recordIntentFailure(.intentError(URLError(.timedOut)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testDefaultOffDoesNotReadFilesClaimOrOpenTraffic() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AbsentOwnerCampaign-" + UUID().uuidString)
        let runtime = OwnerCampaignRuntime(metadata: [:], directory: directory, arguments: [])
        try await runtime.validateConfiguration()
        var request = URLRequest(url: URL(string: "https://fixture.example.com/ordinary")!); request.httpMethod = "POST"
        try await runtime.beforeSend(request)
        do { _ = try await runtime.claimHTTPPermit(); XCTFail("Disabled probe claimed") } catch { }
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }
    func testHTTPCannotStartWithoutExplicitLaunchAndResearchConfiguration() async throws {
        for (arguments, allowed) in [([], true), (["--wanderful-native-http-probe"], false)] {
            let f = try fixture(arguments: arguments, allowed: allowed); defer { try? FileManager.default.removeItem(at: f.directory) }
            do { _ = try await f.runtime.claimHTTPPermit(); XCTFail("Closed configuration claimed") } catch { }
            do { try await f.runtime.beforeSend(request(f, path: "/api/owner-access/challenge")); XCTFail("Unclaimed HTTP admitted") } catch { }
            XCTAssertFalse(FileManager.default.fileExists(atPath: f.directory.appendingPathComponent(f.binding.campaignID + ".http.claimed").path))
        }
    }
    func testRouteUIRequiresAnExplicitProbeLaunchArgument() {
        for arguments in [[], ["TrailMind"], ["TrailMind", "--unrelated-option"],
                          ["TrailMind", "--wanderful-native-http-probe-disabled"]] {
            XCTAssertFalse(OwnerNativeHTTPProbeView.shouldWithholdRouteUI(arguments: arguments))
        }
        XCTAssertTrue(OwnerNativeHTTPProbeView.shouldWithholdRouteUI(
            arguments: ["TrailMind", "--wanderful-native-http-probe"]))
    }

    func testNormalLaunchKeepsRouteUIWhileExpiredHTTPCampaignStillBlocksTraffic() async throws {
        let arguments = ["TrailMind"]
        let f = try fixture(arguments: arguments)
        defer { try? FileManager.default.removeItem(at: f.directory) }
        XCTAssertEqual(f.metadata["WANDERFUL_OWNER_CAMPAIGN_STAGE"], "http")
        let expiredAt = f.binding.expiresAt.addingTimeInterval(1)
        let expired = OwnerCampaignRuntime(metadata: f.metadata, directory: f.directory,
            arguments: arguments, researchConfigurationAllowed: true, now: { expiredAt })

        XCTAssertFalse(OwnerNativeHTTPProbeView.shouldWithholdRouteUI(arguments: arguments))
        do { try await expired.validateConfiguration(); XCTFail("Expired campaign admitted") } catch { }
        do { try await expired.beforeSend(request(f, path: "/api/owner-access/challenge"))
            XCTFail("Expired campaign opened traffic") } catch { }
        XCTAssertEqual(try Data(contentsOf: f.directory.appendingPathComponent("http-permit.json")), f.permit)
        XCTAssertFalse(FileManager.default.fileExists(atPath:
            f.directory.appendingPathComponent(f.binding.campaignID + ".http.claimed").path))
    }

    func testDurableClaimSurvivesRelaunchAndReplayedPermit() async throws {
        let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
        _ = try await f.runtime.claimHTTPPermit()
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.directory.appendingPathComponent("http-permit.json").path))
        do { _ = try await f.runtime.claimHTTPPermit(); XCTFail("Second claim accepted") } catch { }
        try f.permit.write(to: f.directory.appendingPathComponent("http-permit.json"))
        let now = fixedNow
        let restarted = OwnerCampaignRuntime(metadata: f.metadata, directory: f.directory,
            arguments: ["--wanderful-native-http-probe"], researchConfigurationAllowed: true, now: { now })
        do { _ = try await restarted.claimHTTPPermit(); XCTFail("Replayed permit erased durable claim") } catch { }
        XCTAssertTrue(FileManager.default.fileExists(atPath: f.directory.appendingPathComponent(f.binding.campaignID + ".http.claimed").path))
    }
    func testWrongExistingIdentityRejectedWithoutAuthentication() async throws {
        let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
        try await f.runtime.validateKey(f.binding.keyID)
        do { try await f.runtime.validateKey("different"); XCTFail("Different key admitted") } catch { }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: f.directory.path).count, 2)
    }
    func testPrivateEvidenceRetainsRealEncodedBodiesButNeverAuthOrResponseProse() async throws {
        let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
        _ = try await f.runtime.claimHTTPPermit()
        let auth = request(f, path: "/api/owner-access/route-session", body: Data(#"{"signature":"NEVER_STORE_SIGNATURE"}"#.utf8))
        try await f.runtime.beforeSend(auth)
        try await f.runtime.afterResponse(auth, response: response(f, request: auth), data: Data(#"{"routeSessionToken":"NEVER_STORE_TOKEN"}"#.utf8))
        try await acceptIntent(f)
        let planning = RoutePlanningRequest(routeType: .loop, startQuery: "chosen village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 12, targetDurationMinutes: nil,
            difficulty: nil, desiredFeatures: [])
        let body = try BackendDynamicResearchPlanningClient.requestBody(prompt: f.binding.prompt, request: planning,
            start: Coordinate(latitude: 51.865, longitude: 10.678), end: nil, context: .unspecified)
        let plan = request(f, path: "/api/private-owner/llm-plan-route", body: body)
        try await f.runtime.beforeSend(plan)
        try await f.runtime.afterResponse(plan, response: response(f, request: plan), data: planReceipt())
        // Synthetic observation tests storage only; it is not physical/native route acceptance.
        let accepted = try await f.runtime.finish(outcome: "routed", observation: .init(verified: true,
            licensedPhotoCount: 1, distanceMeters: 12_000, durationSeconds: 10_000))
        XCTAssertTrue(accepted)
        let evidence = f.directory.appendingPathComponent(f.binding.campaignID + "-http")
        XCTAssertEqual(try Data(contentsOf: evidence.appendingPathComponent("plan-request.json")), body)
        let receipt = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: evidence.appendingPathComponent("native-result.json"))) as? [String: Any])
        XCTAssertEqual(receipt["planRawBodySHA256"] as? String, OwnerCampaignBinding.sha256(body))
        XCTAssertEqual(receipt["canonicalPlanHashRequiresNodeReview"] as? Bool, true)
        XCTAssertEqual(receipt["phoneVisualAcceptance"] as? Bool, false)
        for name in try FileManager.default.contentsOfDirectory(atPath: evidence.path) {
            let path = evidence.appendingPathComponent(name)
            let text = String(decoding: try Data(contentsOf: path), as: UTF8.self)
            XCTAssertFalse(text.contains("NEVER_STORE"), name)
            let attrs = try FileManager.default.attributesOfItem(atPath: path.path)
            XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        }
    }
    func testWrongStageAndUnknownServerOutcomeCannotBecomePositiveReceipt() async throws {
        let f = try fixture(); defer { try? FileManager.default.removeItem(at: f.directory) }
        _ = try await f.runtime.claimHTTPPermit()
        let intent = request(f, path: "/api/private-owner/parse-intent", body: f.intent)
        try await f.runtime.beforeSend(intent)
        do { try await f.runtime.afterResponse(intent, response: response(f, request: intent, stage: "phone"),
            data: Data("{}".utf8)); XCTFail("Wrong stage accepted") } catch { }
        try await acceptIntent(f)
        let plan = request(f, path: "/api/private-owner/llm-plan-route")
        try await f.runtime.beforeSend(plan)
        do { try await f.runtime.afterResponse(plan, response: response(f, request: plan), data: planReceipt(unknown: true)); XCTFail("Unknown accepted") } catch { }
        let accepted = try await f.runtime.finish(outcome: "routed", observation: .init(verified: true,
            licensedPhotoCount: 1, distanceMeters: 12_000, durationSeconds: 10_000))
        XCTAssertFalse(accepted)
    }
    func testExistingKeyOnlySignerNeverCreatesMissingOrUnavailableIdentity() async throws {
        for unavailable in [false, true] {
            let storage = ProbeKeychainFixture(unavailable: unavailable)
            let signer = OwnerAccessKeychainSigner(requiresExistingKey: true, storage: storage)
            do { _ = try await signer.publicKey(); XCTFail("Missing existing identity created") } catch {
                XCTAssertEqual(error as? AppAttestServiceError, .invalidKey)
            }
            XCTAssertEqual(storage.insertCount, 0)
        }
    }
    func testOrdinaryEnrollmentCreatesOnceAndRetainsTheSameIdentity() async throws {
        let storage = ProbeKeychainFixture()
        let signer = OwnerAccessKeychainSigner(storage: storage)
        let first = try await signer.publicKey(), second = try await signer.publicKey()
        XCTAssertEqual(OwnerAccessProof.keyID(for: first), OwnerAccessProof.keyID(for: second))
        XCTAssertEqual(storage.insertCount, 1)
    }
    func testCorruptExistingIdentityNeverRotates() async throws {
        let storage = ProbeKeychainFixture(data: Data([0, 1]))
        let signer = OwnerAccessKeychainSigner(storage: storage)
        do { _ = try await signer.publicKey(); XCTFail("Corrupt key replaced") } catch { }
        XCTAssertEqual(storage.insertCount, 0)
    }
    func testExistingKeychainSignerKeepsIdentityAndSignsWithoutInsertion() async throws {
        let key = P256.Signing.PrivateKey()
        let storage = ProbeKeychainFixture(data: key.rawRepresentation)
        let signer = OwnerAccessKeychainSigner(requiresExistingKey: true, storage: storage)
        let actual = try await signer.publicKey()
        XCTAssertEqual(OwnerAccessProof.keyID(for: actual), OwnerAccessProof.keyID(for: key.publicKey))
        let message = Data("synthetic ordinary-session proof".utf8)
        let signature = try P256.Signing.ECDSASignature(rawRepresentation: await signer.signature(for: message))
        XCTAssertTrue(actual.isValidSignature(signature, for: message))
        XCTAssertEqual(storage.insertCount, 0)
    }
}

private final class ProbeKeychainFixture: OwnerAccessKeychainStoring, @unchecked Sendable {
    private var data: Data?
    private let unavailable: Bool
    private let lock = NSLock()
    private var inserts = 0
    init(data: Data? = nil, unavailable: Bool = false) { self.data = data; self.unavailable = unavailable }
    func load() throws -> Data? {
        if unavailable { throw AppAttestServiceError.invalidKey }
        lock.lock(); defer { lock.unlock() }; return data
    }
    func insert(_ data: Data) -> OSStatus {
        lock.lock(); defer { lock.unlock() }; inserts += 1
        guard self.data == nil else { return errSecDuplicateItem }
        self.data = data
        return errSecSuccess
    }
    var insertCount: Int { lock.lock(); defer { lock.unlock() }; return inserts }
}
#endif
