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

    func testActiveEntitlementOpensWithoutContactingPaywall() {
        let paywall = PaywallStub()
        paywall.hasAccess = true // The SDK supplies this from memory or its persisted status.
        let gate = paywall.makeGate()
        let opened = Counter()

        gate.open(TestRouteFixtures.sunsetRidge) { opened.value += 1 }

        XCTAssertTrue(gate.isEnforced)
        XCTAssertEqual(opened.value, 1)
        XCTAssertTrue(paywall.attempts.isEmpty)
        XCTAssertNil(gate.failure)
    }

    func testEntitlementBecomingActiveDuringPaywallFailureOpensRoute() {
        let paywall = PaywallStub()
        let gate = paywall.makeGate()
        let opened = Counter()

        gate.open(TestRouteFixtures.luneburgLoop) { opened.value += 1 }
        paywall.hasAccess = true
        paywall.attempts[0].complete(.unavailable)

        XCTAssertEqual(opened.value, 1)
        XCTAssertNil(gate.failure)
        XCTAssertFalse(gate.isPresenting)
    }

    func testUnavailablePaywallKeepsRouteClosedAndRetriesOriginalRequest() {
        let paywall = PaywallStub()
        let gate = paywall.makeGate()
        let opened = Counter()
        let route = TestRouteFixtures.luneburgLoop

        gate.open(route) { opened.value += 1 }
        XCTAssertTrue(gate.isPresenting)
        paywall.attempts[0].complete(.unavailable)
        XCTAssertEqual(gate.failure, .paywallUnavailable)
        XCTAssertFalse(gate.isPresenting)
        XCTAssertEqual(opened.value, 0)

        gate.retry()
        XCTAssertNil(gate.failure)
        XCTAssertEqual(paywall.attempts.map(\.routeID), [route.id, route.id])
        paywall.attempts[0].complete(.granted)
        XCTAssertEqual(opened.value, 0)
        XCTAssertTrue(gate.isPresenting)

        paywall.attempts[1].complete(.granted)
        paywall.attempts[1].complete(.granted)
        XCTAssertEqual(opened.value, 1)
        XCTAssertFalse(gate.isPresenting)
        XCTAssertNil(gate.failure)
    }

    func testRetryUsesEntitlementThatBecameActiveAfterFailure() {
        let paywall = PaywallStub()
        let gate = paywall.makeGate()
        let opened = Counter()

        gate.open(TestRouteFixtures.luneburgLoop) { opened.value += 1 }
        paywall.attempts[0].complete(.unavailable)
        paywall.hasAccess = true
        gate.retry()

        XCTAssertEqual(paywall.attempts.count, 1)
        XCTAssertEqual(opened.value, 1)
        XCTAssertNil(gate.failure)
    }

    func testClosingPaywallOrCancellingRetryLeavesRouteClosed() {
        let paywall = PaywallStub()
        let gate = paywall.makeGate()
        let opened = Counter()
        let route = TestRouteFixtures.luneburgLoop

        gate.open(route) { opened.value += 1 }
        gate.open(route) { XCTFail("An in-flight request should only present once.") }
        XCTAssertEqual(paywall.attempts.count, 1)
        paywall.attempts[0].complete(.dismissed)
        gate.retry()
        XCTAssertEqual(paywall.attempts.count, 1)
        XCTAssertNil(gate.failure)

        gate.open(route) { opened.value += 1 }
        paywall.attempts[1].complete(.unavailable)
        gate.cancelRetry()
        gate.retry()

        XCTAssertEqual(paywall.attempts.count, 2)
        XCTAssertEqual(opened.value, 0)
        XCTAssertNil(gate.failure)
    }

    func testRestoreUsesConfiguredPaywallAndReportsItsOutcome() async {
        let paywall = PaywallStub()
        let gate = paywall.makeGate()

        for result: RouteAccessGate.RestoreResult in [.restored, .noActivePurchase, .unavailable] {
            paywall.restoreResult = result
            let actual = await gate.restorePurchases()
            XCTAssertEqual(actual, result)
        }
        let disabledResult = await RouteAccessGate.unenforced().restorePurchases()
        XCTAssertEqual(disabledResult, .unavailable)
    }

    func testPlacementMatchesTheSuperwallCampaign() {
        XCTAssertEqual(RouteAccessGate.placement, "personal_route_preview")
    }

    @MainActor
    private final class PaywallStub {
        struct Attempt {
            let routeID: UUID
            let complete: @MainActor (RouteAccessGate.PresentationResult) -> Void
        }

        var hasAccess = false
        var restoreResult: RouteAccessGate.RestoreResult = .unavailable
        var attempts: [Attempt] = []

        func makeGate() -> RouteAccessGate {
            RouteAccessGate(paywall: .init(
                hasActiveEntitlement: { [weak self] in self?.hasAccess == true },
                register: { [weak self] route, complete in
                    self?.attempts.append(Attempt(routeID: route.id, complete: complete))
                },
                restore: { [weak self] in self?.restoreResult ?? .unavailable }
            ))
        }
    }
}
