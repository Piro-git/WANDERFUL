import Foundation
import Observation

#if canImport(SuperwallKit)
import SuperwallKit
#endif

/// Planning and route cards stay free. Opening a planned route can trigger a
/// paywall through the Superwall campaign for `personal_route_preview`.
@MainActor
@Observable
final class RouteAccessGate {
    static let placement = "personal_route_preview"

    enum Failure: Equatable {
        case paywallUnavailable
    }

    enum PresentationResult {
        case granted
        case dismissed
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
            TrailRoute, @escaping @MainActor (PresentationResult) -> Void
        ) -> Void
        let restore: @MainActor () async -> RestoreResult
    }

    var isEnforced: Bool { paywall != nil }
    var failure: Failure?
    var isPresenting: Bool { activeAttempt != nil }

    private let paywall: Paywall?
    private var activeAttempt: UUID?
    @ObservationIgnored private var pendingRetry: (() -> Void)?

    convenience init(publicAPIKey: String? = SuperwallConfiguration.publicAPIKey(),
                     isAutomation: Bool = SuperwallConfiguration.isAutomation()) {
        #if canImport(SuperwallKit)
        if let publicAPIKey, !isAutomation {
            Superwall.configure(apiKey: publicAPIKey, options: SuperwallConfiguration.options())
            self.init(paywall: Self.superwallPaywall)
            return
        }
        #endif
        self.init(paywall: nil)
    }

    init(paywall: Paywall?) {
        self.paywall = paywall
    }

    static func unenforced() -> RouteAccessGate {
        RouteAccessGate(paywall: nil)
    }

    func open(_ route: TrailRoute, onGranted: @escaping @MainActor @Sendable () -> Void) {
        guard !isPresenting else { return }
        cancelRetry()
        guard let paywall, !paywall.hasActiveEntitlement() else {
            onGranted()
            return
        }

        let attempt = UUID()
        activeAttempt = attempt
        paywall.register(route) { [weak self] result in
            guard let self, self.activeAttempt == attempt else { return }
            self.activeAttempt = nil
            switch result {
            case .granted:
                onGranted()
            case .dismissed:
                break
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

    #if canImport(SuperwallKit)
    private static var superwallPaywall: Paywall {
        Paywall(
            hasActiveEntitlement: { hasActiveSuperwallEntitlement() },
            register: { route, complete in
                let handler = PaywallPresentationHandler()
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
                            complete(.dismissed)
                        }
                    }
                }
                // Superwall calls the feature block for purchases, valid skips and non-gated dismissals.
                Superwall.shared.register(
                    placement: placement,
                    params: ["route_type": route.routeType.rawValue, "distance_km": route.distanceKilometers],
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
        return entitlements.contains { entitlement in
            entitlement.isActive && entitlement.isRevoked != true &&
                (entitlement.expiresAt.map { $0 > now } ?? true)
        }
    }
    #endif
}
