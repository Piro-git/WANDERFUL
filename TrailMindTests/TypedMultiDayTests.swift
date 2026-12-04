import XCTest
@testable import TrailMind

/// A typed or spoken multi-day request takes the multi-day flow the route-type picker offers,
/// instead of becoming a one-day loop (go/no-go prompt #22).
@MainActor
final class TypedMultiDayTests: XCTestCase {
    /// Day hikes that mention days. Each must plan a one-day route exactly as on main.
    /// The same list is pinned in backend/test/multiDayIntent.test.js (DAY_HIKE_PROMPTS).
    static let dayHikePrompts: [(prompt: String, routeType: TrailRouteType)] = [
        ("Wir sind 3 Tage im Harz, plane eine 12 km Runde ab Wernigerode", .loop),
        ("Ich habe 3 Tage Urlaub, heute eine 15 km Runde ab Ilsenburg", .loop),
        ("Seit 3 Tagen im Harz, heute 10 km Runde ab Schierke", .loop),
        ("We're in the Lake District for 4 days, 10 km loop from Ambleside", .loop),
        ("I hiked 3 days ago, today an easy 8 km loop from Boulder", .loop),
        ("Rundwanderung ab Ilsenburg, die letzten 2 Tage war es nass", .loop),
        ("2-Tages-Ticket Bus, 10 km Runde ab Oberstdorf", .loop),
        ("15 km Runde ab Ilsenburg, wie wird das 3-Tage-Wetter?", .loop),
        ("Nach einem zweitägigen Festival eine entspannte 8 km Runde ab Bad Harzburg", .loop),
        ("In about 3 days, a hike from Keswick to Grasmere", .pointToPoint),
        ("1.5 days hiking from Keswick to Grasmere", .pointToPoint),
        ("Wir sind 3 Tage im Harz, plane eine Wanderung von Ilsenburg nach Schierke", .pointToPoint),
        ("Ich habe 3 Tage Urlaub, heute von Ilsenburg zum Brocken", .pointToPoint),
        ("We're in the Lake District for 4 days, hike from Ambleside to Grasmere", .pointToPoint),
        ("Seit 3 Tagen im Harz, von Ilsenburg nach Schierke", .pointToPoint),
        ("Wir haben 1,5 Tage, Wanderung von Ilsenburg nach Schierke", .pointToPoint),
        ("Nach dem 3-Tage-Wetter: von Ilsenburg zum Brocken", .pointToPoint)
    ]

    private func intent(
        _ prompt: String, routeType: TrailRouteType = .loop, start: String? = nil, end: String? = nil,
        duration: Int? = nil, understanding: IntentUnderstanding? = nil,
        parserSource: IntentParserSource = .remoteAI
    ) -> AdventureIntent {
        AdventureIntent(
            rawPrompt: prompt, parserSource: parserSource, confidence: 0.9, activityType: .hiking,
            routeType: routeType, startLocationQuery: start, endLocationQuery: end, regionQuery: nil,
            targetDistanceKm: nil, targetDurationMinutes: duration, difficulty: nil,
            desiredFeatures: [], avoidFeatures: [], understanding: understanding
        )
    }

    // MARK: Reading the words

    func testPlainlyStatedMultiDayLengthsAreRead() {
        let cases: [(String, Int)] = [
            ("Mehrtägige Wanderung auf dem Rennsteig, 3 Tage", 3),
            ("drei Tage im Harz wandern", 3),
            ("3 Tage von Eisenach nach Blankenstein wandern", 3),
            ("Zweitägige Tour ab Oberstdorf", 2),
            ("3-tägige Wanderung von Eisenach nach Blankenstein", 3),
            ("3-Tage-Rundtour ab Oberstdorf", 3),
            ("Mehrtageswanderung von Eisenach nach Blankenstein", 2),
            ("Mehrtägige Wanderung mit 1 Tag Pause von Eisenach nach Blankenstein", 2),
            ("3-day hike on the West Highland Way", 3),
            ("multi-day trek in the Alps", 2),
            ("two-day hike from Keswick", 2),
            ("Hike for 5 days in the Lake District", 5),
            ("multi-day hike in the Dolomites", 2)
        ]
        for (prompt, days) in cases {
            XCTAssertEqual(MultiDayPromptReading.requestedDays(in: prompt), days, prompt)
        }
    }

