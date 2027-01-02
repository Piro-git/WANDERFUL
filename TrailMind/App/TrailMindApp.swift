import SwiftUI

@main
struct TrailMindApp: App {
    @AppStorage("hasCompletedTrailMindOnboarding") private var hasCompletedOnboarding = false
    @State private var theme = TrailTheme()
    @State private var appModel: AppModel
    @State private var productionPlanner: PlannerViewModel
    @State private var premiumAccess: PremiumAccessStore
    @State private var routeAccess: RouteAccessGate
    @State private var languageController: AppLanguageController
    @State private var buddyLook: BuddyLookStore
    @State private var sessionStartup = TrailMindSessionStartupState()
    #if DEBUG
    private let stagingProofComposition:
        StagingProofLaunchComposition?
    #endif
    #if DEBUG && targetEnvironment(simulator)
    @State private var hasCompletedUITestOnboarding = false
    private let uiTestComposition: UITestLaunchComposition?
    #endif
    private let gpxService = DefaultGPXService()

    init() {
        let resolvedAppModel: AppModel
        #if DEBUG
        let stagingProofComposition =
            StagingProofLaunchComposition.resolve()
        self.stagingProofComposition = stagingProofComposition
        #if targetEnvironment(simulator)
        let uiTestComposition = UITestLaunchComposition.resolve()
        self.uiTestComposition = uiTestComposition
        resolvedAppModel =
            stagingProofComposition?.appModel ??
            uiTestComposition?.appModel ??
            Self.makeProductionAppModel()
        #else
        resolvedAppModel =
            stagingProofComposition?.appModel ??
            Self.makeProductionAppModel()
        #endif
        #else
        resolvedAppModel = Self.makeProductionAppModel()
        #endif
        _appModel = State(initialValue: resolvedAppModel)
        #if DEBUG && targetEnvironment(simulator)
        if uiTestComposition != nil && ProcessInfo.processInfo.arguments.contains("--trailmind-ui-language-onboarding") {
            // Isolated test defaults make the production root start at language selection.
            let suite = "com.trailmind.ui-tests.language-onboarding"
            let defaults = UserDefaults(suiteName: suite)!
            defaults.removePersistentDomain(forName: suite)
            _languageController = State(initialValue: AppLanguageController(defaults: defaults))
        } else {
            _languageController = State(initialValue: AppLanguageController())
        }
        #else
        _languageController = State(initialValue: AppLanguageController())
        #endif
        #if DEBUG && targetEnvironment(simulator)
        if uiTestComposition != nil {
            // UI tests start with an undressed Buddy and never touch the stored one.
            let suite = "com.trailmind.ui-tests.buddy"
            let defaults = UserDefaults(suiteName: suite)!
            defaults.removePersistentDomain(forName: suite)
            _buddyLook = State(initialValue: BuddyLookStore(defaults: defaults))
        } else {
            _buddyLook = State(initialValue: BuddyLookStore())
        }
        #else
        _buddyLook = State(initialValue: BuddyLookStore())
        #endif
        let look = _buddyLook.wrappedValue
        #if DEBUG && targetEnvironment(simulator)
        let offersSharing = uiTestComposition == nil
        #else
        let offersSharing = true
        #endif
        if offersSharing {
            resolvedAppModel.sharedOutings = SharedOutingsModel.make(outings: resolvedAppModel.outings, savedRoutes: resolvedAppModel.savedRoutes) { look.look }
        }
        #if DEBUG && targetEnvironment(simulator)
        _premiumAccess = State(
            initialValue: uiTestComposition?.premiumAccess ??
                PremiumAccessFactory.makeProduction()
        )
        _routeAccess = State(
            initialValue: uiTestComposition == nil ? RouteAccessGate() : .unenforced()
        )
        #else
        _premiumAccess = State(initialValue: PremiumAccessFactory.makeProduction())
        _routeAccess = State(initialValue: RouteAccessGate())
        #endif
        _productionPlanner = State(
            initialValue: PlannerViewModel(
                hikingProfileProvider: { [weak resolvedAppModel] in
                    resolvedAppModel?.hikingProfile
                },
                allowsOnlinePlanning: {
                    #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
                    if OwnerNativeHTTPProbeView.shouldWithholdRouteUI { return true }
                    #endif
                    return OnlinePlanningConsent.isGranted()
                }
            )
        )
    }

