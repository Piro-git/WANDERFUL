import XCTest
@testable import TrailMind

@MainActor
final class RouteShapeChoiceTests: XCTestCase {
    private func intent(_ prompt: String, routeType: TrailRouteType, start: String?, end: String?) -> AdventureIntent {
        AdventureIntent(
            rawPrompt: prompt, parserSource: .remoteAI, confidence: 0.9, activityType: .hiking,
            routeType: routeType, startLocationQuery: start, endLocationQuery: end, regionQuery: nil,
            targetDistanceKm: nil, targetDurationMinutes: nil, difficulty: nil,
            desiredFeatures: [], avoidFeatures: []
        )
    }

    func testNoChoiceKeepsWhatThePromptSaid() {
        let parsed = intent("Ilsenburg zum Brocken", routeType: .loop, start: "Ilsenburg", end: nil)
        XCTAssertEqual(PlannerViewModel.applying(nil, to: parsed), parsed)
    }

    func testPickedPointToPointWinsAndRecoversTheDestinationFromThePrompt() {
        let parsed = intent("Von Ilseburg zum Brocken", routeType: .loop, start: "Ilseburg", end: nil)
        let applied = PlannerViewModel.applying(.pointToPoint, to: parsed)
        XCTAssertEqual(applied.routeType, .pointToPoint)
        XCTAssertEqual(applied.startLocationQuery, "Ilseburg")
        XCTAssertEqual(applied.endLocationQuery, "Brocken")
        XCTAssertEqual(applied.preferenceExplicitness.routeShape, .specified)
        XCTAssertEqual(IntentValidationService().validateResult(applied).missingFields, [])
    }

    func testPickedPointToPointWithoutAnyDestinationAsksForIt() {
        let parsed = intent("Schöne Wanderung ab Ilsenburg", routeType: .loop, start: "Ilsenburg", end: nil)
        let applied = PlannerViewModel.applying(.pointToPoint, to: parsed)
        XCTAssertNil(applied.endLocationQuery)
        XCTAssertEqual(IntentValidationService().validateResult(applied).missingFields, [.endLocationQuery])
    }

    func testPickedLoopDropsTheDestination() {
        let parsed = intent("Ilsenburg nach Schierke", routeType: .pointToPoint, start: "Ilsenburg", end: "Schierke")
        let applied = PlannerViewModel.applying(.loop, to: parsed)
        XCTAssertEqual(applied.routeType, .loop)
        XCTAssertNil(applied.endLocationQuery)
        XCTAssertEqual(applied.startLocationQuery, "Ilsenburg")
    }

    func testMultiDayResearchNamesTheTourOnce() {
        XCTAssertEqual(
            BackendDynamicResearchPlanningClient.researchPrompt("Ilsenburg nach Schierke", for: .multiDay, language: .german),
            "Ilsenburg nach Schierke (mehrtägige Tour mit Übernachtung)"
        )
        XCTAssertEqual(
            BackendDynamicResearchPlanningClient.researchPrompt("3 Tage Harz mit Übernachtung", for: .multiDay, language: .german),
            "3 Tage Harz mit Übernachtung"
        )
        XCTAssertEqual(
            BackendDynamicResearchPlanningClient.researchPrompt("Ilsenburg nach Schierke", for: .pointToPoint, language: .german),
            "Ilsenburg nach Schierke"
        )
    }
}