    func testOneDayHoursDistancesAndDatesAreNotMultiDay() {
        let prompts = [
            "3 hours trail run near Boulder",
            "3 Stunden wandern ab Ilsenburg",
            "15 km Rundwanderung ab Ilsenburg",
            "Tagestour im Harz, 20 km",
            "Tageswanderung, 3 Tage Urlaub im Harz",
            "A day hike near Boulder",
            "1 day hike",
            "Eintägige Tour",
            "In 3 Tagen eine Runde ab Ilsenburg",
            "Wanderung in den nächsten 3 Tagen",
            "Hike in 3 days near Boulder",
            "Wochenendwanderung im Harz",
            "40 days on the trail",
            "Wanderung",
            "eintagige Tour ab Ilsenburg",
            "3 Tagestouren im Harz",
            "1.5-day hike",
            "Über mehrere Tage durch den Schwarzwald",
            "Rennsteig in 3 Tagen wandern"
        ] + Self.dayHikePrompts.map(\.prompt)
        for prompt in prompts {
            XCTAssertNil(MultiDayPromptReading.requestedDays(in: prompt), prompt)
        }
    }

    /// Finding 1: the backend omits `durationDays` for a day hike, and the local words must
    /// never override that remote reading. Each prompt plans exactly as it would on main.
    func testDayHikesThatMentionDaysStayOneDayRoutes() {
        for (prompt, routeType) in Self.dayHikePrompts {
            // The remote reading as the backend sends it: no durationDays.
            let remote = intent(prompt, routeType: routeType, start: "Ilsenburg",
                                end: routeType == .loop ? nil : "Schierke",
                                understanding: IntentUnderstanding(summary: "x"))
            XCTAssertNil(PlannerViewModel.requestedDays(in: remote), prompt)
            XCTAssertEqual(PlannerViewModel.applying(nil, to: remote), remote, prompt)
            // The local fallback when no remote reading exists.
            let local = intent(prompt, routeType: routeType, start: "Ilsenburg", parserSource: .localRuleBased)
            XCTAssertEqual(PlannerViewModel.applying(nil, to: local), local, prompt)
        }
    }

    func testARemoteReadingDecidesAloneEvenWhenTheWordsSoundMultiDay() {
        let prompt = "3-tägige Wanderung von Eisenach nach Blankenstein"
        let withoutDays = intent(prompt, routeType: .pointToPoint, start: "Eisenach", end: "Blankenstein")
        XCTAssertEqual(PlannerViewModel.applying(nil, to: withoutDays), withoutDays)
        let local = intent(prompt, routeType: .pointToPoint, start: "Eisenach", end: "Blankenstein",
                           parserSource: .localRuleBased)
        XCTAssertEqual(PlannerViewModel.applying(nil, to: local).routeType, .multiDay,
                       "Without a remote reading the narrow local reading still applies.")
    }

    func testTheLocalFallbackParserReadsOnlyTheOutingsOwnLength() async throws {
        let provider = LocalIntentParsingProvider(parserMode: .remoteWithLocalFallback)
        let trip = try await provider.parseIntent(rawPrompt: "3-tägige Wanderung von Eisenach nach Blankenstein")
        XCTAssertEqual(PlannerViewModel.applying(nil, to: trip).routeType, .multiDay)
        for (prompt, _) in Self.dayHikePrompts {
            guard let parsed = try? await provider.parseIntent(rawPrompt: prompt) else { continue }
            XCTAssertNotEqual(PlannerViewModel.applying(nil, to: parsed).routeType, .multiDay, prompt)
        }
    }

    // MARK: Routing into the multi-day flow

    func testGoNoGo22TakesTheMultiDayFlowAndAsksForARealStart() throws {
        // Session 4's reading: a loop starting at "Rennsteig", 432 minutes.
        let parsed = intent(
            "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage", start: "Rennsteig", duration: 432,
            understanding: IntentUnderstanding(namedTrails: ["Rennsteig"], requestedDays: 3)
        )
        let applied = PlannerViewModel.applying(nil, to: parsed)
        XCTAssertEqual(applied.routeType, .multiDay)
        XCTAssertNil(applied.startLocationQuery, "A trail's name is not a start.")
        XCTAssertEqual(applied.preferenceExplicitness.routeShape, .specified)

        let validation = IntentValidationService().validateResult(applied)
        XCTAssertEqual(validation.status, .needsClarification)
        XCTAssertEqual(validation.clarificationQuestion, "Where should the multi-day tour start?")
        XCTAssertEqual(validation.missingFields, [.startLocationQuery, .endLocationQuery])
    }

