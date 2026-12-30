#if DEBUG && targetEnvironment(simulator)
import SwiftUI

/// Offline visual QA only. This entry point cannot be compiled into a device
/// build, enable a product feature, plan a route or change an owner's storage.
struct TrailBuddyReviewView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    let screen: String
    let route: TrailRoute
    @State private var onboardingComplete = false
    @State private var reviewStart: Date? = TrailBuddyReviewView.weatherStart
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
                let step = OnboardingView.Step(rawValue: String(screen.dropFirst(11))) ?? .welcome
                OnboardingView(isComplete: $onboardingComplete,
                    initialDraft: OnboardingUITestStart.draft(for: step),
                    initialStep: step,
                    account: step == .account ? (account, AppleAccountAuthenticator()) : nil)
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
        case _ where OutingReview.screens.contains(screen): OutingReview(screen: screen)
        case "profile", "about", "privacy", "help": ProfilePreferencesView()
        case "trail-profile":
            HikingProfileEditorView(profile: HikingPreferenceProfileV1()) { _ in true }
        case "trail-profile-summary":
            ScrollView {
                HikingProfileSummaryView(profile: HikingPreferenceProfileV1(
                    defaultActivity: .hiking,
                    comfortableOuting: .durationMinutes(minimum: 60, maximum: 120),
                    preferredRouteShape: .loop,
                    requestedExperiences: [.viewpoints, .forest],
                    softAvoidances: [.steepClimbs]
                )).padding()
            }
        case "account":
            NavigationStack { AccountView(store: account, authenticator: AppleAccountAuthenticator()) }
        case "language": AppLanguageSelectionView()
        case "buddy": BuddyReviewSheet()
        case "plan-sentence", "plan-words", "plan-place", "plan-date", "plan-shape": PlanSheetReview(screen: screen)
        case "wait": WaitReview()
        case "flow-question", "flow-loop": PlanFlowReview(prompt: screen == "flow-loop" ? "15 km Rundwanderung ab Ilsenburg" : "12 km loop")
        case "compare", "compare-open": CompareReview(isOpen: screen == "compare-open")
        case "editor", "editor-changed", "editor-refused", "editor-working": EditorReview(screen: screen)
        case "editor-list":
            if let route = ReviewRoutes.routes.first {
                RouteStopListView(model: RouteEditorModel(route: route, client: RouteEditFixture(), language: languageController.language), photos: [:])
            }
        case "preparation": HikePreparationView(route: route)
        case "preparation-weather":
            HikePreparationView(route: route,
                                context: .make(forecast: weatherFixture, dark: nil, timeZone: nil,
                                               distanceKM: route.distanceKilometers),
                                offersOnlineSuggestions: true)
        case "copilot": NavigationStack { RouteEditAIView(route: route) }
        case "offline": RouteOfflinePreparationView(route: route, savedRoutes: appModel.savedRoutes)
        case "paywall": PremiumPaywallView()
        case "stays", "stays-details", "wishes", "research-stops", "research-web", "photo-source": DynamicEvidenceUITestView()
        case "detail":
            if let route = ReviewRoutes.routes.first { NavigationStack { RouteDetailView(route: route) } }
        case "terrain-entry": NavigationStack { RouteDetailView(route: route) }
        default:
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: TrailSpacing.section) {
                        card
                    }.padding(TrailSpacing.page)
                }
                .background(screen == "conditions-unavailable" || screen == "weather-tile" ? theme.valleyBottom : theme.mint)
                .navigationTitle("Offline UI fixture")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    @ViewBuilder private var card: some View {
        let fixture = ResearchPresentationPreviewFixtures.complete
        switch screen {
        case "weather": RouteWeatherCard(route: route, start: .constant(nil), client: ReviewWeatherProvider())
        case "weather-tile":
            RouteBeforeYouGoSection(route: route, copy: RouteLocalizedCopy(route: route, language: .english),
                                    showsWeather: true, forecast: weatherFixture,
                                    conditions: nil, showsConditionsCheck: false, daylight: nil,
                                    onWeather: {}, onConditions: {})
        case "weather-loaded":
            Text("Synthetic offline forecast fixture").font(.caption)
            RouteWeatherCard(route: route, start: $reviewStart, client: ReviewWeatherProvider(),
                             initialForecast: weatherFixture)
        case "conditions": RouteLocalConditionsView(conditions: nil)
        case "conditions-unavailable":
            let now = Date.now
            let unavailable = RouteLocalConditions(
                schemaVersion: 1, checkedAt: now.ISO8601Format(), expiresAt: now.addingTimeInterval(3600).ISO8601Format(),
                visitTime: nil, scope: "route_corridor", coverage: "partial",
                sources: [.init(id: "regional-coverage", name: "Other local sources", url: nil, authority: "unknown",
                                checkedAt: now.ISO8601Format(), state: "not_checked", reason: "no_reviewed_adapter")],
                notices: [], blockingNoticeIds: [], limitations: [])
            RouteBeforeYouGoSection(route: route, copy: RouteLocalizedCopy(route: route, language: languageController.language),
                                    showsWeather: false, forecast: nil, conditions: unavailable, showsConditionsCheck: true,
                                    daylight: nil, onWeather: {}, onConditions: {})
            RouteLocalConditionsView(conditions: unavailable)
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
    private static let weatherStart = Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 / 3600).rounded(.up) * 3600 + 3600)

    private var weatherFixture: RouteWeather {
        ReviewWeatherProvider.make(start: Self.weatherStart, durationHours: route.durationHours)
    }
}

