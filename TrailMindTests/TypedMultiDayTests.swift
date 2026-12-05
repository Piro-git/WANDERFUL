import XCTest
@testable import TrailMind

/// A typed or spoken multi-day request takes the multi-day flow the route-type picker offers,
/// instead of becoming a one-day loop (go/no-go prompt #22).
@MainActor
final class TypedMultiDayTests: XCTestCase {
    /// Day hikes that mention days, with the model's route shape and target distance. Each must
    /// plan as on main or, at worst, ask "multi-day tour or day route?" once — never switch to
    /// the multi-day flow by itself. Pinned in backend/test/multiDayIntent.test.js (DAY_HIKE_PROMPTS).
    static let dayHikePrompts: [(prompt: String, routeType: TrailRouteType, distanceKm: Double?)] = [
        ("Wir sind 3 Tage im Harz, plane eine 12 km Runde ab Wernigerode", .loop, 12),
        ("Ich habe 3 Tage Urlaub, heute eine 15 km Runde ab Ilsenburg", .loop, 15),
        ("Seit 3 Tagen im Harz, heute 10 km Runde ab Schierke", .loop, 10),
        ("We're in the Lake District for 4 days, 10 km loop from Ambleside", .loop, 10),
        ("I hiked 3 days ago, today an easy 8 km loop from Boulder", .loop, 8),
        ("Rundwanderung ab Ilsenburg, die letzten 2 Tage war es nass", .loop, nil),
        ("2-Tages-Ticket Bus, 10 km Runde ab Oberstdorf", .loop, 10),
        ("15 km Runde ab Ilsenburg, wie wird das 3-Tage-Wetter?", .loop, 15),
        ("Nach einem zweitägigen Festival eine entspannte 8 km Runde ab Bad Harzburg", .loop, 8),
        ("In about 3 days, a hike from Keswick to Grasmere", .pointToPoint, nil),
        ("1.5 days hiking from Keswick to Grasmere", .pointToPoint, nil),
        ("Wir sind 3 Tage im Harz, plane eine Wanderung von Ilsenburg nach Schierke", .pointToPoint, nil),
        ("Ich habe 3 Tage Urlaub, heute von Ilsenburg zum Brocken", .pointToPoint, nil),
        ("We're in the Lake District for 4 days, hike from Ambleside to Grasmere", .pointToPoint, nil),
        ("Seit 3 Tagen im Harz, von Ilsenburg nach Schierke", .pointToPoint, nil),
        ("Wir haben 1,5 Tage, Wanderung von Ilsenburg nach Schierke", .pointToPoint, nil),
        ("Nach dem 3-Tage-Wetter: von Ilsenburg zum Brocken", .pointToPoint, nil),
        // Review round 3.
        ("2 Tage später wandern wir weiter jetzt will ich nur eine 12 km Runde ab Ilsenburg", .loop, 12),
        ("I did a 3-day hike last week, give me an 8 km loop from Boulder", .loop, 8),
        ("Check the 3-day hiking forecast and plan a 10 km loop from Keswick", .loop, 10),
        ("1/2 days of hiking from Keswick to Grasmere", .pointToPoint, nil),
        ("In 3 Tagen eine 15 km Runde ab Ilsenburg", .loop, 15)
    ]

    /// Genuine multi-day requests (pinned in the backend test as MULTI_DAY_PROMPTS). Each reaches
    /// the multi-day flow, or the one question when the reading also has one-day signals.
    static let multiDayPrompts: [(prompt: String, days: Int)] = [
        ("Rennsteig in 3 Tagen wandern", 3),
        ("Zwei Übernachtungen, von Eisenach nach Blankenstein wandern", 3),
        ("A 4-day trek from Keswick to Fort William", 4),
        ("Weekend hut-to-hut loop in the Alps", 2),
        ("3 Tage von Eisenach nach Blankenstein wandern", 3),
        ("Mehrtägige Wanderung auf dem Rennsteig, 3 Tage", 3)
    ]

    private func isAutomatic(_ reading: PlannerViewModel.MultiDayReading) -> Bool {
        if case .automatic = reading { true } else { false }
    }

