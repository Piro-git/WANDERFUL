import Foundation
import Observation

#if canImport(SuperwallKit)
import SuperwallKit
#endif

/// Planning and route cards stay free. The first route someone opens without an
/// active entitlement is free for good, including Route Guidance; it is remembered
/// by its `TrailRoute.id`. Opening any other route can trigger a paywall through
/// the Superwall campaign for `personal_route_preview`.
@MainActor
@Observable
final class RouteAccessGate {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    static let placement = "personal_route_preview"

    enum Failure: Equatable {
        case paywallUnavailable
    }

    enum PresentationResult {
        case granted
        case dismissed
        case retryPrices
        case unavailable
    }

    enum RestoreResult: Equatable {
        case restored
        case noActivePurchase
        case unavailable
    }

    struct Paywall {
        let hasActiveEntitlement: @MainActor () -> Bool
        let register: @MainActor (
            TrailRoute, _ freeRouteUsed: Bool, @escaping @MainActor (PresentationResult) -> Void
        ) -> Void
        let restore: @MainActor () async -> RestoreResult
    }

    var isEnforced: Bool { paywall != nil }
    var failure: Failure?
    var isPresenting: Bool { activeAttempt != nil }
    /// The route that was opened for free, once it is known.
    private(set) var claimedRouteID: UUID?

    private let paywall: Paywall?
    private let claimStore: any FreeRouteClaimStoring
    private var hasLoadedClaim = false
    private var activeAttempt: UUID?
    @ObservationIgnored private var pendingRetry: (() -> Void)?

    convenience init(publicAPIKey: String? = SuperwallConfiguration.publicAPIKey(),
                     isAutomation: Bool = SuperwallConfiguration.isAutomation()) {
        #if canImport(SuperwallKit)
        if let publicAPIKey, !isAutomation {
            Superwall.configure(apiKey: publicAPIKey, options: SuperwallConfiguration.launchOptions)
            self.init(paywall: Self.superwallPaywall, claimStore: KeychainFreeRouteClaimStore())
            return
        }
        #endif
        self.init(paywall: nil, claimStore: InMemoryFreeRouteClaimStore())
    }

    init(paywall: Paywall?, claimStore: any FreeRouteClaimStoring) {
        self.paywall = paywall
        self.claimStore = claimStore
        // Without a paywall every route opens, so the free route is never read or claimed.
        if paywall != nil { _ = loadClaimIfNeeded() }
    }

    static func unenforced() -> RouteAccessGate {
        RouteAccessGate(paywall: nil, claimStore: InMemoryFreeRouteClaimStore())
    }

    /// True while the paywall is enforced and the free route is still unused.
    var offersFreeRoute: Bool {
        guard let paywall, hasLoadedClaim, claimedRouteID == nil else { return false }
        return !paywall.hasActiveEntitlement()
    }

    func open(_ route: TrailRoute, onGranted: @escaping @MainActor @Sendable () -> Void) {
        guard !isPresenting else { return }
        cancelRetry()
        guard let paywall, !paywall.hasActiveEntitlement() else {
            onGranted()
            return
        }
        if opensAsFreeRoute(route) {
            onGranted()
            return
        }

        let attempt = UUID()
        activeAttempt = attempt
        paywall.register(route, claimedRouteID != nil) { [weak self] result in
            guard let self, self.activeAttempt == attempt else { return }
            self.activeAttempt = nil
            switch result {
            case .granted:
                onGranted()
            case .dismissed:
                break
            case .retryPrices:
                // The user explicitly requested another presentation. Never start a purchase.
                self.open(route, onGranted: onGranted)
            case .unavailable:
                if paywall.hasActiveEntitlement() {
                    onGranted()
                } else {
                    self.pendingRetry = { [weak self] in self?.open(route, onGranted: onGranted) }
                    self.failure = .paywallUnavailable
                }
            }
        }
    }

    /// Opens the claimed route again, or claims this one when none is claimed yet.
    /// An unreadable or unsavable claim falls back to the paywall, so a storage
    /// failure never hands out a second free route.
    private func opensAsFreeRoute(_ route: TrailRoute) -> Bool {
        guard loadClaimIfNeeded() else { return false }
        if let claimedRouteID { return claimedRouteID == route.id }
        guard case .success = claimStore.saveClaimedRouteID(route.id) else { return false }
        claimedRouteID = route.id
        return true
    }

