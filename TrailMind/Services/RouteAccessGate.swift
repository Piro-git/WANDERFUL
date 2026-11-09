import Foundation
import Observation

#if canImport(SuperwallKit)
import SuperwallKit
#endif

/// Opening a planned route is the paywalled moment. Planning and the route cards stay
/// free, so people see their own routes (with photos) before they are asked to pay.
///
/// Whether a paywall appears is decided by the Superwall campaign for
/// `personal_route_preview`: a gated paywall opens the route only after a purchase or
/// with an active subscription; without a matching campaign the route opens directly.
@MainActor
@Observable
final class RouteAccessGate {
    static let placement = "personal_route_preview"

    enum Failure: Equatable {
        /// The paywall could not be loaded, for example while offline.
        case paywallUnavailable
    }

    /// False when Superwall is disabled, unconfigured, or under UI automation.
    let isEnforced: Bool
    var failure: Failure?
    private(set) var isPresenting = false
    private var pendingRetry: (() -> Void)?

    #if canImport(SuperwallKit)
    private var activeHandler: PaywallPresentationHandler?
    #endif

    init(publicAPIKey: String? = SuperwallConfiguration.publicAPIKey(),
         isAutomation: Bool = SuperwallConfiguration.isAutomation()) {
        #if canImport(SuperwallKit)
        if let publicAPIKey, !isAutomation {
            Superwall.configure(apiKey: publicAPIKey)
            isEnforced = true
        } else {
            isEnforced = false
        }
        #else
        isEnforced = false
        #endif
    }

    static func unenforced() -> RouteAccessGate {
        RouteAccessGate(publicAPIKey: nil, isAutomation: true)
    }

    func open(_ route: TrailRoute, onGranted: @escaping @MainActor @Sendable () -> Void) {
        guard isEnforced else {
            onGranted()
            return
        }
        guard !isPresenting else { return }
        failure = nil
        pendingRetry = { [weak self] in self?.open(route, onGranted: onGranted) }

        #if canImport(SuperwallKit)
        isPresenting = true
        let handler = PaywallPresentationHandler()
        handler.onError { [weak self] _ in
            Task { @MainActor in self?.finish(failure: .paywallUnavailable) }
        }
        handler.onSkip { [weak self] _ in
            Task { @MainActor in self?.finish(failure: nil) }
        }
        handler.onDismiss { [weak self] _, _ in
            Task { @MainActor in self?.finish(failure: nil) }
        }
        activeHandler = handler
        Superwall.shared.register(
            placement: Self.placement,
            params: ["route_type": route.routeType.rawValue, "distance_km": route.distanceKilometers],
            handler: handler
        ) { @Sendable [weak self] in
            Task { @MainActor in
                self?.finish(failure: nil)
                onGranted()
            }
        }
        #else
        onGranted()
        #endif
    }

    func retry() {
        let retry = pendingRetry
        failure = nil
        retry?()
    }

    private func finish(failure: Failure?) {
        isPresenting = false
        #if canImport(SuperwallKit)
        activeHandler = nil
        #endif
        if let failure { self.failure = failure }
    }
}