    private func intent(
        _ prompt: String, routeType: TrailRouteType = .loop, start: String? = nil, end: String? = nil,
        distance: Double? = nil, duration: Int? = nil, understanding: IntentUnderstanding? = nil,
        parserSource: IntentParserSource = .remoteAI
    ) -> AdventureIntent {
        AdventureIntent(
            rawPrompt: prompt, parserSource: parserSource, confidence: 0.9, activityType: .hiking,
            routeType: routeType, startLocationQuery: start, endLocationQuery: end, regionQuery: nil,
            targetDistanceKm: distance, targetDurationMinutes: duration, difficulty: nil,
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
            "Rennsteig in 3 Tagen wandern",
            "2/3 days of hiking",
            "2 / 3 days of hiking",
            "3-day hikes forecast",
            "zwei Tage danach wandern wir weiter"
        ] + Self.dayHikePrompts.map(\.prompt).filter { !$0.hasPrefix("I did a 3-day hike") }
        for prompt in prompts {
            XCTAssertNil(MultiDayPromptReading.requestedDays(in: prompt), prompt)
        }
        // Names a 3-day outing: locally this only ever asks (see below), never switches.
        XCTAssertEqual(MultiDayPromptReading.requestedDays(in: "I did a 3-day hike last week, give me an 8 km loop from Boulder"), 3)
    }

    /// A single-day word negated right before it states no single day. Pinned in
    /// backend/test/multiDayIntent.test.js (NEGATED_SINGLE_DAY_PROMPTS / STATED_SINGLE_DAY_PROMPTS).
    func testANegatedSingleDayWordIsNoSingleDayStatement() {
        let negated = [
            "Mehrtägige Wanderung von Eisenach nach Blankenstein, keine Tagestour",
            "keine Tagestour", "keine einfache Tagestour", "Nicht als Tagestour, sondern 3 Tage", "nicht eine Tagestour",
            "no day hike, 3 days", "not a day trip", "not an easy day hike", "isn't a day hike", "isn’t a day hike",
            "rather than a day hike", "instead of a day trip", "not a one-day hike", "not a day of hiking"
        ]
        for prompt in negated {
            XCTAssertFalse(MultiDayPromptReading.statesSingleDay(in: prompt), prompt)
        }
        let stated = ["Tagestour", "day hike", "eine Tagestour bitte", "1 Tag wandern",
                      "Eine nicht lange Tagestour", "keine Tagestour, sondern eine Tagestour"]
        for prompt in stated {
            XCTAssertTrue(MultiDayPromptReading.statesSingleDay(in: prompt), prompt)
        }
        // The local reading no longer stops at the negated word.
        XCTAssertEqual(MultiDayPromptReading.requestedDays(in: "Mehrtägige Wanderung von Eisenach nach Blankenstein, keine Tagestour"), 2)
        XCTAssertEqual(MultiDayPromptReading.requestedDays(in: "3 Tage wandern, keine Tagestour"), 3)
        XCTAssertEqual(MultiDayPromptReading.requestedDays(in: "no day hike, 3 days of hiking"), 3)
        XCTAssertNil(MultiDayPromptReading.requestedDays(in: "3 Tage wandern, eine Tagestour"))
    }

    /// The decision table. A remote reading without a day count is main's; a day count with no
    /// one-day signal switches; a day count next to a loop, <= 60 km or <= 12 h asks; the local
    /// reader only ever asks.
    func testTheDecisionTable() {
        let p = "Prompt"
        let days = IntentUnderstanding(requestedDays: 3)
        typealias R = PlannerViewModel.MultiDayReading
        let cases: [(AdventureIntent, R)] = [
            (intent(p, routeType: .loop, start: "A"), .none),
            (intent(p, routeType: .pointToPoint, start: "A", end: "B", understanding: days), .automatic(days: 3)),
            (intent(p, routeType: .pointToPoint, start: "A", end: "B", distance: 61, understanding: days), .automatic(days: 3)),
            (intent(p, routeType: .pointToPoint, start: "A", end: "B", duration: 721, understanding: days), .automatic(days: 3)),
            (intent(p, routeType: .loop, start: "A", understanding: days), .ask(days: 3)),
            // The app's loop default for a shape the model left open is no one-day signal.
            (intent(p, routeType: .loop, understanding: IntentUnderstanding(requestedDays: 3, routeShapeUnstated: true)),
             .automatic(days: 3)),
            (intent(p, routeType: .pointToPoint, start: "A", end: "B", distance: 60, understanding: days), .ask(days: 3)),
            (intent(p, routeType: .pointToPoint, start: "A", end: "B", duration: 720, understanding: days), .ask(days: 3)),
            // The local words never decide a remote reading.
            (intent("3 Tage von Eisenach nach Blankenstein wandern", routeType: .pointToPoint, start: "A", end: "B"), .none),
            (intent("3 Tage von Eisenach nach Blankenstein wandern", routeType: .pointToPoint, start: "A", end: "B",
                    parserSource: .localRuleBased), .ask(days: 3)),
            (intent("15 km Runde ab Ilsenburg", start: "A", parserSource: .localRuleBased), .none)
        ]
        for (reading, expected) in cases {
            XCTAssertEqual(PlannerViewModel.multiDayReading(for: reading), expected, "\(reading)")
        }
    }

