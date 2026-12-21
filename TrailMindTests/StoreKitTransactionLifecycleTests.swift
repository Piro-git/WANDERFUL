import StoreKit
import StoreKitTest
import XCTest
@testable import TrailMind

@MainActor
final class StoreKitTransactionLifecycleTests: XCTestCase {
    private let weeklyProductIdentifier = "test.app.wanderful.premium.weekly"

    func testVerifiedStoreKitPurchaseIsGrantedFinishedAndRemovedAfterExpiration() async throws {
        #if targetEnvironment(simulator)
        let session = try makeSession()
        defer { session.clearTransactions() }
        let purchased = try await buyProduct(in: session)
        let unfinishedBeforeRefresh = await unfinishedTransactionIDs()
        XCTAssertTrue(unfinishedBeforeRefresh.contains(purchased.id))

        let store = PremiumAccessStore(
            configuration: premiumConfiguration,
            storefront: StoreKitPremiumStorefront(),
            cache: InMemoryPremiumEntitlementCache()
        )
        addTeardownBlock { @MainActor in store.stop() }

        await store.start()

        XCTAssertTrue(store.hasPremiumAccess)
        let unfinishedAfterPurchase = await unfinishedTransactionIDs()
        XCTAssertTrue(unfinishedAfterPurchase.isEmpty)

        try session.expireSubscription(productIdentifier: weeklyProductIdentifier)
        try await waitForStoreKitExpiration(of: purchased)
        await store.reload()

        XCTAssertFalse(store.hasPremiumAccess)
        XCTAssertEqual(store.accessState, .expired)
        let unfinishedAfterExpiration = await unfinishedTransactionIDs()
        XCTAssertTrue(unfinishedAfterExpiration.isEmpty)
        #endif
    }

    func testVerifiedRevocationIsProcessedAndFinishedWithoutGrantingAccess() async throws {
        #if targetEnvironment(simulator)
        let session = try makeSession()
        defer { session.clearTransactions() }
        let purchased = try await buyProduct(in: session)
        let transaction = try XCTUnwrap(
            session.allTransactions().first { UInt64($0.identifier) == purchased.id }
        )
        try session.refundTransaction(identifier: transaction.identifier)

        let store = PremiumAccessStore(
            configuration: premiumConfiguration,
            storefront: StoreKitPremiumStorefront(),
            cache: InMemoryPremiumEntitlementCache()
        )
        addTeardownBlock { @MainActor in store.stop() }
        await store.start()

        XCTAssertFalse(store.hasPremiumAccess)
        XCTAssertEqual(store.accessState, .revoked)
        let unfinishedAfterRevocation = await unfinishedTransactionIDs()
        XCTAssertTrue(unfinishedAfterRevocation.isEmpty)
        #endif
    }

    // SKTestSession can finish mutating the local catalog before StoreKit's
    // async sequences reflect the change. Verify the fixture independently,
    // then allow the app exactly one reload to remove access.
    private func waitForStoreKitExpiration(of purchase: Transaction) async throws {
        let products = try await Product.products(for: [purchase.productID])
        let subscription = try XCTUnwrap(products.first?.subscription)
        let deadline = ContinuousClock.now.advanced(by: .seconds(8))
        repeat {
            let statuses = try await subscription.status
            let expired = statuses.contains { status in
                guard status.state == .expired, case let .verified(transaction) = status.transaction else { return false }
                return transaction.originalID == purchase.originalID
            }
            if expired {
                var entitled = false
                for await result in Transaction.currentEntitlements {
                    if case let .verified(transaction) = result, transaction.originalID == purchase.originalID {
                        entitled = true
                        break
                    }
                }
                if !entitled { return }
            }
            try await Task.sleep(for: .milliseconds(50))
        } while ContinuousClock.now < deadline
        XCTFail("StoreKit did not report the test purchase as expired and remove it from current entitlements.")
    }

    private var premiumConfiguration: WanderfulPremiumConfiguration {
        WanderfulPremiumConfiguration(
            weeklyProductIdentifier: weeklyProductIdentifier,
            annualProductIdentifier: "test.app.wanderful.premium.annual",
            privacyPolicyURL: URL(string: "https://local.storekit.test/privacy")!,
            termsOfUseURL: URL(string: "https://local.storekit.test/terms")!
        )
    }

    private func unfinishedTransactionIDs() async -> [UInt64] {
        var identifiers: [UInt64] = []
        for await result in Transaction.unfinished {
            if case let .verified(transaction) = result {
                identifiers.append(transaction.id)
            }
        }
        return identifiers
    }

    private func buyProduct(in session: SKTestSession) async throws -> Transaction {
        try await session.buyProduct(identifier: weeklyProductIdentifier)
    }

    private func makeSession() throws -> SKTestSession {
        let session = try SKTestSession(configurationFileNamed: "Wanderful")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }
}
