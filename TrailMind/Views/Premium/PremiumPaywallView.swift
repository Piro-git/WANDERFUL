import StoreKit
import SwiftUI
import UIKit

struct PremiumInvitationView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(PremiumAccessStore.self) private var premiumAccess
    let route: TrailRoute

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Your route is ready", systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(theme.meadowText)

            Text("You planned a verified route first. Explore Wanderful Premium only if it feels useful now.")
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                premiumAccess.presentPremium(after: route)
            } label: {
                Label("Explore Premium", systemImage: "sparkles")
                    .font(.wanderfulRowTitle)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.meadowText)
            .foregroundStyle(theme.surface)
            .accessibilityHint("Opens optional subscription choices")
            .accessibilityIdentifier("premium.entry")
        }
        .wanderfulCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("premium.invitation")
    }
}

struct SuperwallSubscriptionControlsView: View {
    private enum Operation {
        case restoring
        case managing
    }

    let routeAccess: RouteAccessGate
    @State private var operation: Operation?
    @State private var feedback: LocalizedStringKey?

    var body: some View {
        Button("Restore purchases", systemImage: "arrow.clockwise") {
            Task { await restorePurchases() }
        }
        .disabled(operation != nil)
        .accessibilityIdentifier("premium.profile.restore")

        Button("Manage subscription", systemImage: "rectangle.and.pencil.and.ellipsis") {
            Task { await manageSubscription() }
        }
        .disabled(operation != nil)
        .accessibilityHint("Opens Apple's subscription management sheet")
        .accessibilityIdentifier("premium.profile.manage")

        if operation == .restoring {
            ProgressView("Restoring…")
        } else if let feedback {
            Text(feedback)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("premium.profile.feedback")
        }
    }

    private func restorePurchases() async {
        guard operation == nil else { return }
        operation = .restoring
        feedback = nil
        defer { operation = nil }

        switch await routeAccess.restorePurchases() {
        case .restored: feedback = "Premium access restored."
        case .noActivePurchase: feedback = "No active Premium purchase was found."
        case .unavailable: feedback = "Purchases could not be restored. Check your connection and try again."
        }
    }

    private func manageSubscription() async {
        guard operation == nil else { return }
        operation = .managing
        feedback = nil
        defer { operation = nil }

        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive && $0.keyWindow != nil }
        guard let scene else {
            feedback = "Subscription settings couldn’t open. Try again."
            return
        }

        do {
            try await AppStore.showManageSubscriptions(in: scene)
        } catch {
            feedback = "Subscription settings couldn’t open. Try again."
        }
    }
}

struct PremiumSubscriptionControlsView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(PremiumAccessStore.self) private var premiumAccess
    @State private var showManageSubscriptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(accessLabel, systemImage: accessSymbol)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.ink)
                .accessibilityIdentifier("premium.profile.status")

            Button("Restore purchases", systemImage: "arrow.clockwise") {
                Task { await premiumAccess.restorePurchases() }
            }
            .disabled(premiumAccess.restoreState == .restoring)
            .accessibilityIdentifier("premium.profile.restore")

            Button("Manage subscription", systemImage: "rectangle.and.pencil.and.ellipsis") {
                showManageSubscriptions = true
            }
            .accessibilityIdentifier("premium.profile.manage")

            if case let .failed(message) = premiumAccess.restoreState {
                Text(LocalizedStringKey(message))
                    .font(.caption)
                    .foregroundStyle(theme.warning)
                    .accessibilityIdentifier("premium.profile.restoreError")
            }
        }
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
    }

    private var accessLabel: LocalizedStringKey {
        switch premiumAccess.accessState {
        case .active: "Premium access is active"
        case .gracePeriod: "Premium access is in a billing grace period"
        case .cachedOffline: "Premium was verified previously; connect to confirm access"
        case .billingRetry: "App Store billing needs attention"
        case .expired: "Premium subscription expired"
        case .revoked: "Premium purchase was revoked"
        case .upgraded: "Premium moved to another subscription plan"
        case .loading: "Checking Premium access…"
        case .inactive, .unavailable, .disabled: "No active Premium subscription"
        }
    }

    private var accessSymbol: String {
        premiumAccess.hasPremiumAccess ? "checkmark.seal.fill" : "sparkles"
    }
}