    private func loadClaimIfNeeded() -> Bool {
        guard !hasLoadedClaim else { return true }
        guard case let .success(routeID) = claimStore.loadClaimedRouteID() else { return false }
        claimedRouteID = routeID
        hasLoadedClaim = true
        return true
    }

    func retry() {
        let retry = pendingRetry
        cancelRetry()
        retry?()
    }

    func cancelRetry() {
        failure = nil
        pendingRetry = nil
    }

    func restorePurchases() async -> RestoreResult {
        guard let paywall else { return .unavailable }
        return await paywall.restore()
    }

    static func paywallParams(for route: TrailRoute, freeRouteUsed: Bool) -> [String: Any] {
        var params: [String: Any] = [
            "route_type": route.routeType.rawValue,
            "distance_km": route.distanceKilometers,
            "free_route_used": freeRouteUsed,
            "activity": route.activity.rawValue
        ]
        // A missing provider ascent can also produce zero when no elevation data exists.
        let hasKnownZeroAscent = route.elevationGainMeters == 0 && route.path.count >= 2 &&
            route.path.allSatisfy { $0.elevationMeters?.isFinite == true }
        if route.elevationGainMeters > 0 || hasKnownZeroAscent {
            params["ascent_m"] = route.elevationGainMeters
        }
        if route.durationHours > 0, let minutes = Int(exactly: (route.durationHours * 60).rounded()) {
            params["duration_min"] = minutes
        }
        if let shape = PaywallRouteShape.encode(route.path) {
            params["route_shape"] = shape
        }
        return params
    }

    #if canImport(SuperwallKit)
    private final class PriceRetry {
        nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

        var requested = false
    }

    private static var superwallPaywall: Paywall {
        Paywall(
            hasActiveEntitlement: { hasActiveSuperwallEntitlement() },
            register: { route, freeRouteUsed, complete in
                let handler = PaywallPresentationHandler()
                let retry = PriceRetry()
                handler.onCustomCallback { callback in
                    guard callback.name == "wanderful_retry_prices" else { return .failure() }
                    await MainActor.run { retry.requested = true }
                    return .success()
                }
                // The SDK delivers presentation callbacks on the main queue, in order.
                handler.onError { _ in
                    MainActor.assumeIsolated { complete(.unavailable) }
                }
                handler.onDismiss { info, result in
                    MainActor.assumeIsolated {
                        // A non-gated paywall that fails to load still opens the route
                        // through the feature block.
                        if info.closeReason == .webViewFailedToLoad, info.featureGatingBehavior == .gated {
                            complete(.unavailable)
                        } else if result == .declined, info.featureGatingBehavior == .gated,
                                  info.closeReason != .forNextPaywall {
                            // Wait until the old paywall has closed before requesting a fresh one.
                            complete(retry.requested ? .retryPrices : .dismissed)
                        }
                    }
                }
                // Superwall calls the feature block for purchases, valid skips and non-gated dismissals.
                Superwall.shared.register(
                    placement: placement,
                    params: paywallParams(for: route, freeRouteUsed: freeRouteUsed),
                    handler: handler
                ) {
                    MainActor.assumeIsolated { complete(.granted) }
                }
            },
            restore: {
                let sdk = Superwall.shared
                // Someone whose Premium is already active is never told a restore failed.
                guard sdk.configurationStatus != .failed else {
                    return hasActiveSuperwallEntitlement() ? .restored : .unavailable
                }
                let result = await sdk.restorePurchases()
                if hasActiveSuperwallEntitlement() { return .restored }

                guard sdk.configurationStatus == .configured else { return .unavailable }
                switch result {
                case .restored, .failed(nil): return .noActivePurchase
                case .failed: return .unavailable
                }
            }
        )
    }

    private static func hasActiveSuperwallEntitlement() -> Bool {
        // The SDK loads its last subscription status from disk during configuration.
        guard case let .active(entitlements) = Superwall.shared.subscriptionStatus else { return false }
        let now = Date()
        return entitlements.contains { grantsPremium($0, now: now) }
    }

    static func grantsPremium(_ entitlement: Entitlement, now: Date) -> Bool {
        guard entitlement.id == "wanderful_premium",
              entitlement.isActive, entitlement.isRevoked != true else { return false }
        // An active billing grace period can extend beyond the normal renewal date.
        if entitlement.isInGracePeriod == true { return true }
        return entitlement.expiresAt.map { $0 > now } ?? true
    }
    #endif
}
