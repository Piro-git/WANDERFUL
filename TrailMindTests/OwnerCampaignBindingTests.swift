import Foundation
import XCTest
@testable import TrailMind

final class OwnerCampaignBindingTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func fixture() throws -> (Data, [String: String], String) {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/owner-campaign-binding-offline.json")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let package = try XCTUnwrap(object["package"] as? [String: Any])
        let data = try JSONSerialization.data(withJSONObject: package, options: [.sortedKeys, .withoutEscapingSlashes])
        var metadata = try XCTUnwrap(object["metadata"] as? [String: String])
        metadata["WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256"] = OwnerCampaignBinding.sha256(data)
        return (data, metadata, try XCTUnwrap(object["nodeManifestSHA256"] as? String))
    }
    private func binding() throws -> OwnerCampaignBinding {
        let (data, metadata, _) = try fixture()
        return try OwnerCampaignBinding(package: data, metadata: metadata, now: now)
    }
    private func request(_ path: String = "/api/owner-access/challenge") throws -> URLRequest {
        let binding = try binding()
        var request = URLRequest(url: URL(string: binding.origin + path)!)
        request.httpMethod = "POST"; request.httpBody = Data("{}".utf8)
        return request
    }
    func testManifestAndIntentCanonicalDigestsMatchIndependentNodeFixture() throws {
        let (data, metadata, nodeHash) = try fixture()
        let binding = try OwnerCampaignBinding(package: data, metadata: metadata, now: now)
        XCTAssertEqual(binding.manifestSHA256, nodeHash)
        XCTAssertEqual(binding.stage, "http")
        XCTAssertEqual(binding.nativeCommit, String(repeating: "c", count: 40))
        XCTAssertEqual(binding.prompt, "Plan a 12 km loop from a chosen village.")
    }
    func testPackageTamperingAndMissingPinsStopBeforeTransport() throws {
        let (data, metadata, _) = try fixture()
        XCTAssertThrowsError(try OwnerCampaignBinding(package: data + Data(" ".utf8), metadata: metadata, now: now))
        for key in ["WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256", "WANDERFUL_OWNER_CAMPAIGN_APPROVAL_SHA256", "WANDERFUL_NATIVE_SOURCE_COMMIT"] {
            var copy = metadata; copy[key] = nil
            XCTAssertThrowsError(try OwnerCampaignBinding(package: data, metadata: copy, now: now), key)
        }
    }
    func testNativeIdentityOriginStageAndEpochMustMatchReviewedMetadata() throws {
        let (data, metadata, _) = try fixture()
        for (key, replacement) in [("CFBundleIdentifier", "com.other.app"), ("CFBundleVersion", "2"),
            ("CFBundleShortVersionString", "1.1"), ("TRAILMIND_APP_ENVIRONMENT", "production"),
            ("WANDERFUL_NATIVE_SOURCE_COMMIT", String(repeating: "d", count: 40)),
            ("WANDERFUL_OWNER_ACCESS_ORIGIN", "https://other.example.com"),
            ("WANDERFUL_OWNER_CAMPAIGN_STAGE", "operator"), ("WANDERFUL_OWNER_ACCESS_EXPIRES_AT", "1800000000")] {
            var copy = metadata; copy[key] = replacement
            XCTAssertThrowsError(try OwnerCampaignBinding(package: data, metadata: copy, now: now), key)
        }
    }
    func testExpiredAndOverlongWindowRejectWithoutClockRenewal() throws {
        let (data, metadata, _) = try fixture()
        XCTAssertThrowsError(try OwnerCampaignBinding(package: data, metadata: metadata, now: now.addingTimeInterval(1200)))
        XCTAssertThrowsError(try OwnerCampaignBinding(package: data, metadata: metadata, now: now.addingTimeInterval(-601)))
        let binding = try binding()
        XCTAssertThrowsError(try binding.validateRequest(request(), now: binding.expiresAt))
    }
    func testOnlyExactOriginAndFourPostPathsAllowed() throws {
        let binding = try binding()
        for path in ["/api/owner-access/challenge", "/api/owner-access/route-session", "/api/private-owner/llm-plan-route"] {
            XCTAssertNoThrow(try binding.validateRequest(request(path), now: now))
        }
        for url in [binding.origin + "/api/owner-access/challenge?x=1", binding.origin + "/api/owner-access/challenge#x",
                    "https://other.example.com/api/owner-access/challenge", binding.origin + "/api/llm-plan-route"] {
            var copy = try request(); copy.url = URL(string: url)
            XCTAssertThrowsError(try binding.validateRequest(copy, now: now), url)
        }
        var wrongMethod = try request(); wrongMethod.httpMethod = "GET"
        XCTAssertThrowsError(try binding.validateRequest(wrongMethod, now: now))
    }
    func testIntentIsExactWhilePlanCoordinatesAreLateBound() throws {
        let binding = try binding(), (data, _, _) = try fixture()
        let package = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var intent = try XCTUnwrap(package["intent"] as? [String: Any])
        var request = try request("/api/private-owner/parse-intent")
        request.httpBody = try JSONSerialization.data(withJSONObject: intent)
        XCTAssertNoThrow(try binding.validateRequest(request, now: now))
        intent["prompt"] = "A changed prompt"
        request.httpBody = try JSONSerialization.data(withJSONObject: intent)
        XCTAssertThrowsError(try binding.validateRequest(request, now: now))
        // Generic floating-point canonicalization is deliberately unavailable on Swift.
        XCTAssertThrowsError(try OwnerCampaignBinding.integerCanonicalData(["latitude": 51.865]))
    }
    func testAllFourResponseHeadersOriginAndJSONAreMandatory() throws {
        let binding = try binding(), request = try request()
        let headers = ["Content-Type": "application/json", "X-Wanderful-Campaign-Binding": binding.manifestSHA256,
            "X-Wanderful-Source-Commit": binding.backendCommit, "X-Wanderful-Backend-Tree": binding.backendTree,
            "X-Wanderful-Campaign-Stage": "http"]
        func response(_ headers: [String: String], url: URL? = nil) -> HTTPURLResponse {
            HTTPURLResponse(url: url ?? request.url!, statusCode: 200, httpVersion: nil, headerFields: headers)!
        }
        XCTAssertNoThrow(try binding.validateResponse(response(headers), request: request, now: now))
        for key in headers.keys {
            var wrong = headers; wrong[key] = key == "Content-Type" ? "text/html" : "wrong"
            XCTAssertThrowsError(try binding.validateResponse(response(wrong), request: request, now: now), key)
            wrong[key] = nil
            XCTAssertThrowsError(try binding.validateResponse(response(wrong), request: request, now: now), key)
        }
        XCTAssertThrowsError(try binding.validateResponse(response(headers, url: URL(string: "https://other.example.com/")), request: request, now: now))
    }
    func testUnsafeOriginOrExpandedBudgetCannotBeEnabledByRepinningFileAlone() throws {
        let (data, metadata, _) = try fixture()
        for (field, value) in [("origin", "https://a.ngrok-free.app"), ("limits", "expanded")] {
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            var manifest = try XCTUnwrap(object["manifest"] as? [String: Any]); var copy = metadata
            if field == "origin" {
                manifest["origin"] = value; manifest["deployment"] = ["url": value]
                copy["WANDERFUL_OWNER_ACCESS_ORIGIN"] = value
            } else {
                var limits = try XCTUnwrap(manifest["limits"] as? [String: Any]); limits["google"] = 21; manifest["limits"] = limits
            }
            object["manifest"] = manifest
            let changed = try JSONSerialization.data(withJSONObject: object)
            copy["WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256"] = OwnerCampaignBinding.sha256(changed)
            XCTAssertThrowsError(try OwnerCampaignBinding(package: changed, metadata: copy, now: now))
        }
    }
    private func activation(_ binding: OwnerCampaignBinding, overrides: [String: Any] = [:]) throws -> (Data, [String: String]) {
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var object: [String: Any] = ["schemaVersion": 1, "packageSHA256": binding.manifestFileSHA256,
            "approvalSHA256": binding.approvalSHA256, "expiresAt": formatter.string(from: binding.expiresAt), "executionApproved": true]
        object.merge(overrides) { _, new in new }
        let data = try JSONSerialization.data(withJSONObject: object)
        return (data, ["WANDERFUL_NATIVE_HTTP_PROBE_ENABLED": "true", "WANDERFUL_NATIVE_HTTP_PROBE_PERMIT_SHA256": OwnerCampaignBinding.sha256(data)])
    }
    func testProbeNeedsBothExplicitLaunchAndSignedOptIn() throws {
        let binding = try binding(), (permit, metadata) = try activation(binding)
        XCTAssertNoThrow(try binding.validateHTTPActivation(arguments: ["--wanderful-native-http-probe"], metadata: metadata, permit: permit, now: now))
        XCTAssertThrowsError(try binding.validateHTTPActivation(arguments: [], metadata: metadata, permit: permit, now: now))
        for value in ["", "false", "TRUE"] {
            var copy = metadata; copy["WANDERFUL_NATIVE_HTTP_PROBE_ENABLED"] = value
            XCTAssertThrowsError(try binding.validateHTTPActivation(arguments: ["--wanderful-native-http-probe"], metadata: copy, permit: permit, now: now))
        }
    }
    func testPermitCannotUseOldApprovalPackageExpiryOrFalseExecution() throws {
        let binding = try binding()
        for change: [String: Any] in [["packageSHA256": String(repeating: "0", count: 64)],
            ["approvalSHA256": String(repeating: "0", count: 64)], ["expiresAt": "2020-01-01T00:00:00.000Z"],
            ["executionApproved": false], ["unexpected": true]] {
            let (permit, metadata) = try activation(binding, overrides: change)
            XCTAssertThrowsError(try binding.validateHTTPActivation(arguments: ["--wanderful-native-http-probe"], metadata: metadata, permit: permit, now: now))
        }
    }
    func testPermitPinAndExpiryAreEnforcedEvenWithCorrectLaunch() throws {
        let binding = try binding(), (permit, metadata) = try activation(binding)
        XCTAssertThrowsError(try binding.validateHTTPActivation(arguments: ["--wanderful-native-http-probe"], metadata: metadata, permit: permit + Data(" ".utf8), now: now))
        XCTAssertThrowsError(try binding.validateHTTPActivation(arguments: ["--wanderful-native-http-probe"], metadata: metadata, permit: permit, now: binding.expiresAt))
    }
    func testPhoneBindingCannotRunHTTPProbe() throws {
        let (data, original, _) = try fixture(); var metadata = original
        metadata["WANDERFUL_OWNER_CAMPAIGN_STAGE"] = "phone"
        let binding = try OwnerCampaignBinding(package: data, metadata: metadata, now: now)
        let (permit, flags) = try activation(binding)
        XCTAssertThrowsError(try binding.validateHTTPActivation(arguments: ["--wanderful-native-http-probe"], metadata: flags, permit: permit, now: now))
    }

}