struct PremiumPaywallView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(PremiumAccessStore.self) private var premiumAccess
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var showManageSubscriptions = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: TrailSpacing.section) {
                    hero
                    principles
                    products
                    purchaseStatus
                    accountControls
                    renewalDisclosure
                    legalLinks
                }
                .padding(TrailSpacing.page)
            }
            .background(theme.mint)
            .scrollIndicators(.hidden)
            .navigationTitle("Wanderful Premium")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") {
                        premiumAccess.dismissPaywall()
                        dismiss()
                    }
                    .accessibilityIdentifier("premium.close")
                }
            }
            .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        }
        .interactiveDismissDisabled(false)
        .accessibilityIdentifier("premium.paywall")
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            WanderfulMascot().frame(width: 82, height: 100)

            Text("Plan first. Decide after the value moment.")
                .font(.trailTitle)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text("Your route remains available whether or not you subscribe. Choose a plan only if Wanderful Premium is right for you.")
                .font(.body)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("premium.hero")
    }

    private var principles: some View {
        VStack(alignment: .leading, spacing: 14) {
            premiumPrinciple(
                symbol: "map.fill",
                title: "Guest-first planning",
                detail: "Plan and review a route before any purchase invitation appears."
            )
            premiumPrinciple(
                symbol: "checkmark.shield.fill",
                title: "Verified App Store access",
                detail: "Premium access is granted only after StoreKit verifies an active transaction."
            )
            premiumPrinciple(
                symbol: "slider.horizontal.3",
                title: "You stay in control",
                detail: "Restore purchases here, or manage and cancel through Apple."
            )
        }
        .wanderfulCard()
    }

    @ViewBuilder
    private var products: some View {
        if premiumAccess.products.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                Text("Loading App Store options…")
                    .font(.subheadline)
                    .foregroundStyle(theme.inkSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .wanderfulCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("premium.products.loading")
        } else {
            VStack(spacing: 14) {
                ForEach(premiumAccess.products) { product in
                    PremiumProductOption(product: product)
                }
            }
            .accessibilityIdentifier("premium.products")
        }
    }

    @ViewBuilder
    private var purchaseStatus: some View {
        switch premiumAccess.purchaseState {
        case let .purchasing(productIdentifier):
            Label(
                "Waiting for App Store confirmation…",
                systemImage: "hourglass"
            )
            .premiumStatusStyle(theme: theme)
            .accessibilityValue(productIdentifier)
            .accessibilityIdentifier("premium.purchase.processing")
        case .pending:
            Label(
                "Purchase pending approval. Premium will unlock only after the App Store confirms it.",
                systemImage: "clock.badge.questionmark"
            )
            .premiumStatusStyle(theme: theme)
            .accessibilityIdentifier("premium.purchase.pending")
        case .succeeded:
            Label("Premium access verified.", systemImage: "checkmark.seal.fill")
                .premiumStatusStyle(theme: theme)
                .accessibilityIdentifier("premium.purchase.success")
        case let .failed(message):
            Label(LocalizedStringKey(message), systemImage: "exclamationmark.triangle.fill")
                .premiumStatusStyle(theme: theme, isWarning: true)
                .accessibilityIdentifier("premium.purchase.error")
        case .idle:
            if let message = premiumAccess.statusMessage {
                Label(LocalizedStringKey(message), systemImage: "info.circle")
                    .premiumStatusStyle(theme: theme)
                    .accessibilityIdentifier("premium.status")
            }
        }
    }

    private var accountControls: some View {
        VStack(spacing: 4) {
            Button("Restore purchases", systemImage: "arrow.clockwise") {
                Task { await premiumAccess.restorePurchases() }
            }
            .disabled(premiumAccess.restoreState == .restoring)
            .accessibilityHint("Asks the App Store to resync past purchases")
            .accessibilityIdentifier("premium.restore")

            restoreStatus

            Button("Manage subscription", systemImage: "rectangle.and.pencil.and.ellipsis") {
                showManageSubscriptions = true
            }
            .accessibilityHint("Opens Apple's subscription management sheet")
            .accessibilityIdentifier("premium.manage")
        }
        .buttonStyle(.borderless)
        .font(.system(.subheadline, design: .rounded, weight: .bold))
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var restoreStatus: some View {
        switch premiumAccess.restoreState {
        case .restoring:
            ProgressView("Restoring…")
                .font(.caption)
                .accessibilityIdentifier("premium.restore.processing")
        case let .succeeded(foundAccess):
            Text(foundAccess ? LocalizedStringKey("Premium access restored.") : LocalizedStringKey("No active Premium purchase was found."))
                .font(.caption)
                .foregroundStyle(theme.inkSecondary)
                .accessibilityIdentifier("premium.restore.result")
        case let .failed(message):
            Text(LocalizedStringKey(message))
                .font(.caption)
                .foregroundStyle(theme.warning)
                .accessibilityIdentifier("premium.restore.error")
        case .idle:
            EmptyView()
        }
    }

    private var renewalDisclosure: some View {
        Text("Subscriptions automatically renew unless canceled at least 24 hours before the current period ends. Apple charges your Apple Account at confirmation or when your free trial ends. You can manage or cancel in App Store subscription settings.")
            .font(.caption)
            .foregroundStyle(theme.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("premium.renewalDisclosure")
    }

    @ViewBuilder
    private var legalLinks: some View {
        HStack(spacing: 22) {
            if let privacyPolicyURL = WanderfulPublicLinks.current.privacyPolicyURL(
                for: AppLanguage(interfaceLocale: locale)
            ) ?? premiumAccess.privacyPolicyURL {
                Link("Privacy Policy", destination: privacyPolicyURL)
                    .accessibilityIdentifier("premium.privacy")
            }
            if let termsOfUseURL = premiumAccess.termsOfUseURL {
                Link("Terms of Use", destination: termsOfUseURL)
                    .accessibilityIdentifier("premium.terms")
            }
        }
        .font(.caption.weight(.semibold))
        .frame(maxWidth: .infinity)
    }

    private func premiumPrinciple(
        symbol: String,
        title: String,
        detail: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.meadowText)
                .frame(width: 30, height: 30)
                .background(theme.mintSelected.opacity(0.7), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(title))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.ink)
                Text(LocalizedStringKey(detail))
                    .font(.caption)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PremiumProductOption: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(PremiumAccessStore.self) private var premiumAccess
    let product: PremiumProduct

    private var isPurchasing: Bool {
        premiumAccess.purchaseState == .purchasing(productIdentifier: product.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(product.displayName)
                        .font(.wanderfulRowTitle)
                        .foregroundStyle(theme.ink)
                    Text(product.description)
                        .font(.caption)
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 16)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(product.displayPrice)
                        .font(.wanderfulSection)
                        .foregroundStyle(theme.ink)
                    Text("per \(product.periodDescription)")
                        .font(.caption)
                        .foregroundStyle(theme.inkSecondary)
                }
            }

            if let offer = product.introductoryOffer, offer.isEligible {
                Text(introductoryDisclosure(offer))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.meadowText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("premium.offer.\(product.tier.rawValue)")
            }

            Button {
                Task { await premiumAccess.purchase(product) }
            } label: {
                if isPurchasing {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Text("Subscribe for \(product.displayPrice) per \(product.periodDescription)")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.meadowText)
            .foregroundStyle(theme.surface)
            .disabled(
                premiumAccess.purchaseState.isBusy ||
                    !premiumAccess.canMakePayments
            )
            .accessibilityIdentifier("premium.subscribe.\(product.tier.rawValue)")
        }
        .wanderfulCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("premium.product.\(product.tier.rawValue)")
    }

    private func introductoryDisclosure(
        _ offer: PremiumIntroductoryOffer
    ) -> String {
        let period = offer.periodCount == 1
            ? offer.periodDescription
            : "\(offer.periodCount) × \(offer.periodDescription)"
        switch offer.paymentMode {
        case .freeTrial:
            return "Eligible customers: \(period) free, then \(product.displayPrice) per \(product.periodDescription)."
        case .payAsYouGo:
            return "Eligible customers: \(offer.displayPrice) per \(offer.periodDescription) for \(offer.periodCount) periods, then \(product.displayPrice) per \(product.periodDescription)."
        case .payUpFront:
            return "Eligible customers: \(offer.displayPrice) for \(period), then \(product.displayPrice) per \(product.periodDescription)."
        }
    }
}

private extension PremiumPurchaseState {
    var isBusy: Bool {
        if case .purchasing = self { return true }
        return false
    }
}

private extension View {
    func premiumStatusStyle(
        theme: TrailTheme,
        isWarning: Bool = false
    ) -> some View {
        self
            .font(.caption)
            .foregroundStyle(isWarning ? theme.warning : theme.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}
