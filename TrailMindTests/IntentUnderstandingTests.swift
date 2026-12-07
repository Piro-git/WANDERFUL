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

    func testARideKeepsTheNamedBikeAndUnknownOrHikingBikesAreSkipped() async throws {
        let empty = """
            {"summary": null, "mustVisitPlaces": [], "companions": [], "wishes": [],
             "maximumDistanceKm": null, "maximumDurationMinutes": null, "maximumElevationGainMeters": null}
            """
        let ride = try await parse(response: Self.response(activityType: "\"biking\"", understanding: empty,
                                                           extra: ", \"bikeType\": \"gravel\", \"bikeAssist\": true"))
        XCTAssertEqual(ride.understanding?.bikeType, .gravel)
        XCTAssertEqual(ride.understanding?.bikeAssist, true)
        let validated = try XCTUnwrap(IntentValidationService().validateResult(ride).validatedIntent)
        XCTAssertEqual(validated.understanding?.bikeType, .gravel, "The bike survives validation.")
        let context = ResearchLedPlanningContext(intent: validated, distanceFromProfile: false, preferencesFromProfile: false)
        let body = try encodedBody(request: RoutePlanningRequest(validatedIntent: validated),
                                   start: Coordinate(latitude: 51.86, longitude: 10.68), context: context)
        let wireIntent = try XCTUnwrap(body["intent"] as? [String: Any])
        XCTAssertEqual(wireIntent["bikeType"] as? String, "gravel")
        XCTAssertEqual(wireIntent["bikeAssist"] as? Bool, true)
        XCTAssertEqual(body["clientFeatures"] as? [String], ["bike_stop_approach", "stop_free_loop"])

        let unknown = try await parse(response: Self.response(activityType: "\"biking\"", understanding: empty,
                                                              extra: ", \"bikeType\": \"cargo\""))
        XCTAssertNil(unknown.understanding?.bikeType, "A bike type this app does not know is skipped, never guessed.")
        let hike = try await parse(response: Self.response(understanding: empty,
                                                           extra: ", \"bikeType\": \"road\", \"bikeAssist\": false"))
        XCTAssertNil(hike.understanding?.bikeType)
        XCTAssertNil(hike.understanding?.bikeAssist)
    }

    func testAMultiDayReadingCarriesItsDayCountOnlyWhenItIsSeveralDays() async throws {
        let empty = """
            {"summary": null, "mustVisitPlaces": [], "companions": [], "wishes": [],
             "maximumDistanceKm": null, "maximumDurationMinutes": null, "maximumElevationGainMeters": null}
            """
        let trip = try await parse(response: Self.response(understanding: empty, extra: ", \"durationDays\": 3"))
        XCTAssertEqual(trip.understanding?.requestedDays, 3)
        let alone = try await parse(response: Self.response(understanding: nil, extra: ", \"durationDays\": 4"))
        XCTAssertEqual(alone.understanding?.requestedDays, 4, "A day count reaches the planner without an understanding step.")
        // Fractions are never rounded into a day count; huge or malformed numbers must neither
        // trap (Int(1e100) would) nor fail the whole reading.
        for value in ["1", "31", "2.6", "1.5", "1e100", "-1e100", "1e308", "null", "\"drei\"", "[3]"] {
            let intent = try await parse(response: Self.response(understanding: empty, extra: ", \"durationDays\": \(value)"))
            XCTAssertNil(intent.understanding?.requestedDays, value)
        }
        let older = try await parse(response: Self.response(understanding: empty))
        XCTAssertNil(older.understanding?.requestedDays, "A backend without the field reads as no multi-day request.")
    }

    func testTrailEndpointsAreReadOnlyNextToADayCountAndNeverFailTheReading() async throws {
        let empty = """
            {"summary": null, "mustVisitPlaces": [], "companions": [], "wishes": [],
             "maximumDistanceKm": null, "maximumDurationMinutes": null, "maximumElevationGainMeters": null}
            """
        let trip = try await parse(response: Self.response(
            understanding: empty, extra: ", \"durationDays\": 3, \"trailEndpoints\": [\"Rennsteig\"]"))
        XCTAssertEqual(trip.understanding?.trailEndpoints, ["Rennsteig"])
        let withoutDays = try await parse(response: Self.response(
            understanding: empty, extra: ", \"trailEndpoints\": [\"Rennsteig\"]"))
        XCTAssertEqual(withoutDays.understanding?.trailEndpoints, [], "Only a multi-day reading carries them.")
        for value in ["null", "\"Rennsteig\"", "3", "{}", "[3]"] {
            let intent = try await parse(response: Self.response(
                understanding: empty, extra: ", \"durationDays\": 3, \"trailEndpoints\": \(value)"))
            XCTAssertEqual(intent.understanding?.requestedDays, 3, value)
            XCTAssertEqual(intent.understanding?.trailEndpoints, [], value)
        }
    }

    func testAStartSuggestionIsDecodedBoundedAndNeverFailsTheReading() async throws {
        let empty = """
            {"summary": null, "mustVisitPlaces": [], "companions": [], "wishes": [],
             "maximumDistanceKm": null, "maximumDurationMinutes": null, "maximumElevationGainMeters": null}
            """
        let suggestion = """
            , "durationDays": 3, "startSuggestion": {"startLocationQuery": "Stadt Wehlen, Sächsische Schweiz",
              "endLocationQuery": "Bad Schandau, Sächsische Schweiz", "reason": "Über die Bastei."}
            """
        let trip = try await parse(response: Self.response(start: "null", understanding: empty, extra: suggestion))
        XCTAssertEqual(trip.understanding?.startSuggestion, IntentUnderstanding.StartSuggestion(
            start: "Stadt Wehlen, Sächsische Schweiz", end: "Bad Schandau, Sächsische Schweiz", reason: "Über die Bastei."))
        XCTAssertNil(trip.startLocationQuery, "The suggestion is no place the user wrote.")
        XCTAssertNil(trip.understanding?.suggestedStartInUse, "Decoding alone uses nothing.")

        let alone = try await parse(response: Self.response(start: "null", understanding: nil, extra: """
            , "startSuggestion": {"startLocationQuery": "Keswick", "endLocationQuery": "keswick", "reason": null}
            """))
        XCTAssertEqual(alone.understanding?.startSuggestion,
                       IntentUnderstanding.StartSuggestion(start: "Keswick", end: nil, reason: nil),
                       "A suggestion reaches the planner without an understanding step; an end equal to the start is dropped.")

        for value in ["null", "\"Keswick\"", "3", "{}", "[]", "{\"startLocationQuery\": 3}",
                      "{\"startLocationQuery\": \"\"}", "{\"startLocationQuery\": \"\(String(repeating: "x", count: 161))\"}"] {
            let intent = try await parse(response: Self.response(
                start: "null", understanding: empty, extra: ", \"durationDays\": 3, \"startSuggestion\": \(value)"))
            XCTAssertEqual(intent.understanding?.requestedDays, 3, value)
            XCTAssertNil(intent.understanding?.startSuggestion, value)
        }
        let older = try await parse(response: Self.response(understanding: empty))
        XCTAssertNil(older.understanding?.startSuggestion, "A backend without the field suggests nothing.")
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

    func testOnlyARideForwardsTheBikeTheUserNamed() throws {
        let start = Coordinate(latitude: 51.86, longitude: 10.68)
        let request = { (activity: ActivityType) in
            RoutePlanningRequest(routeType: .loop, startQuery: "Ilsenburg", endQuery: nil, activityType: activity,
                                 graphHopperProfile: activity == .biking ? "bike" : "foot", targetDistanceKm: 40,
                                 targetDurationMinutes: nil, difficulty: nil, desiredFeatures: [])
        }
        let understanding = IntentUnderstanding(bikeType: .road, bikeAssist: false)
        let ride = ResearchLedPlanningContext(intent: validated("Rennradrunde ab Ilsenburg", understanding, activityType: .biking),
                                              distanceFromProfile: false, preferencesFromProfile: false)
        let intent = try XCTUnwrap(try encodedBody(request: request(.biking), start: start, context: ride)["intent"] as? [String: Any])
        XCTAssertEqual(intent["bikeType"] as? String, "road")
        XCTAssertEqual(intent["bikeAssist"] as? Bool, false)
        XCTAssertEqual(intent["activityType"] as? String, "biking")

        let walk = try XCTUnwrap(try encodedBody(request: request(.hiking), start: start, context: ride)["intent"] as? [String: Any])
        XCTAssertNil(walk["bikeType"], "The backend rejects bike fields on a walk.")
        XCTAssertNil(walk["bikeAssist"])
        let unstated = try XCTUnwrap(try encodedBody(request: request(.biking), start: start, context: .unspecified)["intent"] as? [String: Any])
        XCTAssertNil(unstated["bikeType"], "Without a stated bike the backend reads the prompt.")
        XCTAssertNil(unstated["bikeAssist"])
    }

    // MARK: - Helpers

    private func encodedBody(request: RoutePlanningRequest, start: Coordinate,
                      context: ResearchLedPlanningContext) throws -> [String: Any] {
        let data = try BackendDynamicResearchPlanningClient.requestBody(prompt: prompt, request: request,
            start: start, end: nil, context: context)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func validated(_ rawPrompt: String, _ understanding: IntentUnderstanding?,
                           activityType: ActivityType = .hiking) -> ValidatedAdventureIntent {
        ValidatedAdventureIntent(intent: AdventureIntent(
            rawPrompt: rawPrompt, parserSource: .remoteAI, confidence: 0.9, activityType: activityType, routeType: .loop,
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
        end: String = "null", understanding: String?, extra: String = ""
    ) -> Data {
        Data("""
            {
              "activityType": \(activityType), "routeType": \(routeType),
              "startLocationQuery": \(start), "endLocationQuery": \(end), "regionQuery": null,
              "targetDistanceKm": 20, "targetDurationMinutes": null, "difficulty": null,
              "desiredFeatures": ["water"], "avoidFeatures": [], "transportMode": "walking",
              "rawPrompt": "Rundtour", "parserSource": "remoteAI", "confidence": 0.9\(extra)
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
