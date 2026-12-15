import Security
#if canImport(SuperwallKit)
import SuperwallKit
#endif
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

    #if canImport(SuperwallKit)
    func testOnlyActiveWanderfulPremiumUnlocksRoutesIncludingBillingGrace() throws {
        let now = Date(timeIntervalSinceReferenceDate: 100)
        func grants(_ id: String = "wanderful_premium", active: Bool = true,
                    state: String = "subscribed", expiresAt: Double = 200) throws -> Bool {
            let payload: [String: Any] = [
                "identifier": id, "type": "SERVICE_LEVEL", "isActive": active,
                "state": state, "expiresAt": expiresAt
            ]
            let entitlement = try JSONDecoder().decode(
                Entitlement.self, from: JSONSerialization.data(withJSONObject: payload)
            )
            return RouteAccessGate.grantsPremium(entitlement, now: now)
        }

        XCTAssertTrue(try grants())
        XCTAssertFalse(try grants("other_product"))
        XCTAssertFalse(try grants(active: false))
        XCTAssertFalse(try grants(state: "revoked"))
        XCTAssertFalse(try grants(expiresAt: 100))
        XCTAssertTrue(try grants(state: "inGracePeriod", expiresAt: 90))
        XCTAssertFalse(try grants(active: false, state: "inGracePeriod", expiresAt: 90))
        XCTAssertFalse(try grants(state: "inBillingRetryPeriod", expiresAt: 90))
    }
    #endif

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

    func testPriceRetryPresentsSameRouteWithoutUnlockingOrClaimingAnotherRoute() {
        let paywall = PaywallStub()
        let gate = paywall.makeGate()
        let opened = Counter()
        let route = TestRouteFixtures.luneburgLoop
        gate.open(route) { opened.value += 1 }
        paywall.attempts[0].complete(.retryPrices)
        paywall.attempts[0].complete(.granted)
        XCTAssertEqual(paywall.attempts.map(\.routeID), [route.id, route.id])
        XCTAssertTrue(paywall.attempts.allSatisfy(\.freeRouteUsed))
        XCTAssertEqual(opened.value, 0)
        XCTAssertTrue(gate.isPresenting)
        paywall.attempts[1].complete(.dismissed)
        XCTAssertFalse(gate.isPresenting)
        XCTAssertEqual(opened.value, 0)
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

    // MARK: Free first route

    func testFirstRouteOpensFreeAndIsClaimedWithoutContactingPaywall() {
        let paywall = PaywallStub()
        let claims = InMemoryFreeRouteClaimStore()
        let gate = paywall.makeGate(claims: claims)
        let opened = Counter()
        let route = TestRouteFixtures.luneburgLoop
        XCTAssertTrue(gate.offersFreeRoute)

        gate.open(route) { opened.value += 1 }

        XCTAssertEqual(opened.value, 1)
        XCTAssertTrue(paywall.attempts.isEmpty)
        XCTAssertEqual(claims.claimedRouteID, route.id)
        XCTAssertEqual(gate.claimedRouteID, route.id)
        XCTAssertFalse(gate.offersFreeRoute)
        XCTAssertFalse(gate.isPresenting)
        XCTAssertNil(gate.failure)
    }

    func testClaimedRouteOpensAgainWithoutPaywall() {
        let paywall = PaywallStub()
        let claims = InMemoryFreeRouteClaimStore()
        let gate = paywall.makeGate(claims: claims)
        let opened = Counter()
        let route = TestRouteFixtures.luneburgLoop

        gate.open(route) { opened.value += 1 }
        gate.open(route) { opened.value += 1 }
        gate.open(route) { opened.value += 1 }

        XCTAssertEqual(opened.value, 3)
        XCTAssertTrue(paywall.attempts.isEmpty)
        XCTAssertEqual(claims.saveCount, 1)
    }

    func testSecondDifferentRouteGoesThroughPaywallAndKeepsFirstClaim() {
        let paywall = PaywallStub()
        let claims = InMemoryFreeRouteClaimStore()
        let gate = paywall.makeGate(claims: claims)
        let opened = Counter()
        let first = TestRouteFixtures.luneburgLoop
        let second = TestRouteFixtures.sunsetRidge
        XCTAssertNotEqual(first.id, second.id)

        gate.open(first) { opened.value += 1 }
        gate.open(second) { opened.value += 1 }

        XCTAssertEqual(opened.value, 1)
        XCTAssertEqual(paywall.attempts.map(\.routeID), [second.id])
        XCTAssertEqual(paywall.attempts.map(\.freeRouteUsed), [true])
        XCTAssertTrue(gate.isPresenting)

        paywall.attempts[0].complete(.dismissed)
        XCTAssertEqual(opened.value, 1)
        XCTAssertEqual(claims.claimedRouteID, first.id)

        // Declining the paywall for the second route never moves the free route.
        gate.open(first) { opened.value += 1 }
        XCTAssertEqual(opened.value, 2)
        XCTAssertEqual(paywall.attempts.count, 1)
    }

    func testActiveEntitlementOpensWithoutClaimingTheFreeRoute() {
        let paywall = PaywallStub()
        paywall.hasAccess = true
        let claims = InMemoryFreeRouteClaimStore()
        let gate = paywall.makeGate(claims: claims)
        let opened = Counter()

        gate.open(TestRouteFixtures.luneburgLoop) { opened.value += 1 }
        gate.open(TestRouteFixtures.sunsetRidge) { opened.value += 1 }

        XCTAssertEqual(opened.value, 2)
        XCTAssertTrue(paywall.attempts.isEmpty)
        XCTAssertNil(claims.claimedRouteID)
        XCTAssertEqual(claims.saveCount, 0)
        XCTAssertFalse(gate.offersFreeRoute)
    }

    func testUnenforcedGateNeverReadsOrClaimsTheFreeRoute() {
        let claims = InMemoryFreeRouteClaimStore()
        let gate = RouteAccessGate(paywall: nil, claimStore: claims)
        let opened = Counter()

        gate.open(TestRouteFixtures.luneburgLoop) { opened.value += 1 }
        gate.open(TestRouteFixtures.sunsetRidge) { opened.value += 1 }

        XCTAssertEqual(opened.value, 2)
        XCTAssertNil(claims.claimedRouteID)
        XCTAssertEqual(claims.saveCount, 0)
        XCTAssertNil(gate.claimedRouteID)
        XCTAssertFalse(gate.offersFreeRoute)
    }

    func testClaimSurvivesANewGateWithTheSameStorage() {
        let claims = InMemoryFreeRouteClaimStore()
        let first = TestRouteFixtures.luneburgLoop
        let second = TestRouteFixtures.sunsetRidge
        let opened = Counter()
        let initialPaywall = PaywallStub()
        initialPaywall.makeGate(claims: claims).open(first) { opened.value += 1 }
        XCTAssertTrue(initialPaywall.attempts.isEmpty)
        XCTAssertEqual(opened.value, 1)

        // A relaunch builds a new gate over the same Keychain item.
        let relaunchedPaywall = PaywallStub()
        let relaunched = relaunchedPaywall.makeGate(claims: claims)
        XCTAssertEqual(relaunched.claimedRouteID, first.id)
        XCTAssertFalse(relaunched.offersFreeRoute)

        relaunched.open(first) { opened.value += 1 }
        XCTAssertEqual(opened.value, 2)
        XCTAssertTrue(relaunchedPaywall.attempts.isEmpty)

        relaunched.open(second) { opened.value += 1 }
        XCTAssertEqual(opened.value, 2)
        XCTAssertEqual(relaunchedPaywall.attempts.map(\.routeID), [second.id])
        XCTAssertEqual(claims.saveCount, 1)
    }

    func testUnreadableClaimFallsBackToPaywallWithoutClaiming() {
        let paywall = PaywallStub()
        let claims = InMemoryFreeRouteClaimStore()
        claims.loadFailure = .keychain(errSecInteractionNotAllowed)
        let gate = paywall.makeGate(claims: claims)
        let opened = Counter()
        let route = TestRouteFixtures.luneburgLoop
        XCTAssertFalse(gate.offersFreeRoute)

        gate.open(route) { opened.value += 1 }

        XCTAssertEqual(opened.value, 0)
        XCTAssertEqual(paywall.attempts.map(\.freeRouteUsed), [false])
        XCTAssertEqual(claims.saveCount, 0)

        // Once the Keychain is readable again the free route is still available.
        paywall.attempts[0].complete(.dismissed)
        claims.loadFailure = nil
        gate.open(route) { opened.value += 1 }
        XCTAssertEqual(opened.value, 1)
        XCTAssertEqual(claims.claimedRouteID, route.id)
    }

    func testUnsavableClaimFallsBackToPaywall() {
        let paywall = PaywallStub()
        let claims = InMemoryFreeRouteClaimStore()
        claims.saveFailure = .keychain(errSecNotAvailable)
        let gate = paywall.makeGate(claims: claims)
        let opened = Counter()

        gate.open(TestRouteFixtures.luneburgLoop) { opened.value += 1 }

        XCTAssertEqual(opened.value, 0)
        XCTAssertNil(gate.claimedRouteID)
        XCTAssertEqual(paywall.attempts.count, 1)
        paywall.attempts[0].complete(.granted)
        XCTAssertEqual(opened.value, 1)
    }

    func testPlacementMatchesTheSuperwallCampaign() {
        XCTAssertEqual(RouteAccessGate.placement, "personal_route_preview")
    }

    @MainActor
    private final class PaywallStub {
        struct Attempt {
            let routeID: UUID
            let freeRouteUsed: Bool
            let complete: @MainActor (RouteAccessGate.PresentationResult) -> Void
        }

        var hasAccess = false
        var restoreResult: RouteAccessGate.RestoreResult = .unavailable
        var attempts: [Attempt] = []

        /// By default the free route was already used on another route, so every open
        /// below reaches the paywall as it did before the free route existed.
        func makeGate(
            claims: InMemoryFreeRouteClaimStore = InMemoryFreeRouteClaimStore(claimedRouteID: UUID())
        ) -> RouteAccessGate {
            RouteAccessGate(paywall: .init(
                hasActiveEntitlement: { [weak self] in self?.hasAccess == true },
                register: { [weak self] route, freeRouteUsed, complete in
                    self?.attempts.append(Attempt(routeID: route.id, freeRouteUsed: freeRouteUsed, complete: complete))
                },
                restore: { [weak self] in self?.restoreResult ?? .unavailable }
            ), claimStore: claims)
        }
    }
}
