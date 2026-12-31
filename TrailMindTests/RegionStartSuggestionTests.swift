import XCTest
@testable import TrailMind

/// A request that names only an area ("3 Tage in der Sächsischen Schweiz") plans from the start
/// the intent step suggested instead of asking for one. A place the user gives always wins.
@MainActor
final class RegionStartSuggestionTests: XCTestCase {
    private let saxonPrompt = "Ich möchte in der Sächsischen Schweiz mit ein paar Freunden wandern gehen, am besten 3 Tage oder so"
    private let saxonSuggestion = IntentUnderstanding.StartSuggestion(
        start: "Stadt Wehlen, Sächsische Schweiz",
        end: "Bad Schandau, Sächsische Schweiz",
        reason: "Über die Bastei und die Schrammsteine."
    )

    private func intent(
        _ prompt: String, routeType: TrailRouteType = .loop, start: String? = nil, end: String? = nil,
        region: String? = "Sächsische Schweiz", requestedDays: Int? = nil, routeShapeUnstated: Bool = false,
        suggestion: IntentUnderstanding.StartSuggestion?, parserSource: IntentParserSource = .remoteAI
    ) -> AdventureIntent {
        AdventureIntent(
            rawPrompt: prompt, parserSource: parserSource, confidence: 0.6, activityType: .hiking,
            routeType: routeType, startLocationQuery: start, endLocationQuery: end, regionQuery: region,
            targetDistanceKm: nil, targetDurationMinutes: nil, difficulty: nil,
            desiredFeatures: [], avoidFeatures: [],
            understanding: IntentUnderstanding(
                requestedDays: requestedDays, routeShapeUnstated: routeShapeUnstated, startSuggestion: suggestion
            )
        )
    }

