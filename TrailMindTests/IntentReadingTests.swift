import XCTest
@testable import TrailMind

private struct FixedRemoteIntent: IntentParsingProvider {
    let parserSource: IntentParserSource = .remoteAI
    let intent: AdventureIntent
    func parseIntent(rawPrompt: String) async throws -> AdventureIntent { intent }
}

private actor CallCounter { var calls = 0; func next() -> Int { calls += 1; return calls } }

private struct FlakyRemoteIntent: IntentParsingProvider {
    let parserSource: IntentParserSource = .remoteAI
    let counter: CallCounter
    let intent: AdventureIntent
    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        if await counter.next() == 1 { throw URLError(.networkConnectionLost) }
        return intent
    }
}

@MainActor
final class IntentReadingTests: XCTestCase {
    private let userPrompt = "Ich möchte mit meinem Freund ne Wanderung von illsenburg zum Brocken machen ich möchte in Wasserfall sehen und ne schöne Aussicht haben und so viele Highlights haben wie es geht"

    private func remote(_ prompt: String, routeType: TrailRouteType, start: String?, end: String?) -> AdventureIntent {
        AdventureIntent(rawPrompt: prompt, parserSource: .remoteAI, confidence: 0.8, activityType: .hiking,
                        routeType: routeType, startLocationQuery: start, endLocationQuery: end, regionQuery: nil,
                        targetDistanceKm: nil, targetDurationMinutes: nil, difficulty: nil,
                        desiredFeatures: [.viewpoint, .water], avoidFeatures: [])
    }

    func testWishesAndSentenceFragmentsAreNotPlaces() {
        for wish in ["Wasserfall sehen und ne schöne Aussicht haben und so viele Highlights haben wie es geht",
                     "Ich möchte", "Wasserfall", "Highlights", "the Brocken with waterfalls", "Ilsenburg mit Aussicht",
                     "Wernigerode machen, gerne mit Burg", "eins zwei drei vier fünf sechs sieben"] {
            XCTAssertFalse(LocationQueryPlausibility.isPlausible(wish), wish)
        }
        for place in ["Ilsenburg", "Ilsenburg, Harz", "Brocken", "Bad Lauterberg im Harz", "Zell am See",
                      "Radau-Wasserfall", "Plessenburg", "Halle (Saale)", "Thale, Bodetal"] {
            XCTAssertTrue(LocationQueryPlausibility.isPlausible(place), place)
        }
    }

    func testAMisreadLocationBecomesAQuestionInsteadOfAMapSearch() {
        let misread = AdventureIntent(rawPrompt: userPrompt, parserSource: .localRuleBased, confidence: 1,
            activityType: .hiking, routeType: .loop,
            startLocationQuery: "Wasserfall sehen und ne schöne Aussicht haben und so viele Highlights haben wie es geht",
            endLocationQuery: nil, regionQuery: nil, targetDistanceKm: nil, targetDurationMinutes: nil,
            difficulty: nil, desiredFeatures: [], avoidFeatures: [])
        let result = IntentValidationService().validateResult(misread)
        XCTAssertEqual(result.status, .needsClarification)
        XCTAssertTrue(result.missingFields.contains(.startLocationQuery))
        XCTAssertNil(result.intentForRouting?.startLocationQuery)
    }

    func testTheRuleParserReadsTheReportedPromptAsAJourney() throws {
        let parsed = try RoutePromptParser().parse(userPrompt)
        XCTAssertEqual(parsed.routeType, .pointToPoint)
        XCTAssertEqual(parsed.startLocationQuery, "illsenburg")
        XCTAssertEqual(parsed.endLocationQuery, "Brocken")
    }

    func testTheRuleParserStopsPlaceNamesWhereTheSentenceGoesOn() throws {
        let parser = RoutePromptParser()
        let cases: [(String, TrailRouteType, String, String?)] = [
            ("Ich will heute eine schöne Tour bei Wernigerode machen, gerne mit Burg", .loop, "Wernigerode", nil),
            ("Plan a hike from Ilsenburg to the Brocken with waterfalls", .pointToPoint, "Ilsenburg", "Brocken"),
            ("Tagestour zur Rosstrappe von Thale", .pointToPoint, "Thale", "Rosstrappe"),
            ("Wanderung von Wernigerode nach Ilsenburg über die Plessenburg", .pointToPoint, "Wernigerode", "Ilsenburg"),
            ("Ich will von Ilsenburg auf den Brocken wandern", .pointToPoint, "Ilsenburg", "Brocken"),
            ("Mit dem Hund 10 km um Thale, Bodetal", .loop, "Thale, Bodetal", nil),
            ("Ich möchte in Ilsenburg wandern und Wasserfälle sehen", .loop, "Ilsenburg", nil),
            ("Ich will mit meiner Freundin von Bad Harzburg zum Brocken und dabei viele Highlights sehen", .pointToPoint, "Bad Harzburg", "Brocken"),
            ("2 Tage von Ilsenburg nach Thale mit Übernachtung", .pointToPoint, "Ilsenburg", "Thale"),
            ("Schöne Wanderung mit Kindern in der Nähe von Goslar", .loop, "Goslar", nil),
            ("15 km Rundwanderung um Schierke", .loop, "Schierke", nil),
            ("Ilsenburg nach Schierke", .pointToPoint, "Ilsenburg", "Schierke"),
        ]
        for (prompt, routeType, start, end) in cases {
            let parsed = try parser.parse(prompt)
            XCTAssertEqual(parsed.routeType, routeType, prompt)
            XCTAssertEqual(parsed.startLocationQuery, start, prompt)
            XCTAssertEqual(parsed.endLocationQuery, end, prompt)
        }
    }

    func testTheAIReadingWinsAndTheRuleParserFillsOnlyAPlausibleGap() async throws {
        // The AI found the start but no destination; the rule parser may add "Brocken" only.
        let provider = RemoteWithLocalFallbackIntentParsingProvider(
            remoteProvider: FixedRemoteIntent(intent: remote(userPrompt, routeType: .pointToPoint, start: "Ilsenburg, Harz", end: nil))
        )
        let intent = try await provider.parseIntent(rawPrompt: userPrompt)
        XCTAssertEqual(intent.parserSource, .remoteAI)
        XCTAssertEqual(intent.startLocationQuery, "Ilsenburg, Harz")
        XCTAssertEqual(intent.endLocationQuery, "Brocken")
        XCTAssertEqual(intent.desiredFeatures, [.viewpoint, .water], "Everything else stays the AI's.")

        // A gap the rule parser can only fill with a sentence fragment stays a question.
        let noStart = "Ich möchte zum Brocken wandern"
        let asked = try await RemoteWithLocalFallbackIntentParsingProvider(
            remoteProvider: FixedRemoteIntent(intent: remote(noStart, routeType: .pointToPoint, start: nil, end: "Brocken"))
        ).parseIntent(rawPrompt: noStart)
        XCTAssertNil(asked.startLocationQuery)
        XCTAssertEqual(IntentValidationService().validateResult(asked).missingFields, [.startLocationQuery])
    }

    func testOneDroppedConnectionIsRetriedBeforeFallingBack() async throws {
        let counter = CallCounter()
        let provider = RemoteWithLocalFallbackIntentParsingProvider(
            remoteProvider: FlakyRemoteIntent(counter: counter, intent: remote("x", routeType: .loop, start: "Ilsenburg", end: nil))
        )
        let intent = try await provider.parseIntent(rawPrompt: "x")
        XCTAssertEqual(intent.parserSource, .remoteAI)
        let calls = await counter.calls
        XCTAssertEqual(calls, 2)
    }
}
