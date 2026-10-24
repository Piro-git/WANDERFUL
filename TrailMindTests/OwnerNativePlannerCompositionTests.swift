#if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
import Foundation
import XCTest
@testable import TrailMind

private actor ProbeRequestRecorder {
    var requests: [URLRequest] = []
    func append(_ request: URLRequest) { requests.append(request) }
}
private nonisolated struct ProbeFixtureAuthorizer: RouteSessionAuthorizing {
    func authorization(cost: Int) async throws -> RouteSessionAuthorization {
        .init(token: "offline-fixture-session", requestID: UUID())
    }
    func invalidate(token: String) async { }
}
@MainActor private final class ProbeFixtureGeocoder: GeocodingService {
    private(set) var queries: [String] = []
    func geocodeLocation(_ query: String, near preferredCoordinate: Coordinate?) async throws -> Coordinate {
        queries.append(query)
        return Coordinate(latitude: 57.2, longitude: -4.7)
    }
}
@MainActor private final class ProbeForbiddenLegacyRouter: RoutingCoordinating {
    private(set) var calls = 0
    func routeSuggestions(for intent: RouteIntent) async throws -> RoutingResult {
        calls += 1; throw GraphHopperError.noRouteFound
    }
}

@MainActor
final class OwnerNativePlannerCompositionTests: XCTestCase {
    private let prompt = "Plan a 6 km hiking loop from An independently chosen village."
    private func freshPlanningFixture() throws -> Data {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let now = formatter.string(from: .now), future = formatter.string(from: .now.addingTimeInterval(3600))
        func refresh(_ value: Any, key: String = "") -> Any {
            if let object = value as? [String: Any] { return object.reduce(into: [String: Any]()) { result, entry in result[entry.key] = refresh(entry.value, key: entry.key) } }
            if let values = value as? [Any] { return values.map { refresh($0) } }
            if let string = value as? String, string.range(of: "^2026-[0-9]{2}-[0-9]{2}T", options: .regularExpression) != nil { return key == "expiresAt" || key == "validUntil" ? future : now }
            return value
        }
        var object = try XCTUnwrap(refresh(JSONSerialization.jsonObject(with: Data(contentsOf: url))) as? [String: Any])
        var route = try XCTUnwrap(object["route"] as? [String: Any])
        var places = try XCTUnwrap(route["places"] as? [[String: Any]])
        let source = try XCTUnwrap(places[0]["source"] as? [String: Any])
        // Deliberately synthetic metadata, never downloaded or counted as real media acceptance.
        places[0]["commonsFile"] = "Offline_fixture.jpg"
        places[0]["photo"] = ["url": "https://upload.wikimedia.org/wikipedia/commons/a/ab/Offline_fixture.jpg",
            "sourceURL": "https://commons.wikimedia.org/wiki/File:Offline_fixture.jpg", "license": "CC BY-SA 4.0",
            "licenseURL": "https://creativecommons.org/licenses/by-sa/4.0/", "credit": "Offline fixture author",
            "placeSourceURL": source["url"]!]
        route["places"] = places; object["route"] = route
        return try JSONSerialization.data(withJSONObject: object)
    }
    private func remoteIntent() throws -> Data {
        try JSONSerialization.data(withJSONObject: ["activityType": "hiking", "routeType": "loop",
            "startLocationQuery": "An independently chosen village", "endLocationQuery": NSNull(), "regionQuery": NSNull(),
            "targetDistanceKm": 6, "targetDurationMinutes": NSNull(), "difficulty": "moderate", "desiredFeatures": [],
            "avoidFeatures": [], "transportMode": "walking", "rawPrompt": prompt, "parserSource": "remoteAI", "confidence": 0.95])
    }
    func testNormalRemoteClientGeocoderPlannerAndDecoderComposeWithoutLiveConfiguration() async throws {
        XCTAssertFalse(OwnerCampaignRuntime.isConfigured(), "Offline app must not carry an activated package pin")
        let origin = URL(string: "https://native-fixture.example.com")!
        let data = try remoteIntent(), recorder = ProbeRequestRecorder()
        let remote = RemoteAIIntentParsingProvider(baseURL: origin, authorizer: ProbeFixtureAuthorizer(), dataLoader: { request in
            await recorder.append(request)
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
        })
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration); defer { session.invalidateAndCancel() }
        URLProtocolStub.reset(responses: [.init(statusCode: 200, data: try freshPlanningFixture())])
        let client = BackendDynamicResearchPlanningClient(baseURL: origin, session: session, authorizer: ProbeFixtureAuthorizer())
        let geocoder = ProbeFixtureGeocoder(), legacy = ProbeForbiddenLegacyRouter()
        let planner = PlannerViewModel(intentParsingProvider: remote, geocodingService: geocoder,
            routingCoordinator: legacy, dynamicResearchClient: client, researchFeatureAvailable: { true })
        planner.startPlanning(prompt: prompt); await planner.generate()
        XCTAssertEqual(planner.suggestions.count, 1, planner.errorMessage ?? "No decoded route")
        let route = try XCTUnwrap(planner.suggestions.first?.route)
        XCTAssertTrue(route.isVerifiedRoutedResult)
        XCTAssertEqual(route.path.first?.latitude, 57.2)
        XCTAssertGreaterThan(route.distanceKilometers, 6)
        XCTAssertNotNil(route.dynamicWebResearch)
        XCTAssertNotNil(route.dynamicResearchStops.first?.photo)
        XCTAssertEqual(route.dynamicResearchStops.first?.photo?.credit, "Offline fixture author")
        XCTAssertEqual(geocoder.queries, ["An independently chosen village"])
        XCTAssertEqual(legacy.calls, 0)
        let intentRequests = await recorder.requests
        XCTAssertEqual(intentRequests.count, 1)
        XCTAssertEqual(intentRequests.first?.url?.path, "/api/private-owner/parse-intent")
        XCTAssertEqual(intentRequests.first?.httpShouldHandleCookies, false)
        let bodies = URLProtocolStub.requestBodies(); XCTAssertEqual(bodies.count, 1)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(bodies.first)) as? [String: Any])
        XCTAssertEqual(body["schemaVersion"] as? Int, 3)
        XCTAssertEqual(body["parserSource"] as? String, "remoteAI")
        XCTAssertEqual(body["prompt"] as? String, prompt)
        XCTAssertEqual((body["anchor"] as? [String: Double])?["latitude"], 57.2)
    }
    func testRemoteFailureCannotBecomeLocalDemoOrLegacyRoute() async throws {
        let origin = URL(string: "https://native-fixture.example.com")!
        let remote = RemoteAIIntentParsingProvider(baseURL: origin, authorizer: ProbeFixtureAuthorizer(), dataLoader: { _ in
            throw URLError(.notConnectedToInternet)
        })
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration); defer { session.invalidateAndCancel() }
        URLProtocolStub.reset(responses: [])
        let geocoder = ProbeFixtureGeocoder(), legacy = ProbeForbiddenLegacyRouter()
        let planner = PlannerViewModel(intentParsingProvider: remote, geocodingService: geocoder,
            routingCoordinator: legacy,
            dynamicResearchClient: BackendDynamicResearchPlanningClient(baseURL: origin, session: session, authorizer: ProbeFixtureAuthorizer()),
            researchFeatureAvailable: { true })
        planner.startPlanning(prompt: prompt); await planner.generate()
        XCTAssertTrue(planner.suggestions.isEmpty)
        XCTAssertNotNil(planner.errorMessage)
        XCTAssertTrue(geocoder.queries.isEmpty)
        XCTAssertEqual(legacy.calls, 0)
        XCTAssertTrue(URLProtocolStub.requestBodies().isEmpty)
    }
}
#endif