    func testAMultiDayTripInAnAreaPlansFromTheSuggestedStartAndEndWithoutAQuestion() throws {
        // The reported request: an area and three days, no start and no shape.
        let parsed = intent(saxonPrompt, requestedDays: 3, routeShapeUnstated: true, suggestion: saxonSuggestion)
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: parsed), .automatic(days: 3))

        let planned = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(nil, to: parsed))
        XCTAssertEqual(planned.routeType, .multiDay)
        XCTAssertEqual(planned.startLocationQuery, "Stadt Wehlen, Sächsische Schweiz")
        XCTAssertEqual(planned.endLocationQuery, "Bad Schandau, Sächsische Schweiz")
        XCTAssertEqual(planned.understanding?.suggestedStartInUse, "Stadt Wehlen, Sächsische Schweiz")
        XCTAssertEqual(planned.understanding?.suggestedEndInUse, "Bad Schandau, Sächsische Schweiz")
        XCTAssertEqual(planned.understanding?.hasPlanningDetails, true, "The suggestion is shown with the results.")

        let validation = IntentValidationService().validateResult(planned)
        XCTAssertTrue(validation.missingFields.isEmpty, "No start or end question is asked.")
        XCTAssertNotNil(validation.validatedIntent)
    }

    /// Day two of a trip: "nicht zurück nach Stadt Wehlen" was read as the way to Stadt Wehlen.
    func testAReturnThatIsRuledOutIsNoDestination() throws {
        for prompt in ["Streckenwanderung ab Kurort Rathen mit offenem Ziel, ungefähr 10 km, nicht zurück nach Stadt Wehlen",
                       "One-way hike from Kurort Rathen with an open finish, about 10 km, not back to Stadt Wehlen"] {
            XCTAssertNil(try? RoutePromptParser().parse(prompt).endLocationQuery, prompt)
            let suggestion = IntentUnderstanding.StartSuggestion(start: "Kurort Rathen", end: "Bad Schandau", reason: nil)
            let parsed = intent(prompt, start: "Kurort Rathen", suggestion: suggestion)
            for shape in [TrailRouteType.pointToPoint, .multiDay] {
                let planned = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(shape, to: parsed, pinnedStartName: "Kurort Rathen"))
                XCTAssertEqual(planned.endLocationQuery, "Bad Schandau", prompt)
                XCTAssertEqual(planned.understanding?.suggestedEndInUse, "Bad Schandau", prompt)
            }
        }
        XCTAssertEqual(try RoutePromptParser().parse("Wanderung von Rathen nach Wehlen, nicht zurück nach Königstein").endLocationQuery, "Wehlen")
    }

    func testWithoutASuggestionTheMultiDayTripStillAsksForTheStart() {
        let parsed = intent(saxonPrompt, requestedDays: 3, routeShapeUnstated: true, suggestion: nil)
        let planned = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(nil, to: parsed))
        XCTAssertNil(planned.startLocationQuery)
        let validation = IntentValidationService().validateResult(planned)
        XCTAssertEqual(validation.clarificationQuestion, IntentClarificationQuestion.multiDayStart)
    }

    func testAnAnsweredMultiDayQuestionTakesTheSuggestedEnd() {
        // A loop reading with a day count asks "multi-day or day route?" first. The loop already
        // starts at the suggestion; "Multi-day tour" then also takes the suggested end.
        let parsed = intent(saxonPrompt, start: "Sächsische Schweiz", requestedDays: 3, suggestion: saxonSuggestion)
        XCTAssertEqual(PlannerViewModel.multiDayReading(for: parsed), .ask(days: 3))
        let loop = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(nil, to: parsed))
        XCTAssertEqual(loop.startLocationQuery, "Stadt Wehlen, Sächsische Schweiz")
        XCTAssertNil(loop.endLocationQuery, "A loop keeps no destination.")
        XCTAssertNil(loop.understanding?.suggestedEndInUse)

        let tour = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(.multiDay, to: loop))
        XCTAssertEqual(tour.routeType, .multiDay)
        XCTAssertEqual(tour.startLocationQuery, "Stadt Wehlen, Sächsische Schweiz")
        XCTAssertEqual(tour.endLocationQuery, "Bad Schandau, Sächsische Schweiz")
        XCTAssertTrue(IntentValidationService().validateResult(tour).missingFields.isEmpty)
    }

    func testALoopInAnAreaStartsAtTheSuggestionInsteadOfTheAreasName() {
        let parsed = intent("Halbtageswanderung in der Sächsischen Schweiz", start: "Sächsische Schweiz",
                            suggestion: IntentUnderstanding.StartSuggestion(
                                start: "Kurort Rathen, Sächsische Schweiz", end: nil, reason: nil))
        let planned = PlannerViewModel.applyingStartSuggestion(to: parsed)
        XCTAssertEqual(planned.routeType, .loop)
        XCTAssertEqual(planned.startLocationQuery, "Kurort Rathen, Sächsische Schweiz")
        XCTAssertNil(planned.endLocationQuery)
        XCTAssertEqual(planned.regionQuery, "Sächsische Schweiz", "The area still guides research.")
        XCTAssertEqual(planned.understanding?.suggestedStartInUse, "Kurort Rathen, Sächsische Schweiz")
    }

    func testAPlaceTheUserGaveAlwaysWins() {
        let ownStart = intent("3 Tage in der Sächsischen Schweiz ab Pirna", routeType: .pointToPoint,
                              start: "Pirna", requestedDays: 3, suggestion: saxonSuggestion)
        let planned = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(nil, to: ownStart))
        XCTAssertEqual(planned.startLocationQuery, "Pirna")
        XCTAssertNil(planned.understanding?.suggestedStartInUse)
        // Only the missing end is filled, and it is marked as suggested.
        XCTAssertEqual(planned.endLocationQuery, "Bad Schandau, Sächsische Schweiz")
        XCTAssertEqual(planned.understanding?.suggestedEndInUse, "Bad Schandau, Sächsische Schweiz")

        // "From here" pins the start.
        let pinned = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(
            .loop, to: intent(saxonPrompt, suggestion: saxonSuggestion), pinnedStartName: "Königstein"))
        XCTAssertEqual(pinned.startLocationQuery, "Königstein")
        XCTAssertNil(pinned.understanding?.suggestedStartInUse)

        // A destination the user named is kept, and a suggested start equal to it is not used.
        let ownEnd = intent("In der Sächsischen Schweiz nach Bad Schandau wandern", routeType: .pointToPoint,
                            end: "Bad Schandau", suggestion: IntentUnderstanding.StartSuggestion(
                                start: "bad schandau", end: nil, reason: nil))
        XCTAssertEqual(PlannerViewModel.applyingStartSuggestion(to: ownEnd), ownEnd)
    }

    func testNearMeWithoutAPlaceStartsAtThePhoneInsteadOfAsking() {
        for prompt in ["Plane mir für morgen eine schöne Wanderung in meiner Nähe, drei bis vier Stunden",
                       "Eine Runde von hier, 10 km", "Wanderung ab hier durch den Wald", "Was Schönes hier in der Gegend",
                       "Ein See in der Nähe, 2 Stunden", "A loop near me with views", "Something nearby, 5 miles"] {
            let planned = PlannerViewModel.startingNearby(intent(prompt, region: nil, suggestion: nil), language: .german)
            XCTAssertEqual(planned.startLocationQuery, "Mein Standort", prompt)
            XCTAssertTrue(CurrentLocationAwareResolver.refersToCurrentLocation(planned.startLocationQuery ?? ""), prompt)
            XCTAssertTrue(IntentValidationService().validateResult(planned).missingFields.isEmpty, "No start question: \(prompt)")
        }
        XCTAssertTrue(CurrentLocationAwareResolver.refersToCurrentLocation(CurrentLocationAwareResolver.query(in: .english)))
    }

    func testAPlaceOrAnAreaInTheRequestWinsOverNearMe() {
        let place = intent("Runde in der Nähe von Goslar", start: "Goslar", region: nil, suggestion: nil)
        XCTAssertEqual(PlannerViewModel.startingNearby(place, language: .german), place)
        let area = intent("Wanderung im Harz, nicht weit von mir, bei mir um die Ecke", region: "Harz", suggestion: nil)
        XCTAssertEqual(PlannerViewModel.startingNearby(area, language: .german), area)
        for prompt in ["Schöne Wanderung mit Aussicht, 15 km", "Irgendwo weit weg von hier wandern", "Ich hab hier nichts gefunden, 12 km bitte"] {
            let none = intent(prompt, region: nil, suggestion: nil)
            XCTAssertEqual(PlannerViewModel.startingNearby(none, language: .german), none, prompt)
        }
    }

    func testAnAnsweredStartReplacesTheSuggestionAndItsLabel() throws {
        let parsed = intent(saxonPrompt, requestedDays: 3, routeShapeUnstated: true, suggestion: saxonSuggestion)
        let planned = PlannerViewModel.applyingStartSuggestion(to: PlannerViewModel.applying(nil, to: parsed))
        let understanding = try XCTUnwrap(planned.understanding)
        // The user answers the start with a place of their own; the end stays the suggestion.
        let answered = PlannerViewModel.keepingSuggestionsInUse(
            understanding, start: "Pirna", end: planned.endLocationQuery)
        XCTAssertNil(answered.suggestedStartInUse, "The user's own start is never shown as suggested.")
        XCTAssertEqual(answered.suggestedEndInUse, "Bad Schandau, Sächsische Schweiz")
        // The same place (any capitalisation) keeps its label.
        let same = PlannerViewModel.keepingSuggestionsInUse(
            understanding, start: "stadt wehlen, sächsische schweiz", end: planned.endLocationQuery)
        XCTAssertEqual(same, understanding)
    }

    func testOnlyARemoteReadingWithASuggestionChangesAnything() {
        let local = intent(saxonPrompt, requestedDays: 3, suggestion: saxonSuggestion, parserSource: .localRuleBased)
        XCTAssertEqual(PlannerViewModel.applyingStartSuggestion(to: local), local)
        let none = intent(saxonPrompt, suggestion: nil)
        XCTAssertEqual(PlannerViewModel.applyingStartSuggestion(to: none), none)
        // Applying twice changes nothing more.
        let once = PlannerViewModel.applyingStartSuggestion(to: intent(saxonPrompt, suggestion: saxonSuggestion))
        XCTAssertEqual(PlannerViewModel.applyingStartSuggestion(to: once), once)
    }
}
