#if DEBUG && targetEnvironment(simulator)
import SwiftUI

/// Offline visual QA only. This entry point cannot be compiled into a device
/// build, enable a product feature, plan a route or change an owner's storage.
struct TrailBuddyReviewView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    let screen: String
    let route: TrailRoute
    @State private var onboardingComplete = false
    private let account = AccountStore(service: ReviewAccountService(), storage: ReviewAccountStorage())

    init(screen: String, route: TrailRoute) {
        self.screen = screen
        self.route = route
        URLProtocol.registerClass(ReviewOfflineProtocol.self)
    }

    var body: some View {
        Group {
            if screen == "onboarding-loading" {
                SuperwallOnboardingLoadingView()
            } else if screen == "onboarding-recovery" {
                OnboardingRecoveryView {}
            } else if screen.hasPrefix("onboarding-") {
                OnboardingView(isComplete: $onboardingComplete,
                    initialStep: OnboardingView.Step(rawValue: String(screen.dropFirst(11))) ?? .welcome)
            } else {
                destination
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trailbuddy.review." + screen)
        .task {
            if screen == "saved" { await appModel.savedRoutes.save(route) }
        }
    }

    @ViewBuilder private var destination: some View {
        switch screen {
        case "saved", "saved-empty": SavedRoutesView()
        case "profile", "about", "privacy", "help": ProfilePreferencesView()
        case "trail-profile":
            HikingProfileEditorView(profile: HikingPreferenceProfileV1()) { _ in true }
        case "account":
            NavigationStack { AccountView(store: account, authenticator: AppleAccountAuthenticator()) }
        case "language": AppLanguageSelectionView()
        case "preparation": HikePreparationView(route: route)
        case "copilot": NavigationStack { RouteEditAIView(route: route) }
        case "offline": RouteOfflinePreparationView(route: route, savedRoutes: appModel.savedRoutes)
        case "paywall": PremiumPaywallView()
        case "stays", "wishes", "research-stops": DynamicEvidenceUITestView()
        case "terrain-entry": NavigationStack { RouteDetailView(route: route) }
        default:
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: TrailSpacing.section) {
                        card
                    }.padding(TrailSpacing.page)
                }
                .background(theme.mint)
                .navigationTitle("Offline UI fixture")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    @ViewBuilder private var card: some View {
        let fixture = ResearchPresentationPreviewFixtures.complete
        switch screen {
        case "weather": RouteWeatherCard(route: route)
        case "conditions": RouteLocalConditionsView(conditions: nil)
        case "research-fit": WhyThisRouteFitsView(reasons: fixture.fitReasons)
        case "research-highlights": VerifiedResearchHighlightsView(highlights: fixture.highlights)
        case "research-limitations": RouteResearchLimitationsView(limitations: ResearchPresentationPreviewFixtures.partial.limitations)
        case "research-summary": RouteResearchEvidenceSummaryView(summary: fixture.evidenceSummary)
        case "research-clarification":
            ResearchClarificationContextView(presentation: ResearchClarificationPresentation(
                title: "One detail before planning", rationale: "Synthetic offline clarification fixture", questions: ["Where would you like to start?"]))
        default: Text("Synthetic offline fixture")
        }
    }
}

private nonisolated final class ReviewOfflineProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

private struct ReviewAccountStorage: AccountSessionStoring {
    nonisolated func load() throws -> WanderfulAccountSession? { nil }
    nonisolated func save(_ session: WanderfulAccountSession) throws {}
    nonisolated func clear() throws {}
}
private struct ReviewAccountService: AccountServicing {
    func signIn(_ credential: AppleAccountCredential) async throws -> WanderfulAccountSession { throw AccountServiceError.rejected }
    func signOut(session: WanderfulAccountSession) async throws { throw AccountServiceError.rejected }
    func deleteAccount(session: WanderfulAccountSession, reauthentication: AppleAccountCredential) async throws { throw AccountServiceError.rejected }
}
#endif
