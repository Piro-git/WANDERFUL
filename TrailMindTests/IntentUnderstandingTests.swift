import Foundation
import XCTest
@testable import TrailMind

@MainActor
final class IntentUnderstandingTests: XCTestCase {
    private let prompt = "Rundtour von Ilsenburg über die Ilsefälle auf den Brocken mit Hund, max 20 km, gern mit Einkehr"

    #if DEBUG
    func testRemoteUnderstandingIsDecodedBoundedAndSurvivesValidation() async throws {
        let intent = try await parse(response: Self.response(understanding: """
            {
              "summary": "Rundwanderung ab Ilsenburg über die Ilsefälle zum Brocken, höchstens 20 km, mit Hund.",
              "mustVisitPlaces": ["Ilsefälle", "Brocken", "brocken", "A", "B"],
              "companions": ["dog", "cat", "dog"],
              "wishes": ["Einkehr", "\(String(repeating: "x", count: 61))"],
              "maximumDistanceKm": 20,
              "maximumDurationMinutes": 5,
              "maximumElevationGainMeters": null
            }
            """))

        let understanding = try XCTUnwrap(intent.understanding)
        XCTAssertEqual(understanding.summary, "Rundwanderung ab Ilsenburg über die Ilsefälle zum Brocken, höchstens 20 km, mit Hund.")
        XCTAssertEqual(understanding.mustVisitPlaces, ["Ilsefälle", "Brocken", "A"])
        XCTAssertEqual(understanding.companions, [.dog])
        XCTAssertEqual(understanding.wishes, ["Einkehr"])
        XCTAssertEqual(understanding.maximumDistanceKm, 20)
        XCTAssertNil(understanding.maximumDurationMinutes, "Out-of-range limits are dropped.")

        let validated = try XCTUnwrap(IntentValidationService().validateResult(intent).validatedIntent)
        XCTAssertEqual(validated.understanding, understanding)
    }

    func testWishKindsAndNamedTrailsAreDecodedAndUnknownKindsSkipped() async throws {
        let intent = try await parse(response: Self.response(understanding: """
            {
              "summary": null, "mustVisitPlaces": ["Brocken"], "companions": [], "wishes": [],
              "wishKinds": ["waterfall", "scenic", "food", "waterfall"],
              "namedTrails": ["Harzer Hexenstieg", "harzer hexenstieg", "\(String(repeating: "x", count: 81))"],
              "maximumDistanceKm": null, "maximumDurationMinutes": null, "maximumElevationGainMeters": null
            }
            """))
        let understanding = try XCTUnwrap(intent.understanding)
        XCTAssertEqual(understanding.wishKinds, [.waterfall, .food])
        XCTAssertEqual(understanding.namedTrails, ["Harzer Hexenstieg"])
    }

    func testRequiredWishKindsAreDecodedAsSubsetOfWishKinds() async throws {
        let intent = try await parse(response: Self.response(understanding: """
            {
              "summary": null, "mustVisitPlaces": [], "companions": [], "wishes": [],
              "wishKinds": ["waterfall", "food"],
              "requiredWishKinds": ["waterfall", "castle", "scenic", "waterfall"],
              "namedTrails": [],
              "maximumDistanceKm": null, "maximumDurationMinutes": null, "maximumElevationGainMeters": null
            }
            """))
        let understanding = try XCTUnwrap(intent.understanding)
        // A kind that is not wished, or unknown to this app, is never required.
        XCTAssertEqual(understanding.requiredWishKinds, [.waterfall])
    }

    func testOlderBackendWithoutUnderstandingStillDecodes() async throws {
        let intent = try await parse(response: Self.response(understanding: nil))
        XCTAssertNil(intent.understanding)
        XCTAssertEqual(intent.startLocationQuery, "Ilsenburg")
    }

    func testMissingActivityAndShapeAskForThePlaceInsteadOfFailing() async throws {
        let intent = try await parse(response: Self.response(
            activityType: "null", routeType: "null", start: "null", understanding: nil
        ))

        XCTAssertEqual(intent.activityType, .hiking)
        XCTAssertEqual(intent.routeType, .loop)
        XCTAssertEqual(IntentValidationService().validateResult(intent).status, .needsClarification)
    }

    func testAStartAndDestinationWithoutShapeBecomeAOneWayRoute() async throws {
        let intent = try await parse(response: Self.response(routeType: "null", end: "\"Schierke\"", understanding: nil))
        XCTAssertEqual(intent.routeType, .pointToPoint)
    }
    #endif