    /// Finding 1, round 3: whatever day count the model returns for a day-hike prompt, the app
    /// plans main's reading or asks once; it never hands the prompt to the multi-day flow alone.
    func testDayHikesThatMentionDaysNeverSwitchByThemselves() {
        for (prompt, routeType, distance) in Self.dayHikePrompts {
            let start = "Ilsenburg", end: String? = routeType == .loop ? nil : "Schierke"
            // The backend's usual reading: no durationDays → exactly main.
            let remote = intent(prompt, routeType: routeType, start: start, end: end, distance: distance,
                                understanding: IntentUnderstanding(summary: "x"))
            XCTAssertEqual(PlannerViewModel.multiDayReading(for: remote), .none, prompt)
            XCTAssertEqual(PlannerViewModel.applying(nil, to: remote), remote, prompt)
            // The worst case: the model wrongly counts days. With the reading's one-day signals
            // that is one question; "Day route" then plans `remote` unchanged.
            let wrong = intent(prompt, routeType: routeType, start: start, end: end, distance: distance,
                               understanding: IntentUnderstanding(summary: "x", requestedDays: 3))
            if PlannerViewModel.hasOneDaySignals(wrong) {
                XCTAssertEqual(PlannerViewModel.multiDayReading(for: wrong), .ask(days: 3), prompt)
                XCTAssertEqual(PlannerViewModel.applying(nil, to: wrong), wrong, prompt)
            }
            // No remote reading: the narrow local reader at most asks.
            let local = intent(prompt, routeType: routeType, start: start, end: end, distance: distance,
                               parserSource: .localRuleBased)
            XCTAssertFalse(isAutomatic(PlannerViewModel.multiDayReading(for: local)), prompt)
            XCTAssertEqual(PlannerViewModel.applying(nil, to: local), local, prompt)
        }
    }

    /// Genuine multi-day requests reach the multi-day flow, or the one question when the model
    /// also read a loop or a day-sized target.
    func testGenuineMultiDayRequestsReachTheFlowOrTheQuestion() {
        for (prompt, days) in Self.multiDayPrompts {
            let understanding = IntentUnderstanding(requestedDays: days)
            let tour = intent(prompt, routeType: .pointToPoint, understanding: understanding)
            XCTAssertEqual(PlannerViewModel.multiDayReading(for: tour), .automatic(days: days), prompt)
            XCTAssertEqual(PlannerViewModel.applying(nil, to: tour).routeType, .multiDay, prompt)
            // The model labelled it a loop ("Rennsteig in 3 Tagen wandern" read as a loop): one tap.
            let loop = intent(prompt, routeType: .loop, understanding: understanding)
            XCTAssertEqual(PlannerViewModel.multiDayReading(for: loop), .ask(days: days), prompt)
        }
    }