    func testTheIntentStepsDayCountDecidesWhenTheWordsAreAmbiguous() {
        let prompt = "Rennsteig in 3 Tagen wandern"
        XCTAssertNil(MultiDayPromptReading.requestedDays(in: prompt), "Locally this reads as a date.")
        let withoutDays = intent(prompt, start: "Rennsteig")
        XCTAssertEqual(PlannerViewModel.applying(nil, to: withoutDays), withoutDays)
        let withDays = intent(prompt, start: "Rennsteig", understanding: IntentUnderstanding(requestedDays: 3))
        XCTAssertEqual(PlannerViewModel.applying(nil, to: withDays).routeType, .multiDay)
    }

    func testAMultiDayJourneyWithBothPlacesPlansWithoutAQuestion() throws {
        let parsed = intent(
            "3 Tage von Eisenach nach Blankenstein wandern", routeType: .pointToPoint,
            start: "Eisenach", end: "Blankenstein", duration: 4_320,
            understanding: IntentUnderstanding(requestedDays: 3)
        )
        let applied = PlannerViewModel.applying(nil, to: parsed)
        XCTAssertEqual(applied.routeType, .multiDay)
        XCTAssertEqual(applied.startLocationQuery, "Eisenach")
        XCTAssertEqual(applied.endLocationQuery, "Blankenstein")
        XCTAssertNil(applied.targetDurationMinutes, "Planning accepts at most one day per route.")
        let validated = try XCTUnwrap(IntentValidationService().validateResult(applied).validatedIntent)
        XCTAssertEqual(RoutePlanningRequest(validatedIntent: validated).routeType, .multiDay)
    }

    func testAMultiDayLoopAsksWhereTheTourShouldEnd() {
        let parsed = intent("3-Tage-Rundtour ab Oberstdorf", start: "Oberstdorf",
                            understanding: IntentUnderstanding(requestedDays: 3))
        let applied = PlannerViewModel.applying(nil, to: parsed)
        XCTAssertEqual(applied.routeType, .multiDay)
        XCTAssertEqual(applied.startLocationQuery, "Oberstdorf")
        let validation = IntentValidationService().validateResult(applied)
        XCTAssertEqual(validation.clarificationQuestion, "Where should the multi-day tour end?")
        XCTAssertEqual(validation.missingFields, [.endLocationQuery])
    }

    func testAPickedKindStillWinsOverTypedDays() {
        let parsed = intent("3 Tage im Harz, Rundtour ab Ilsenburg", start: "Ilsenburg")
        XCTAssertEqual(PlannerViewModel.applying(.loop, to: parsed), parsed)
        XCTAssertEqual(PlannerViewModel.applying(.loop, to: parsed, pinnedStartName: "Here").routeType, .loop)
    }

    func testOneDayRequestsAreUnchanged() {
        for prompt in ["15 km Rundwanderung ab Ilsenburg", "3 hours trail run near Boulder", "Tagestour ab Ilsenburg"] {
            let parsed = intent(prompt, start: "Ilsenburg", understanding: IntentUnderstanding(summary: "x"))
            XCTAssertEqual(PlannerViewModel.applying(nil, to: parsed), parsed, prompt)
        }
    }

    func testRouteWishesSurviveTheSwitch() {
        let parsed = AdventureIntent(
            rawPrompt: "3 Tage von Eisenach nach Blankenstein", parserSource: .remoteAI, confidence: 0.9,
            activityType: .hiking, routeType: .pointToPoint, startLocationQuery: "Eisenach",
            endLocationQuery: "Blankenstein", regionQuery: nil, targetDistanceKm: nil, targetDurationMinutes: nil,
            difficulty: nil, desiredFeatures: [.viewpoint], avoidFeatures: [],
            preferredResearchExperiences: [.viewpoint], maximumElevationGainMeters: 900,
            understanding: IntentUnderstanding(requestedDays: 3)
        )
        let applied = PlannerViewModel.applying(nil, to: parsed)
        XCTAssertEqual(applied.preferredResearchExperiences, [.viewpoint])
        XCTAssertEqual(applied.maximumElevationGainMeters, 900)
    }

    func testMultiDayQuestionsAreTranslated() {
        let german = Locale(identifier: "de")
        for key in [IntentClarificationQuestion.multiDayStart, IntentClarificationQuestion.multiDayEnd,
                    IntentClarificationQuestion.multiDaySupportingText, IntentClarificationQuestion.multiDaySameEnd] {
            XCTAssertNotEqual(PlanningLocalizedCopy.string(key, locale: german), key, key)
        }
        XCTAssertEqual(
            PlanningLocalizedCopy.string(IntentClarificationQuestion.multiDaySupportingText, locale: german),
            "Mehrtägige Touren führen vom Start zu einem anderen Ziel. Übernachtungsorte zeigen wir nur, wo sie kartiert sind."
        )
    }