/// The waiting screen with a planner that never finishes.
private struct WaitReview: View {
    @State private var planner = UITestLaunchComposition.resolve()?.planner ?? PlannerViewModel()
    var body: some View {
        GeneratingRouteView(planner: planner)
            .task { planner.startPlanning(prompt: "Rundwanderung ab Ilsenburg, 15 km, mit Wasser und Aussicht") }
    }
}

/// The real flow with a request already on its way.
private struct PlanFlowReview: View {
    let prompt: String
    @State private var planner = UITestLaunchComposition.resolve()?.planner ?? PlannerViewModel()
    var body: some View {
        PlanFlowView(planner: planner).task { planner.startPlanning(prompt: prompt) }
    }
}

private struct CompareReview: View {
    let isOpen: Bool
    @State private var opened: OpenedRouteSuggestion?
    var body: some View {
        NavigationStack {
            RouteSuggestionsView(prompt: "Rundwanderung ab Ilsenburg, 15 km, mit Wasser und Aussicht",
                                 suggestions: Array(ReviewRoutes.suggestions.prefix(2)), notice: nil, onStartOver: {},
                                 onOpenRoute: { opened = $0 }, onLeave: {}, onEditRequest: {}, onAdjust: { _ in }, startsOpen: isOpen)
                .navigationDestination(item: $opened) { RouteDetailView(route: $0.suggestion.route) }
        }
    }
}

private struct PlanSheetReview: View {
    let screen: String
    @State private var session = PlanSession()
    var body: some View {
        PlanSheetView(session: session, onPlan: { _ in }, onClose: {})
            .task {
                session.draft.setDistance(15)
                session.draft.toggleWish(.water)
                session.draft.toggleWish(.viewpoint)
                session.draft.plannedStart = Date.now.addingTimeInterval(86_400 * 3)
                switch screen {
                case "plan-words": session.describe()
                case "plan-place": session.draft.shape = .pointToPoint; session.tapTogether(start: .place)
                case "plan-date": session.tapTogether(start: .here); session.activeToken = .date
                case "plan-shape": session.tapTogether(start: .here); session.activeToken = .shape
                default: session.tapTogether(start: .here)
                }
            }
    }
}

/// Every pose, look and drawing on one page.
private struct BuddyReviewSheet: View {
    @Environment(TrailTheme.self) private var theme
    private let items: [WanderfulItemImage.Item] = [.wood, .water, .view, .quiet, .coat, .bottle, .boot, .aid, .pot, .power, .sun, .food, .light, .tent, .map]
    private let poses: [BuddyPose] = [.wave, .map, .walk, .jump, .oops]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                    ForEach(poses, id: \.self) { BuddyView(pose: $0, motion: $0 == .walk ? .walking : .lively) }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                    ForEach(BuddyPreset.allCases, id: \.self) { preset in
                        VStack { BuddyView(look: preset.look); BuddyAvatar(look: preset.look) }
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8)) {
                    ForEach(items, id: \.self) { WanderfulItemImage($0, size: 38) }
                }
                Button("Route planen") {}.buttonStyle(.sun)
                Button("Anpassen") {}.buttonStyle(.quietLip)
            }
            .padding()
        }
        .background(theme.mint)
    }
}

/// Keep time changes in the simulator review isolated from the real WeatherKit client.
private struct ReviewWeatherProvider: RouteWeatherProviding {
    func forecast(route: TrailRoute, start: Date) async throws -> RouteWeather {
        Self.make(start: start, durationHours: route.durationHours)
    }

    static func make(start: Date, durationHours: Double) -> RouteWeather {
        let now = Date.now
        let points = RouteWeatherPlan.sampleFractions.map { fraction in
            let arrival = RouteWeatherPlan.arrival(fraction: fraction, start: start, durationHours: durationHours)
            return RouteWeather.Point(fraction: fraction, latitude: 50, longitude: 10, arrivalAt: arrival,
                                      conditions: reviewConditions(arrival, index: Int(fraction * durationHours)))
        }
        return RouteWeather(
            state: .available, plannedStartAt: start, durationHours: durationHours, checkedAt: now,
            windowEnd: start.addingTimeInterval(durationHours * 3600),
            source: .init(serviceName: "Apple Weather",
                          legalPageURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!,
                          markLightURL: URL(string: "https://weatherkit.apple.com/assets/branding/combined-mark-light.png")!,
                          markDarkURL: URL(string: "https://weatherkit.apple.com/assets/branding/combined-mark-dark.png")!),
            hours: (0...Int(durationHours)).map { index in
                let hour = start.addingTimeInterval(Double(index) * 3600)
                let fraction = RouteWeatherPlan.pointFraction(forHourStarting: hour, start: start, durationHours: durationHours)
                return RouteWeather.TripHour(pointFraction: fraction, conditions: reviewConditions(hour, index: index))
            },
            points: points,
            daylight: .init(sunrise: start.addingTimeInterval(-3 * 3600), sunset: start.addingTimeInterval(8 * 3600)),
            updatedAt: now.addingTimeInterval(-1800), expiresAt: now.addingTimeInterval(3600))
    }

    private static func reviewConditions(_ date: Date, index: Int) -> RouteWeather.Conditions {
        RouteWeather.Conditions(date: date, temperatureC: 8 + Double(index) * 1.5, precipitationChance: index == 3 ? 0.6 : 0.1,
                                precipitationMm: index == 3 ? 1.2 : 0, precipitation: index == 3 ? .rain : .none,
                                windKmh: 22, gustKmh: 34, uvIndex: 3, symbolName: index == 3 ? "cloud.rain" : "cloud.sun")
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
