import XCTest
@testable import TrailMind

/// A typed or spoken multi-day request takes the multi-day flow the route-type picker offers,
/// instead of becoming a one-day loop (go/no-go prompt #22).
@MainActor
final class TypedMultiDayTests: XCTestCase {
    private func intent(
        _ prompt: String, routeType: TrailRouteType = .loop, start: String? = nil, end: String? = nil,
        duration: Int? = nil, understanding: IntentUnderstanding? = nil
    ) -> AdventureIntent {
        AdventureIntent(
            rawPrompt: prompt, parserSource: .remoteAI, confidence: 0.9, activityType: .hiking,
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
            ("Zweitägige Tour ab Oberstdorf", 2),
            ("3-tägige Wanderung von Eisenach nach Blankenstein", 3),
            ("Mehrtageswanderung von Eisenach nach Blankenstein", 2),
            ("Über mehrere Tage durch den Schwarzwald", 2),
            ("3-day hike on the West Highland Way", 3),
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
            "Wanderung"
        ]
        for prompt in prompts {
            XCTAssertNil(MultiDayPromptReading.requestedDays(in: prompt), prompt)
        }
    }

    // MARK: Routing into the multi-day flow

    func testGoNoGo22TakesTheMultiDayFlowAndAsksForARealStart() throws {
        // Session 4's reading: a loop starting at "Rennsteig", 432 minutes.
        let parsed = intent(
            "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage", start: "Rennsteig", duration: 432,
            understanding: IntentUnderstanding(namedTrails: ["Rennsteig"])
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
            start: "Eisenach", end: "Blankenstein", duration: 4_320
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
        let parsed = intent("3-Tage-Rundtour ab Oberstdorf", start: "Oberstdorf")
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
            preferredResearchExperiences: [.viewpoint], maximumElevationGainMeters: 900
        )
        let applied = PlannerViewModel.applying(nil, to: parsed)
        XCTAssertEqual(applied.preferredResearchExperiences, [.viewpoint])
        XCTAssertEqual(applied.maximumElevationGainMeters, 900)
    }

    func testMultiDayQuestionsAreTranslated() {
        let german = Locale(identifier: "de")
        for key in [IntentClarificationQuestion.multiDayStart, IntentClarificationQuestion.multiDayEnd,
                    IntentClarificationQuestion.multiDaySupportingText] {
            XCTAssertNotEqual(PlanningLocalizedCopy.string(key, locale: german), key, key)
        }
    }
}