    private static func makeProductionAppModel() -> AppModel {
        let preferencesStore = UserPreferencesStore()
        return AppModel(
            preferences: preferencesStore.load(),
            preferencesStore: preferencesStore,
            hikingProfileStore: LocalHikingPreferenceProfileStoreV1(),
            hikingProfileSyncClient: HikingPreferenceProfileSyncFactoryV1.make()
        )
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
                if OwnerNativeHTTPProbeView.shouldWithholdRouteUI {
                    OwnerNativeHTTPProbeView(planner: productionPlanner, appModel: appModel)
                } else {
                    rootView
                }
                #else
                rootView
                #endif
            }
            .environment(theme)
            .environment(appModel)
            .environment(premiumAccess)
            .environment(routeAccess)
            .environment(languageController)
            .environment(buddyLook)
            .environment(\.locale, languageController.language.locale)
            #if canImport(SuperwallKit)
            .onChange(of: languageController.language) { _, language in
                SuperwallConfiguration.updateLanguage(language)
            }
            #endif
            .tint(theme.forestBright)
            // A friend's link waits until onboarding is done.
            .onOpenURL { url in _ = appModel.sharedOutings?.open(url) }
            #if DEBUG && (WANDERFUL_PRIVATE_OWNER || WANDERFUL_PRIVATE_RESEARCH_OWNER)
            .task {
                await exportOwnerPublicKeyIfRequested()
            }
            #endif
            .task {
                await premiumAccess.start()
            }
            .task {
                async let hikingProfileLoad: Void = appModel.loadHikingProfileStateIfNeeded()
                if sessionStartup.claimGPXRecovery() {
                    async let savedRoutesLoad: Void = appModel.savedRoutes.loadIfNeeded()
                    async let abandonedExportRecovery: Bool = gpxService.recoverAbandonedExports()
                    _ = await (savedRoutesLoad, abandonedExportRecovery, hikingProfileLoad)
                } else {
                    async let savedRoutesLoad: Void = appModel.savedRoutes.loadIfNeeded()
                    _ = await (savedRoutesLoad, hikingProfileLoad)
                }
            }
        }
    }

    #if DEBUG && (WANDERFUL_PRIVATE_OWNER || WANDERFUL_PRIVATE_RESEARCH_OWNER)
    /// Operator-only launch action; exports public enrollment material, never the device secret.
    private func exportOwnerPublicKeyIfRequested() async {
        guard ProcessInfo.processInfo.arguments.contains("--wanderful-export-owner-public-key"),
              let configuration = OwnerAccessConfiguration.load() else { return }
        do {
            let directory = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true
            )
            let destination = directory.appendingPathComponent("OwnerPublicKey.json")
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            let client = OwnerAccessClient(configuration: configuration)
            let publicKey = try await client.exportEnrollmentPublicKey()
            let data = try JSONEncoder().encode(publicKey)
            try data.write(to: destination, options: .atomic)
        } catch {
            // No raw keychain or transport errors enter device logs.
            // An absent export means enrollment must not proceed.
        }
    }
    #endif

    @ViewBuilder
    private var rootView: some View {
        #if DEBUG
        if let stagingProofComposition {
            StagingProofHostView(
                composition: stagingProofComposition
            )
        } else {
            #if targetEnvironment(simulator)
            if let uiTestComposition {
                if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-language-onboarding") {
                    productionRootView
                } else {
                Group {
                    switch uiTestComposition.startDestination {
                    case .onboarding:
                        if hasCompletedUITestOnboarding {
                            AppShellView(
                                planner: uiTestComposition.planner
                            )
                        } else {
                            OnboardingView(
                                isComplete:
                                    $hasCompletedUITestOnboarding
                            )
                        }
                    case .onboardingLoading:
                        SuperwallOnboardingLoadingView()
                    case .appShell:
                        if let marker = ProcessInfo.processInfo.arguments.firstIndex(of: "--trailbuddy-review-screen"),
                           ProcessInfo.processInfo.arguments.indices.contains(marker + 1) {
                            TrailBuddyReviewView(screen: ProcessInfo.processInfo.arguments[marker + 1], route: uiTestComposition.guidanceRoute)
                        } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-variants") {
                            ResearchVariantsUITestView()
                        } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-evidence") {
                            DynamicEvidenceUITestView()
                        } else {
                            AppShellView(planner: uiTestComposition.planner)
                                .environment(\.makeStartFromHereLocationProvider, uiTestComposition.makeStartFromHereLocationProvider)
                        }
                    case .routeGuidance:
                        RouteGuidanceView(
                            route: uiTestComposition.guidanceRoute,
                            dependencies: uiTestComposition.guidanceDependencies
                        )
                    }
                }
                .environment(\.routeEditClient, RouteEditFixture())
                .environment(\.buddyTalkClient, BuddyTalkFixture())
                .environment(\.dynamicTypeSize, uiTestComposition.dynamicTypeSize)
                .environment(\.buddyMovesFreely, ProcessInfo.processInfo.arguments.contains("--trailmind-ui-motion"))
                .preferredColorScheme(uiTestComposition.colorScheme)
                .environment(
                    \.routeGuidanceDependencies,
                    uiTestComposition.guidanceDependencies
                )
                }
            } else {
                productionRootView
            }
            #else
            productionRootView
            #endif
        }
        #else
        productionRootView
        #endif
    }

    @ViewBuilder
    private var productionRootView: some View {
        if !appModel.isHikingProfileStateLoaded {
            HikingProfileLaunchLoadingView()
        } else if !languageController.hasChosenLanguage {
            AppLanguageSelectionView(initialLanguage: languageController.language)
        } else if hasCompletedOnboarding {
            AppShellView(planner: productionPlanner)
        } else {
            SuperwallOnboardingHost(
                isComplete: $hasCompletedOnboarding
            )
        }
    }
}

