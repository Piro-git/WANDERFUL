import Foundation
import CryptoKit
import os
import XCTest
@testable import TrailMind

@MainActor
final class DurableResearchTransportTests: XCTestCase {
    private let start = Coordinate(latitude: 57.2, longitude: -4.7)
    private var request: RoutePlanningRequest {
        RoutePlanningRequest(routeType: .loop, startQuery: "Public village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [.viewpoint])
    }
    private func configuration(enabled: String = "true", url: String = "https://planning.example.org/") throws -> WanderfulAppConfiguration {
        try WanderfulAppConfiguration.resolve(infoDictionary: [
            "TRAILMIND_APP_ENVIRONMENT": "staging", "TRAILMIND_APP_ATTEST_ENVIRONMENT": "production",
            "CFBundleIdentifier": "com.trailmind.app.staging", "CFBundleDisplayName": "Wanderful Staging",
            "RESEARCH_GUIDED_PLANNING_ENABLED": enabled, "REMOTE_INTENT_ENABLED": "true",
            "INTENT_BACKEND_BASE_URL": url
        ], signedIdentity: WanderfulLaneIdentityPolicy(environment: .staging,
            bundleIdentifier: "com.trailmind.app.staging", displayName: "Wanderful Staging",
            appAttestEnvironment: .production, backend: .exactHost("planning.example.org"), supabase: .unavailable))
    }
    #if !DEBUG
    func testReleaseRemoteIntentFactoryUsesTheRealParser() {
        XCTAssertTrue(IntentParsingProviderFactory.makeDefaultProvider(remoteIntentEnabled: true) is RemoteAIIntentParsingProvider)
        XCTAssertTrue(IntentParsingProviderFactory.makeDefaultProvider(remoteIntentEnabled: false) is LocalIntentParsingProvider)
    }
    #endif
    func testFactoryAuthorizationMatchesExplicitBuildLane() throws {
        let client = DynamicResearchPlanningClientFactory.make(configuration: try configuration())
        #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
        XCTAssertFalse(client is BackendDynamicResearchPlanningClient)
        XCTAssertThrowsError(try XCTUnwrap(client).validateConfiguration())
        let disabled = try XCTUnwrap(DynamicResearchPlanningClientFactory.make(configuration: try configuration(enabled: "false")))
        XCTAssertThrowsError(try disabled.validateConfiguration())
        #else
        XCTAssertTrue(client is BackendDynamicResearchPlanningClient)
        XCTAssertNoThrow(try client?.validateConfiguration())
        XCTAssertNil(DynamicResearchPlanningClientFactory.make(configuration: try configuration(enabled: "false")))
        #endif
    }
    #if DEBUG && targetEnvironment(simulator)
    func testExplicitLoopbackIsConfinedToDevelopmentLane() throws {
        let values: [String: Any] = [
            "TRAILMIND_APP_ENVIRONMENT": "local", "TRAILMIND_APP_ATTEST_ENVIRONMENT": "development",
            "CFBundleIdentifier": "com.trailmind.app.local", "CFBundleDisplayName": "Wanderful Local",
            "RESEARCH_GUIDED_PLANNING_ENABLED": "true", "REMOTE_INTENT_ENABLED": "true",
            "INSECURE_LOCAL_BACKEND_AUTH_ENABLED": "true", "INTENT_BACKEND_BASE_URL": "http://127.0.0.1:3000/"
        ]
        let local = try WanderfulAppConfiguration.resolve(infoDictionary: values,
            signedIdentity: WanderfulLaneIdentityPolicy(environment: .local,
                bundleIdentifier: "com.trailmind.app.local", displayName: "Wanderful Local",
                appAttestEnvironment: .development, backend: .loopbackOnly, supabase: .unavailable))
        #if WANDERFUL_PRIVATE_RESEARCH_OWNER
        let client = try XCTUnwrap(DynamicResearchPlanningClientFactory.make(configuration: local))
        XCTAssertFalse(client is BackendDynamicResearchPlanningClient)
        XCTAssertThrowsError(try client.validateConfiguration())
        #else
        let client = try XCTUnwrap(DynamicResearchPlanningClientFactory.make(configuration: local) as? BackendDynamicResearchPlanningClient)
        XCTAssertTrue(client.authorizer is LoopbackDevelopmentSessionAuthorizer)
        let remote = try XCTUnwrap(DynamicResearchPlanningClientFactory.make(configuration: configuration()) as? BackendDynamicResearchPlanningClient)
        XCTAssertFalse(remote.authorizer is LoopbackDevelopmentSessionAuthorizer)
        #endif
    }
    #endif
    func testMissingInvalidOrMalformedConfigurationIsExplicit() throws {
        for configuration in [nil, try configuration(url: ""), try configuration(url: "https://wrong.example.org/"), try configuration(enabled: "yes")] {
            let client = try XCTUnwrap(DynamicResearchPlanningClientFactory.make(configuration: configuration))
            XCTAssertThrowsError(try client.validateConfiguration()) { error in
                XCTAssertTrue(error is DynamicResearchConfigurationFailure)
                XCTAssertTrue(PlannerViewModel.userMessage(for: error).contains("configured"))
            }
        }
    }
    func testExpiredSessionRenewsExactlyOnceAndAdoptsValidatedRoute() async throws {
        let opener = ResearchSessionOpener()
        let authorizer = RouteSessionService(opener: opener)
        let data = try successfulFixture()
        ResearchTransportProtocol.reset([.http(401, error("route_session_expired")), .http(200, data)])
        let result = try await client(authorizer).plan(prompt: "Public village loop", request: request,
            start: start, end: nil, context: .unspecified, language: .german)
        XCTAssertTrue(result.suggestion.route.isVerifiedRoutedResult)
        XCTAssertEqual(result.suggestion.route.dynamicResearchStops.count, 3)
        let count = await opener.count
        XCTAssertEqual(count, 2)
        let sent = ResearchTransportProtocol.sent()
        XCTAssertEqual(sent.count, 2)
        let firstBody = try XCTUnwrap(sent[0].httpBody)
        let retryBody = try XCTUnwrap(sent[1].httpBody)
        XCTAssertEqual(firstBody, retryBody)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: firstBody) as? [String: Any])
        XCTAssertEqual(body["locale"] as? String, "de")
        #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
        XCTAssertEqual(sent[0].url?.absoluteString, "https://planning.example.org/api/private-owner/llm-plan-route")
        #else
        XCTAssertEqual(sent[0].url?.absoluteString, "https://planning.example.org/api/llm-plan-route")
        #endif
        XCTAssertNotEqual(sent[0].value(forHTTPHeaderField: "Authorization"), sent[1].value(forHTTPHeaderField: "Authorization"))
        XCTAssertNotEqual(sent[0].value(forHTTPHeaderField: "X-TrailMind-Request-ID"), sent[1].value(forHTTPHeaderField: "X-TrailMind-Request-ID"))
    }
    func testDenialReplayRateLimitOutageAndRepeatedExpiryDoNotLoop() async throws {
        for (status, code, expected) in [(403,"denied",OutdoorAdventurePlanningClientFailure.authorizationFailed),
            (401,"route_session_invalid",.authorizationFailed),(429,"rate_limited",.rateLimited),
            (409,"request_replayed",.rejected),(503,"feature_unavailable",.unavailable),(504,"timed_out",.timedOut)] {
            let opener = ResearchSessionOpener()
            ResearchTransportProtocol.reset([.http(status,error(code))])
            do { _ = try await client(RouteSessionService(opener: opener)).plan(prompt: "Village loop",
                request: request, start: start, end: nil, context: .unspecified); XCTFail("Unexpected success") }
            catch { XCTAssertEqual(error as? OutdoorAdventurePlanningClientFailure, expected) }
            XCTAssertEqual(ResearchTransportProtocol.sent().count,1)
        }
        ResearchTransportProtocol.reset([.http(401,error("route_session_expired")),.http(401,error("route_session_expired"))])
        do { _ = try await client(RouteSessionService(opener: ResearchSessionOpener())).plan(prompt: "Village loop",
            request: request,start: start,end: nil,context: .unspecified); XCTFail("Unexpected success") }
        catch { XCTAssertEqual(error as? OutdoorAdventurePlanningClientFailure,.authorizationFailed) }
        XCTAssertEqual(ResearchTransportProtocol.sent().count,2)
    }
    func testTransportCancellationAndNetworkFailureStayTyped() async throws {
        for code in [URLError.Code.cancelled,.notConnectedToInternet] {
            ResearchTransportProtocol.reset([.failure(code)])
            do { _ = try await client(RouteSessionService(opener: ResearchSessionOpener())).plan(prompt: "Village loop",
                request: request,start: start,end: nil,context: .unspecified); XCTFail("Unexpected success") }
            catch {
                if code == .cancelled { XCTAssertTrue(error is CancellationError) }
                else { XCTAssertEqual(error as? OutdoorAdventurePlanningClientFailure,.unavailable) }
            }
            XCTAssertEqual(ResearchTransportProtocol.sent().count,1)
        }
    }

    func testResearchFailuresShowTheLocalizedBackendMessage() async throws {
        for (status, code, language, message) in [
            (422, "research_no_acceptable_route", AppLanguage.german,
             "Die geprüften Rundrouten konnten die gewünschten Stopps auf dem Wegenetz für diese Aktivität nicht erreichen. Versuche andere Stopps oder einen anderen Startpunkt."),
            (503, "research_unavailable", .english,
             "Map sources could not check nearby highlights for this loop. Try again or name a mapped stop.")
        ] {
            let data = try JSONSerialization.data(withJSONObject: ["error": ["code": code, "message": message]])
            ResearchTransportProtocol.reset([.http(status, data)])
            do {
                _ = try await client(RouteSessionService(opener: ResearchSessionOpener())).plan(prompt: "Village loop",
                    request: request, start: start, end: nil, context: .unspecified, language: language)
                XCTFail("Expected a research failure")
            } catch {
                XCTAssertEqual(PlannerViewModel.userMessage(for: error), message)
                XCTAssertEqual(PlannerViewModel.recoveryKind(for: error, stage: .routing), .routing)
            }
            XCTAssertEqual(ResearchTransportProtocol.sent().count, 1)
        }
    }

    func testResearchFailuresWithoutAMessageAndOtherErrorsUseExistingCopy() async throws {
        let cases: [(Int, String, String?, OutdoorAdventurePlanningClientFailure)] = [
            (422, "research_no_acceptable_route", nil, .noAcceptableRoute),
            (503, "research_unavailable", nil, .unavailable),
            (503, "research_unavailable", " ", .unavailable),
            (422, "unsupported", "Unrelated server text", .rejected),
            (503, "feature_unavailable", "Unrelated server text", .unavailable)
        ]
        for (status, code, message, fallback) in cases {
            var failure = ["code": code]
            failure["message"] = message
            let data = try JSONSerialization.data(withJSONObject: ["error": failure])
            ResearchTransportProtocol.reset([.http(status, data)])
            do {
                _ = try await client(RouteSessionService(opener: ResearchSessionOpener())).plan(prompt: "Village loop",
                    request: request, start: start, end: nil, context: .unspecified)
                XCTFail("Expected a research failure")
            } catch {
                XCTAssertEqual(error as? OutdoorAdventurePlanningClientFailure, fallback)
                XCTAssertEqual(PlannerViewModel.userMessage(for: error), PlannerViewModel.userMessage(for: fallback))
            }
            XCTAssertEqual(ResearchTransportProtocol.sent().count, 1)
        }
    }

    func testPackingSuggestionsBlockAuthorizationAndDeliveryAfterRevocation() async throws {
        let input = PreparationInput(routeID: UUID(), isHiking: true, distanceKM: 10, durationHours: 3)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ResearchTransportProtocol.self]
        for initiallyAllowed in [false, true] {
            let authorizer = RevokingPlanningAuthorizer(revokeOnAuthorization: true)
            authorizer.allowed.withLock { $0 = initiallyAllowed }
            let client = PreparationPersonalizationClient(
                baseURL: URL(string: "https://planning.example.org/"), session: URLSession(configuration: config),
                authorizer: authorizer, allowsOnlinePlanning: { authorizer.allowed.withLock { $0 } })
            ResearchTransportProtocol.reset([])
            do {
                _ = try await client.suggestions(input: input, stay: .day)
                XCTFail("No suggestion request should leave after revocation")
            } catch is CancellationError {}
            let count = await authorizer.count
            XCTAssertEqual(count, initiallyAllowed ? 1 : 0)
            XCTAssertTrue(ResearchTransportProtocol.sent().isEmpty)
        }
    }

    func testPackingSuggestionsSendOnlyTripStyleDistanceDurationAndProtocolFields() async throws {
        let input = PreparationInput(routeID: UUID(), isHiking: true, distanceKM: 10, durationHours: 3)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ResearchTransportProtocol.self]
        let client = PreparationPersonalizationClient(
            baseURL: URL(string: "https://planning.example.org/"), session: URLSession(configuration: config),
            authorizer: RouteSessionService(opener: ResearchSessionOpener()), allowsOnlinePlanning: { true })
        let response = PreparationEnrichment(version: 1, stay: .day, distanceKM: 10, durationHours: 3,
                                             additions: [.spareSocks], checks: [.footwear])
        ResearchTransportProtocol.reset([.http(200, try JSONEncoder().encode(response))])
        let result = try await client.suggestions(input: input, stay: .day)
        XCTAssertEqual(result, response)
        let requests = ResearchTransportProtocol.sent()
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.url?.path, "/api/preparation")
        let body = try XCTUnwrap(request.httpBody)
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(Set(parsed.keys), ["version", "stay", "distanceKM", "durationHours", "additions", "checks"])
        let outbound = try JSONDecoder().decode(PreparationEnrichment.self, from: body)
        XCTAssertTrue(outbound.matches(input: input, stay: .day))
        XCTAssertTrue(outbound.additions.isEmpty && outbound.checks.isEmpty)
    }

    func testSavedRouteRecheckStopsBeforeAuthorizationWhenPermissionIsOff() async throws {
        let route = try BackendDynamicResearchPlanningClient.validate(successfulFixture(), request: request,
            start: start, end: nil, context: .unspecified).suggestion.route
        let opener = ResearchSessionOpener()
        ResearchTransportProtocol.reset([])
        do {
            _ = try await client(RouteSessionService(opener: opener), allowsReportCheck: { false })
                .recheck(route: route, plannedStartAt: nil)
            XCTFail("Checking a saved route requires permission")
        } catch is CancellationError {}
        let count = await opener.count
        XCTAssertEqual(count, 0)
        XCTAssertTrue(ResearchTransportProtocol.sent().isEmpty)
    }

    func testSavedRouteRecheckStopsWhenPermissionChangesDuringAuthorizationOrBeforeRetry() async throws {
        let route = try BackendDynamicResearchPlanningClient.validate(successfulFixture(), request: request,
            start: start, end: nil, context: .unspecified).suggestion.route
        for revokeOnAuthorization in [true, false] {
            let authorizer = RevokingPlanningAuthorizer(revokeOnAuthorization: revokeOnAuthorization)
            ResearchTransportProtocol.reset([.http(401, error("route_session_expired"))])
            do {
                _ = try await client(authorizer, allowsReportCheck: { authorizer.allowed.withLock { $0 } })
                    .recheck(route: route, plannedStartAt: nil)
                XCTFail("A revoked check must stop even when a session can be renewed")
            } catch is CancellationError {}
            let count = await authorizer.count
            XCTAssertEqual(count, 1)
            XCTAssertEqual(ResearchTransportProtocol.sent().count, revokeOnAuthorization ? 0 : 1)
        }
    }

    func testPublicReportRequestDoesNotSendStopNamesOrSourceLinks() throws {
        let route = try BackendDynamicResearchPlanningClient.validate(successfulFixture(), request: request,
            start: start, end: nil, context: .unspecified).suggestion.route
        for includeDetails in [false, true] {
            let body = try BackendDynamicResearchPlanningClient.reportRequestBody(route: route, geometryJSON: "[]",
                plannedStartAt: nil, includesPlaceDetails: includeDetails)
            let fields = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: Any])
            let required = ["schemaVersion", "geometryJSON", "plannedStartAt"]
            XCTAssertEqual(Set(fields.keys), Set(required + (includeDetails ? ["locationName", "routePlaces"] : [])))
            XCTAssertTrue(fields["plannedStartAt"] is NSNull)
        }
    }

    func testSavedRouteRecheckBindsExactGeometryAndPlannedDate() async throws {
        let route = try BackendDynamicResearchPlanningClient.validate(successfulFixture(), request: request,
            start: start, end: nil, context: .unspecified).suggestion.route
        let originalPath = route.path
        let date = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970) + 3600)
        let geometry = try JSONSerialization.data(withJSONObject: route.path.map { [$0.longitude, $0.latitude] })
        let digest = SHA256.hash(data: geometry).map { String(format: "%02x", $0) }.joined()
        let formatter = ISO8601DateFormatter()
        var conditions = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(RoutePlanningEvidenceTests.conditions())) as? [String: Any])
        conditions["checkedAt"] = formatter.string(from: .now)
        conditions["expiresAt"] = formatter.string(from: Date.now.addingTimeInterval(3500))
        conditions["visitTime"] = formatter.string(from: date)
        let payload: [String: Any] = ["schemaVersion": 4, "state": "checked", "geometryDigest": digest, "localConditions": conditions]
        ResearchTransportProtocol.reset([.http(200, try JSONSerialization.data(withJSONObject: payload))])
        let result = try await client(RouteSessionService(opener: ResearchSessionOpener())).recheck(route: route, plannedStartAt: date)
        XCTAssertEqual(PlanningEvidenceDate.parse(result.visitTime), date)
        XCTAssertEqual(route.path, originalPath)
        XCTAssertEqual(ResearchTransportProtocol.sent().count, 1)
        var wrong = payload; wrong["geometryDigest"] = String(repeating: "0", count: 64)
        ResearchTransportProtocol.reset([.http(200, try JSONSerialization.data(withJSONObject: wrong))])
        do {
            _ = try await client(RouteSessionService(opener: ResearchSessionOpener())).recheck(route: route, plannedStartAt: date)
            XCTFail("Unrelated geometry must not adopt a condition check")
        } catch {
            XCTAssertEqual(error as? OutdoorAdventurePlanningClientFailure, .invalidResponse)
        }
        XCTAssertEqual(route.path, originalPath)
    }

    private func client(_ authorizer: any RouteSessionAuthorizing,
                        allowsReportCheck: @escaping @Sendable () -> Bool = { true }) -> BackendDynamicResearchPlanningClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ResearchTransportProtocol.self]
        return BackendDynamicResearchPlanningClient(baseURL: URL(string:"https://planning.example.org/")!,
            session: URLSession(configuration: config), authorizer: authorizer, allowsReportCheck: allowsReportCheck)
    }
    private func error(_ code: String) -> Data { Data("{\"error\":{\"code\":\"\(code)\"}}".utf8) }
    private func successfulFixture() throws -> Data {
        // Offline geometry and grounding fixtures; refreshed timestamps are synthetic.
        let folder = URL(fileURLWithPath:#filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
        var body = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf:folder.appendingPathComponent("dynamic-research-offline.json"))) as? [String:Any])
        var route = try XCTUnwrap(body["route"] as? [String:Any])
        var places = try XCTUnwrap(route["places"] as? [[String:Any]])
        let dates = ISO8601DateFormatter();dates.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        for index in places.indices {
            var source = try XCTUnwrap(places[index]["source"] as? [String:Any])
            source["snapshotAt"] = dates.string(from:.now);source["retrievedAt"] = dates.string(from:.now)
            places[index]["source"] = source
        }
        route["places"] = places
        route["qualityReview"] = ["schemaVersion": 1, "decision": "complete", "summary": "This measured route connects the selected stops.", "remainingWishes": ["Current access remains unverified."], "evidenceIds": []]
        let web = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf:folder.appendingPathComponent("dynamic-web-unicode.json"))) as? [[String:Any]])
        route["webResearch"] = web[0];body["route"] = route
        return try JSONSerialization.data(withJSONObject:body)
    }
}
private actor RevokingPlanningAuthorizer: RouteSessionAuthorizing {
    nonisolated let allowed = OSAllocatedUnfairLock(initialState: true)
    private let revokeOnAuthorization: Bool
    private(set) var count = 0

    init(revokeOnAuthorization: Bool) { self.revokeOnAuthorization = revokeOnAuthorization }

    func authorization(cost: Int) async throws -> RouteSessionAuthorization {
        count += 1
        if revokeOnAuthorization { allowed.withLock { $0 = false } }
        return RouteSessionAuthorization(token: "offline-report-session", requestID: UUID())
    }

    func invalidate(token: String) async {
        allowed.withLock { $0 = false }
    }
}