    // MARK: Trip length is no route limit (finding 3)

    private func researchBody(_ prompt: String, start: String = "Eisenach", end: String = "Blankenstein") throws -> [String: Any] {
        let parsed = intent(prompt, routeType: .pointToPoint, start: start, end: end,
                            understanding: IntentUnderstanding(requestedDays: 3))
        let applied = PlannerViewModel.applying(nil, to: parsed)
        let validated = try XCTUnwrap(IntentValidationService().validateResult(applied).validatedIntent)
        let context = ResearchLedPlanningContext(intent: validated, distanceFromProfile: false, preferencesFromProfile: false)
        XCTAssertFalse(context.requiresConstraintClarification, prompt)
        let data = try BackendDynamicResearchPlanningClient.requestBody(
            prompt: prompt, request: RoutePlanningRequest(validatedIntent: validated),
            start: Coordinate(latitude: 50.97, longitude: 10.32), end: Coordinate(latitude: 50.40, longitude: 11.70),
            context: context)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testATripLengthIsNoUnresolvedRouteLimit() throws {
        for prompt in ["Wanderung über drei Tage von Eisenach nach Blankenstein",
                       "Hike over 3 days from Eisenach to Blankenstein",
                       "Höchstens 3 Tage von Eisenach nach Blankenstein wandern",
                       "Von Eisenach nach Blankenstein, mit zwei Übernachtungen"] {
            XCTAssertFalse(ResearchPromptConstraints(prompt: prompt).requiresClarification, prompt)
            let constraints = try XCTUnwrap(try researchBody(prompt)["constraints"] as? [String: Any], prompt)
            XCTAssertTrue(constraints["maximumDistanceKm"] is NSNull, prompt)
            XCTAssertTrue(constraints["maximumDurationMinutes"] is NSNull, prompt)
        }
        // Route limits next to a trip length are still read.
        let both = ResearchPromptConstraints(prompt: "Über drei Tage, höchstens 20 km pro Tag")
        XCTAssertEqual(both.maximumDistanceKm, 20)
        XCTAssertFalse(both.requiresClarification)
        // And an unresolved route limit still asks, as before.
        XCTAssertTrue(ResearchPromptConstraints(prompt: "nicht unter 2 Stunden").requiresClarification)
    }

    func testAnExplicitBoundLongerThanADayIsNotSent() throws {
        XCTAssertEqual(ResearchPromptConstraints(prompt: "at most 48 hours").maximumDurationMinutes, 2_880)
        let body = try researchBody("At most 48 hours from Eisenach to Blankenstein")
        let constraints = try XCTUnwrap(body["constraints"] as? [String: Any])
        XCTAssertTrue(constraints["maximumDurationMinutes"] is NSNull, "The research contract accepts at most 1,440.")
        let preferences = try XCTUnwrap(body["preferences"] as? [String: Any])
        XCTAssertTrue(preferences["targetDurationMinutes"] is NSNull)
        // A bound within one day is still sent.
        let day = try XCTUnwrap(try researchBody("At most 8 hours from Eisenach to Blankenstein")["constraints"] as? [String: Any])
        XCTAssertEqual(day["maximumDurationMinutes"] as? Double, 480)
    }

    // MARK: Same place as the start (finding 6)

    func testAnEndThatRepeatsTheStartIsRecognised() {
        let parsed = intent("Mehrtägige Wanderung", routeType: .multiDay, start: "Ilsenburg")
        let validation = IntentValidationService().validateResult(parsed)
        let pending = PlannerViewModel.PendingClarification(
            id: UUID(), originalPrompt: "Mehrtägige Wanderung", intent: parsed,
            validation: PlannerViewModel.ValidationSnapshot(validation), parserDebugInfo: nil,
            question: IntentClarificationQuestion.multiDayEnd, kind: .location(.endLocationQuery),
            supportingText: nil, locationCandidates: [], allowsFreeText: true, preparedAttempt: nil
        )
        XCTAssertTrue(PlannerViewModel.repeatsMultiDayStart(.text(" ILSENBURG"), pending: pending))
        XCTAssertFalse(PlannerViewModel.repeatsMultiDayStart(.text("Schierke"), pending: pending))
    }
}