    func testAIReadLimitsFillOnlyWhatThePromptPatternsMiss() {
        let understanding = IntentUnderstanding(maximumDistanceKm: 18, maximumDurationMinutes: 240, maximumElevationGainMeters: 500)

        let aiOnly = ResearchLedPlanningContext(intent: validated("Höchstens einen halben Tag ab Ilsenburg", understanding),
                                                distanceFromProfile: false, preferencesFromProfile: false)
        XCTAssertEqual(aiOnly.maximumDurationMinutes, 240)
        XCTAssertEqual(aiOnly.maximumDistanceKm, 18)
        XCTAssertEqual(aiOnly.maximumElevationGainMeters, 500)
        XCTAssertEqual(aiOnly.understanding, understanding)

        let explicit = ResearchLedPlanningContext(intent: validated("Runde ab Ilsenburg, maximal 12 km", understanding),
                                                  distanceFromProfile: false, preferencesFromProfile: false)
        XCTAssertEqual(explicit.maximumDistanceKm, 12, "A number matched in the prompt stays authoritative.")

        let withoutAI = ResearchLedPlanningContext(intent: validated("Höchstens einen halben Tag ab Ilsenburg", nil),
                                                   distanceFromProfile: false, preferencesFromProfile: false)
        XCTAssertNil(withoutAI.maximumDurationMinutes)
        XCTAssertNil(withoutAI.understanding)
    }

    func testResearchRequestCarriesUnderstandingOnlyWhenTheIntentStepReturnedIt() throws {
        let request = RoutePlanningRequest(routeType: .loop, startQuery: "Ilsenburg", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 18,
            targetDurationMinutes: nil, difficulty: nil, desiredFeatures: [.water])
        let start = Coordinate(latitude: 51.86, longitude: 10.68)
        let understanding = IntentUnderstanding(summary: "Rundwanderung ab Ilsenburg.", mustVisitPlaces: ["Brocken"],
                                                companions: [.dog, .children], wishes: ["Einkehr"], maximumDistanceKm: 20)

        let context = ResearchLedPlanningContext(intent: validated(prompt, understanding),
                                                 distanceFromProfile: false, preferencesFromProfile: false)
        let body = try encodedBody(request: request, start: start, context: context)
        let restated = try XCTUnwrap(body["understanding"] as? [String: Any])
        XCTAssertEqual(restated["summary"] as? String, "Rundwanderung ab Ilsenburg.")
        XCTAssertEqual(restated["mustVisitPlaces"] as? [String], ["Brocken"])
        XCTAssertEqual(restated["companions"] as? [String], ["dog", "children"])
        XCTAssertEqual(restated["wishes"] as? [String], ["Einkehr"])
        XCTAssertNil(restated["maximumDistanceKm"], "Limits travel in constraints, not twice.")

        let legacy = try encodedBody(request: request, start: start, context: .unspecified)
        XCTAssertNil(legacy["understanding"], "Backends without the intent understanding reject unknown fields.")
    }

    // MARK: - Helpers

    private func encodedBody(request: RoutePlanningRequest, start: Coordinate,
                      context: ResearchLedPlanningContext) throws -> [String: Any] {
        let data = try BackendDynamicResearchPlanningClient.requestBody(prompt: prompt, request: request,
            start: start, end: nil, context: context)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func validated(_ rawPrompt: String, _ understanding: IntentUnderstanding?) -> ValidatedAdventureIntent {
        ValidatedAdventureIntent(intent: AdventureIntent(
            rawPrompt: rawPrompt, parserSource: .remoteAI, confidence: 0.9, activityType: .hiking, routeType: .loop,
            startLocationQuery: "Ilsenburg", endLocationQuery: nil, regionQuery: nil, targetDistanceKm: nil,
            targetDurationMinutes: nil, difficulty: nil, desiredFeatures: [], avoidFeatures: [],
            understanding: understanding
        ))
    }

    #if DEBUG
    private func parse(response: Data) async throws -> AdventureIntent {
        let provider = RemoteAIIntentParsingProvider(
            baseURL: URL(string: "http://127.0.0.1:3000"),
            authorizer: UnderstandingTestAuthorizer(),
            dataLoader: { _ in
                (response, HTTPURLResponse(url: URL(string: "http://127.0.0.1:3000/api/parse-intent")!,
                                           statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        )
        return try await provider.parseIntent(rawPrompt: prompt)
    }
    #endif

    private nonisolated static func response(
        activityType: String = "\"hiking\"", routeType: String = "\"loop\"", start: String = "\"Ilsenburg\"",
        end: String = "null", understanding: String?
    ) -> Data {
        Data("""
            {
              "activityType": \(activityType), "routeType": \(routeType),
              "startLocationQuery": \(start), "endLocationQuery": \(end), "regionQuery": null,
              "targetDistanceKm": 20, "targetDurationMinutes": null, "difficulty": null,
              "desiredFeatures": ["water"], "avoidFeatures": [], "transportMode": "walking",
              "rawPrompt": "Rundtour", "parserSource": "remoteAI", "confidence": 0.9
              \(understanding.map { ", \"understanding\": \($0)" } ?? "")
            }
            """.utf8)
    }
}

private actor UnderstandingTestAuthorizer: RouteSessionAuthorizing {
    func authorization(cost: Int) async throws -> RouteSessionAuthorization {
        RouteSessionAuthorization(token: String(repeating: "A", count: 43),
                                  requestID: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!)
    }

    func invalidate(token: String) async {}
}