private actor ResearchSessionOpener: RouteSessionOpening {
    var count = 0
    func openRouteSession() async throws -> RouteSession {
        count += 1
        return RouteSession(token:"offline-session-\(count)",expiresAt:.now.addingTimeInterval(600),remainingCost:24)
    }
}
private final class ResearchTransportProtocol: URLProtocol, @unchecked Sendable {
    enum Reply { case http(Int,Data); case failure(URLError.Code) }
    private static let lock = NSLock()
    private nonisolated(unsafe) static var replies: [Reply] = []
    private nonisolated(unsafe) static var requests: [URLRequest] = []
    static func reset(_ values: [Reply]) { lock.lock();defer { lock.unlock() };replies=values;requests=[] }
    static func sent() -> [URLRequest] { lock.lock();defer { lock.unlock() };return requests }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    // URLSession can expose an encoded body as a stream to URLProtocol.
    // Capture the actual bytes so the retry assertion cannot compare two nils.
    private func capturedRequest() throws -> URLRequest {
        var captured = request
        guard captured.httpBody == nil, let stream = captured.httpBodyStream else { return captured }
        stream.open()
        defer { stream.close() }
        let capacity = 4096
        var buffer = [UInt8](repeating: 0, count: capacity)
        var body = Data()
        while true {
            let count = stream.read(&buffer, maxLength: capacity)
            guard count >= 0 else { throw stream.streamError ?? URLError(.cannotDecodeRawData) }
            if count == 0 { break }
            guard body.count + count <= 600_000 else { throw URLError(.dataLengthExceedsMaximum) }
            body.append(contentsOf: buffer.prefix(count))
        }
        captured.httpBody = body
        return captured
    }
    override func startLoading() {
        let captured: URLRequest
        do { captured = try capturedRequest() }
        catch { client?.urlProtocol(self, didFailWithError: error); return }
        Self.lock.lock();Self.requests.append(captured)
        let reply = Self.replies.isEmpty ? Reply.http(500,Data()) : Self.replies.removeFirst()
        Self.lock.unlock()
        switch reply {
        case let .failure(code): client?.urlProtocol(self,didFailWithError:URLError(code))
        case let .http(status,data):
            client?.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:status,httpVersion:nil,headerFields:["Content-Type":"application/json"])!,cacheStoragePolicy:.notAllowed)
            client?.urlProtocol(self,didLoad:data);client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}