    func testARemoteReadingDecidesAloneEvenWhenTheWordsSoundMultiDay() {
        let prompt = "3-tägige Wanderung von Eisenach nach Blankenstein"
        let withoutDays = intent(prompt, routeType: .pointToPoint, start: "Eisenach", end: "Blankenstein")
        XCTAssertEqual(PlannerViewModel.applying(nil, to: withoutDays), withoutDays)
        let local = intent(prompt, routeType: .pointToPoint, start: "Eisenach", end: "Blankenstein",
                           parserSource: .localRuleBased)
        XCTAssertEqual(PlannerViewModel.applying(nil, to: local), local, "The local reading only asks.")
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: local), .ask(days: 3))
    }

    func testTheLocalFallbackParserReadsOnlyTheOutingsOwnLength() async throws {
        let provider = LocalIntentParsingProvider(parserMode: .remoteWithLocalFallback)
        let trip = try await provider.parseIntent(rawPrompt: "3-tägige Wanderung von Eisenach nach Blankenstein")
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: trip), .ask(days: 3))
        for (prompt, _, _) in Self.dayHikePrompts {
            guard let parsed = try? await provider.parseIntent(rawPrompt: prompt) else { continue }
            XCTAssertFalse(isAutomatic(PlannerViewModel.multiDayReading(for: parsed)), prompt)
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
        // A loop of 432 minutes is a one-day signal: the user is asked once.
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: parsed), .ask(days: 3))
        XCTAssertEqual(PlannerViewModel.applying(nil, to: parsed), parsed)
        // "Multi-day tour" applies the multi-day kind.
        let applied = PlannerViewModel.applying(.multiDay, to: parsed)
        XCTAssertEqual(applied.routeType, .multiDay)
        XCTAssertNil(applied.startLocationQuery, "A trail's name is not a start.")
        XCTAssertEqual(applied.preferenceExplicitness.routeShape, .specified)

        let validation = IntentValidationService().validateResult(applied)
        XCTAssertEqual(validation.status, .needsClarification)
        XCTAssertEqual(validation.clarificationQuestion, "Where should the multi-day tour start?")
        XCTAssertEqual(validation.missingFields, [.startLocationQuery, .endLocationQuery])
    }

    /// Review finding: the backend keeps main's endpoints (older apps and "Day route" keep the
    /// start). Only the multi-day flow treats an endpoint the backend reported as a trail as no place.
    func testATrailOnlyEndpointIsNoPlaceOnlyForTheMultiDayTour() {
        let highLine = intent(
            "We'll be in New York for 3 days. Plan a 12 km loop starting at the High Line.",
            start: "High Line", distance: 12,
            understanding: IntentUnderstanding(requestedDays: 3, trailEndpoints: ["High Line"])
        )
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: highLine), .ask(days: 3))
        XCTAssertEqual(PlannerViewModel.applying(nil, to: highLine).startLocationQuery, "High Line",
                       "Before the answer, and for \"Day route\", the start stays.")
        XCTAssertNil(PlannerViewModel.applying(.multiDay, to: highLine).startLocationQuery)

        let trailEnd = intent(
            "3 Tage von Eisenach bis zum Rennsteig wandern", routeType: .pointToPoint,
            start: "Eisenach", end: "Rennsteig",
            understanding: IntentUnderstanding(requestedDays: 3, trailEndpoints: ["Rennsteig"])
        )
        let tour = PlannerViewModel.applying(nil, to: trailEnd)
        XCTAssertEqual(tour.routeType, .multiDay)
        XCTAssertEqual(tour.startLocationQuery, "Eisenach")
        XCTAssertNil(tour.endLocationQuery, "The trail is no destination: the end is asked for.")
        XCTAssertEqual(IntentValidationService().validateResult(tour).missingFields, [.endLocationQuery])

        // A pinned start ("From here") is never dropped, and a one-day reading keeps everything.
        XCTAssertEqual(PlannerViewModel.applying(.multiDay, to: highLine, pinnedStartName: "High Line").startLocationQuery,
                       "High Line")
        XCTAssertEqual(IntentUnderstanding(trailEndpoints: ["High Line"]).trailEndpoints, [],
                       "Without a day count there is no multi-day reading to apply them to.")
    }

    func testTheIntentStepsDayCountDecidesWhenTheWordsAreAmbiguous() {
        let prompt = "Rennsteig in 3 Tagen wandern"
        XCTAssertNil(MultiDayPromptReading.requestedDays(in: prompt), "Locally this reads as a date.")
        let withoutDays = intent(prompt, start: "Rennsteig")
        XCTAssertEqual(PlannerViewModel.applying(nil, to: withoutDays), withoutDays)
        let withDays = intent(prompt, routeType: .pointToPoint, understanding: IntentUnderstanding(requestedDays: 3))
        XCTAssertEqual(PlannerViewModel.applying(nil, to: withDays).routeType, .multiDay)
        // Labelled a loop, it asks once instead.
        let loop = intent(prompt, understanding: IntentUnderstanding(requestedDays: 3))
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: loop), .ask(days: 3))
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
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: parsed), .ask(days: 3))
        let applied = PlannerViewModel.applying(.multiDay, to: parsed)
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
                    IntentClarificationQuestion.multiDaySupportingText, IntentClarificationQuestion.multiDaySameEnd,
                    IntentClarificationQuestion.tripLength, "Multi-day tour", "Day route"] {
            XCTAssertNotEqual(PlanningLocalizedCopy.string(key, locale: german), key, key)
        }
        XCTAssertEqual(
            PlanningLocalizedCopy.string(IntentClarificationQuestion.multiDaySupportingText, locale: german),
            "Mehrtägige Touren führen vom Start zu einem anderen Ziel. Übernachtungsorte zeigen wir nur, wo sie kartiert sind."
        )
        XCTAssertEqual(PlanningLocalizedCopy.string(IntentClarificationQuestion.tripLength, locale: german),
                       "Mehrtägige Tour oder Tagestour?")
        XCTAssertEqual(PlanningLocalizedCopy.string("Multi-day tour", locale: german), "Mehrtägige Tour")
        XCTAssertEqual(PlanningLocalizedCopy.string("Day route", locale: german), "Tagestour")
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
                       "Von Eisenach nach Blankenstein, mit zwei Übernachtungen",
                       "Not longer than 3 days from Eisenach to Blankenstein",
                       "Höchstens zwei bis drei Tage von Eisenach nach Blankenstein",
                       "At most 2-3 days from Eisenach to Blankenstein",
                       "Nicht länger als 3 Tage von Eisenach nach Blankenstein"] {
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

    /// Review finding: without any day count, route limits read exactly as on main, even when a
    /// trip-length phrase follows the limit's own qualifier ("15 km max. In 3 Tagen").
    func testWithoutADayCountRouteLimitsReadAsOnMain() throws {
        let cases: [(prompt: String, distance: Double?, minutes: Double?, ascent: Double?)] = [
            ("Rundwanderung ab Ilsenburg, 15 km max. In 3 Tagen.", 15, nil, nil),
            ("Rundwanderung ab Ilsenburg, 3 Stunden max. In 3 Tagen.", nil, 180, nil),
            ("Rundwanderung ab Ilsenburg, 500 hm max. In 3 Tagen.", nil, nil, 500),
            // Main-equivalence cases.
            ("Rundwanderung ab Ilsenburg, max 15 km", 15, nil, nil),
            ("Rundwanderung ab Ilsenburg, höchstens 3 Stunden", nil, 180, nil),
            ("Rundwanderung ab Ilsenburg, unter 500 Höhenmeter", nil, nil, Double(500).nextDown),
            ("15 km max, in 3 Tagen", 15, nil, nil),
            // A trip length alone is still set aside, never asked about.
            ("Not longer than 3 days from Eisenach to Blankenstein", nil, nil, nil)
        ]
        for (prompt, distance, minutes, ascent) in cases {
            let constraints = ResearchPromptConstraints(prompt: prompt)
            XCTAssertEqual(constraints.maximumDistanceKm, distance, prompt)
            XCTAssertEqual(constraints.maximumDurationMinutes, minutes, prompt)
            XCTAssertEqual(constraints.maximumElevationGainMeters, ascent, prompt)
            XCTAssertFalse(constraints.requiresClarification, prompt)
        }

        // The cap reaches research for a one-day loop without any day count.
        let prompt = "Rundwanderung ab Ilsenburg, 15 km max. In 3 Tagen."
        let parsed = intent(prompt, start: "Ilsenburg", distance: 15)
        XCTAssertEqual(PlannerViewModel.applying(nil, to: parsed), parsed)
        let validated = try XCTUnwrap(IntentValidationService().validateResult(parsed).validatedIntent)
        let context = ResearchLedPlanningContext(intent: validated, distanceFromProfile: false, preferencesFromProfile: false)
        XCTAssertFalse(context.requiresConstraintClarification)
        let body = try BackendDynamicResearchPlanningClient.requestBody(
            prompt: prompt, request: RoutePlanningRequest(validatedIntent: validated),
            start: Coordinate(latitude: 51.86, longitude: 10.68), end: nil, context: context)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let constraints = try XCTUnwrap(object["constraints"] as? [String: Any])
        XCTAssertEqual(constraints["maximumDistanceKm"] as? Double, 15)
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