private struct HikingProfileLaunchLoadingView: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.brandFill, theme.brandFillBright],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ProgressView()
                .tint(theme.onBrandProgress)
                .accessibilityLabel("Loading your Trail Profile")
        }
    }
}

struct TrailMindSessionStartupState: Equatable {
    private(set) var hasClaimedGPXRecovery = false

    mutating func claimGPXRecovery() -> Bool {
        guard !hasClaimedGPXRecovery else { return false }
        hasClaimedGPXRecovery = true
        return true
    }
}

enum AppTab: Hashable, CaseIterable {
    case plan
    case saved
    case profile
}

struct AppShellView: View {
    @Environment(\.buddyMovesFreely) private var movesFreely
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(AppModel.self) private var appModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab
    @AppStorage(OnlinePlanningConsent.storageKey) private var onlinePlanningConsentVersion = 0
    private let planner: PlannerViewModel

    init(planner: PlannerViewModel = PlannerViewModel(), startsOn tab: AppTab = .plan) {
        self.planner = planner
        _selectedTab = State(initialValue: tab)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(title("Plan", "Planen"), systemImage: "map.fill", value: AppTab.plan) {
                PlanFlowView(planner: planner).modifier(QuietWhenHidden(isShown: selectedTab == .plan && movesFreely))
            }
            .accessibilityIdentifier("tab.plan")
            Tab(title("Trips", "Ausflüge"), systemImage: "backpack.fill", value: AppTab.saved) {
                SavedRoutesView().modifier(QuietWhenHidden(isShown: selectedTab == .saved && movesFreely))
            }
            .accessibilityIdentifier("tab.saved")
            Tab(title("Profile", "Profil"), systemImage: "person.fill", value: AppTab.profile) {
                ProfilePreferencesView().modifier(QuietWhenHidden(isShown: selectedTab == .profile && movesFreely))
            }
            .accessibilityIdentifier("tab.profile")
        }
        .tint(theme.meadowText)
        .onAppear {
            appModel.outings.loadIfNeeded()
            appModel.talks.loadIfNeeded()
        }
        // What was said about a trip goes when the trip goes.
        .onChange(of: appModel.outings.outings.map(\.id)) { _, ids in appModel.talks.prune(keeping: Set(ids)) }
        .task(id: scenePhase == .active) { if scenePhase == .active { await appModel.sharedOutings?.refresh() } }
        .sheet(item: Binding(get: { appModel.sharedOutings?.followed }, set: { appModel.sharedOutings?.followed = $0 })) { followed in
            if let shared = appModel.sharedOutings { JoinOutingSheet(link: followed.token, shared: shared) }
        }
        // An outing asks for a tour on the Plan tab; the finished tour leads back to it.
        .onChange(of: appModel.outings.target) { _, target in if target != nil { selectedTab = .plan } }
        .onChange(of: appModel.outings.opening) { _, outing in if outing != nil { selectedTab = .saved } }
        .onChange(of: onlinePlanningConsentVersion) { _, _ in
            planner.onlinePlanningConsentDidChange()
        }
    }

    private func title(_ english: String, _ german: String) -> String {
        languageController.language == .german ? german : english
    }
}

/// Tabs stay alive in the background. Buddy rests there.
private struct QuietWhenHidden: ViewModifier {
    let isShown: Bool
    func body(content: Content) -> some View { content.environment(\.buddyMovesFreely, isShown) }
}
