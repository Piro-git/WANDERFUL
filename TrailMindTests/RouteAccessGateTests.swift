import XCTest
@testable import TrailMind

@MainActor
final class RouteAccessGateTests: XCTestCase {
    private final class Counter { var value = 0 }

    func testUnconfiguredGateOpensRoutesDirectly() {
        let gate = RouteAccessGate(publicAPIKey: nil, isAutomation: false)
        let opened = Counter()
        gate.open(TestRouteFixtures.luneburgLoop) { opened.value += 1 }
        XCTAssertFalse(gate.isEnforced)
        XCTAssertFalse(gate.isPresenting)
        XCTAssertNil(gate.failure)
        XCTAssertEqual(opened.value, 1)
    }

    func testAutomationNeverConfiguresTheProductionPaywall() {
        let gate = RouteAccessGate(publicAPIKey: "pk_public_valid123", isAutomation: true)
        let opened = Counter()
        gate.open(TestRouteFixtures.sunsetRidge) { opened.value += 1 }
        XCTAssertFalse(gate.isEnforced)
        XCTAssertEqual(opened.value, 1)
        XCTAssertFalse(RouteAccessGate.unenforced().isEnforced)
    }

    func testPlacementMatchesTheSuperwallCampaign() {
        XCTAssertEqual(RouteAccessGate.placement, "personal_route_preview")
    }
}
