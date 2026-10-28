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

@MainActor
final class FreeRouteAllowanceTests: XCTestCase {
    func testOnlyTheFirstOpenedRouteIsFreeAndStaysFree() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "FreeRouteAllowanceTests"))
        defaults.removePersistentDomain(forName: "FreeRouteAllowanceTests")
        let gate = RouteAccessGate(publicAPIKey: nil, isAutomation: true, defaults: defaults)
        let first = UUID(), second = UUID()

        XCTAssertTrue(gate.claimFreeRoute(first))
        XCTAssertTrue(gate.claimFreeRoute(first), "Reopening the free route stays free.")
        XCTAssertFalse(gate.claimFreeRoute(second))

        let relaunched = RouteAccessGate(publicAPIKey: nil, isAutomation: true, defaults: defaults)
        XCTAssertTrue(relaunched.claimFreeRoute(first))
        XCTAssertFalse(relaunched.claimFreeRoute(second), "The allowance survives a relaunch.")
    }
}
