import SwiftUI
import UIKit

struct PlanFlowView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(\.makeStartFromHereLocationProvider) private var makeStartFromHereLocationProvider
    @State private var planner: PlannerViewModel
    @State private var session = PlanSession()
    @State private var hasPreparedSession = false
    @Environment(\.routeEditClient) private var routeEditClient
    @State private var openedRoute: OpenedRouteSuggestion?
    @State private var adjusting: RouteSuggestion?
    @State private var isLocatingFirstRoute = false
    /// Home in front of finished routes. They stay until a new plan replaces them.
    @State private var hasLeftResults = false
    @State private var couldNotTake = false
    @State private var servedTarget: UUID?

    #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
    private let ownerAcceptancePrompt: String?
    @State private var hasStartedOwnerAcceptance = false
    #endif

    init(planner: PlannerViewModel = PlannerViewModel()) {
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        let selected = ProcessInfo.processInfo.environment["WANDERFUL_OWNER_ACCEPTANCE_CASE"]
        let publicPrompt: String? = switch selected {
        case "ilsenburg": "Plan an approximately 15 km hiking loop from Ilsenburg with viewpoints"
        case "innsbruck": "Plan an approximately 10 km hiking loop from Innsbruck with viewpoints"
        default: nil
        }
        ownerAcceptancePrompt = OwnerPhoneTestConfiguration.load() == nil ? nil : publicPrompt
        // Same live provider factories and UI, with no saved personal profile in the public test.
        _planner = State(initialValue: ownerAcceptancePrompt == nil ? planner : PlannerViewModel())
        #else
        _planner = State(initialValue: planner)
        #endif
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TrailBackground()

                switch planner.state {
                case .idle, .editing: start

                case .suggestionsReady where session.isOpen || hasLeftResults: start

                case .understanding, .resolvingLocations, .generatingRoutes, .preparingSuggestions:
                    GeneratingRouteView(planner: planner)
                        .transition(.opacity)

                case let .awaitingClarification(clarification):
                    PlanningClarificationView(
                        clarification: clarification,
                        onSubmit: planner.submitClarification,
                        onCancel: planner.cancelGeneration,
                        onEditPrompt: editRequest,
                        onPlanOneDay: planOneDayAction
                    )
                    .id(clarification.id)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))

                case let .suggestionsReady(success):
                    RouteSuggestionsView(
                        prompt: success.originalPrompt,
                        suggestions: success.suggestions,
                        notice: success.notice,
                        researchContext: success.researchContext,
                        understanding: success.understanding,
                        startNote: success.startNote,
                        closerStart: success.closerStart,
                        onPlanFrom: planFromCloserStart,
                        onStartOver: startOver,
                        onOpenRoute: take,
                        onLeave: leaveResults,
                        onEditRequest: { session.resume(prompt: planner.prompt) },
                        onAdjust: editClient == nil ? nil : { adjusting = $0 },
                        onDaysChange: { planner.replaceRoute(of: $0.id, with: $1) },
                        outing: targetOuting,
                        onTake: takeIntoOuting
                    )
                    .transition(.opacity)

                case let .noRoutes(recovery):
                    PlanningRecoveryView(
                        recovery: recovery,
                        presentation: .noRoutes,
                        onRetry: planner.retryGeneration,
                        onEditPrompt: editRequest,
                        onClose: startOver
                    )
                    .transition(.opacity)

                case let .recoverableError(recovery):
                    PlanningRecoveryView(
                        recovery: recovery,
                        presentation: .error,
                        onRetry: planner.retryGeneration,
                        onEditPrompt: editRequest,
                        onClose: startOver
                    )
                    .transition(.opacity)

                case let .cancelled(recovery):
                    PlanningRecoveryView(
                        recovery: recovery,
                        presentation: .cancelled,
                        onRetry: planner.retryGeneration,
                        onEditPrompt: editRequest,
                        onClose: startOver
                    )
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .smooth, value: planner.phase)
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: session.isOpen)
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: hasLeftResults)
            .navigationDestination(item: $openedRoute) { opened in
                RouteDetailView(route: opened.suggestion.route, researchPresentation: opened.researchPresentation,
                                plannedStartAt: planner.plannedStartAt,
                                onChange: { planner.replaceRoute(of: opened.suggestion.id, with: $0) })
            }
        }
        .fullScreenCover(item: $adjusting) { suggestion in
            RouteEditorView(route: suggestion.route, client: editClient, language: languageController.language) { route in
                planner.replaceRoute(of: suggestion.id, with: route)
                adjusting = nil
            } onClose: { adjusting = nil }
        }
        .sheet(isPresented: Binding(
            get: { planner.needsOnlinePlanningConsent },
            set: { if !$0 { planner.dismissOnlinePlanningConsent() } }
        )) {
            OnlinePlanningPermissionSheet {
                session.isOpen = false
                planner.resumeAfterOnlinePlanningConsent()
            }
        }
        .onChange(of: languageController.language, initial: true) { _, language in
            planner.interfaceLanguage = language
        }
        .overlay(alignment: .top) {
            if isLocatingFirstRoute {
                FirstRouteLocatingBadge()
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        // Also when the outing opens this tab for the first time.
        .onChange(of: appModel.outings.target, initial: true) { _, target in
            guard let target, target.id != servedTarget else { return }
            servedTarget = target.id
            planTour(for: target)
        }
        .alert(isGerman ? "Tour nicht gesichert" : "Tour not saved", isPresented: $couldNotTake) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(isGerman ? "Öffne die Tour und leg sie von dort in den Ausflug." : "Open the tour and add it to the trip from there.")
        }
        .task {
            if !hasPreparedSession {
                hasPreparedSession = true
                session.draft = PlanDraft(profile: appModel.hikingProfile)
            }
            await startPendingFirstRoute()
        }
        // A changed Trail Profile shapes the next wish, never one that is being written.
        .onChange(of: appModel.hikingProfile) { _, profile in
            if session.isUntouched { session.draft = PlanDraft(profile: profile) }
        }
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        .task {
            guard !hasStartedOwnerAcceptance, let ownerAcceptancePrompt else { return }
            hasStartedOwnerAcceptance = true
            startPlanning(ownerAcceptancePrompt)
        }
        #endif
    }

    /// Home, or the plan sheet in front of it.
    @ViewBuilder private var start: some View {
        if session.isOpen {
            PlanSheetView(
                session: session,
                locationService: makeStartFromHereLocationProvider?(),
                outing: outingNote,
                onPlan: startPlanning,
                onClose: closePlanSheet
            )
            .transition(.opacity)
        } else {
            HomeView(session: session, readyRoutes: readyRoutes, onReturnToRoutes: { hasLeftResults = false })
                .transition(.opacity)
        }
    }

    private var isGerman: Bool { languageController.language == .german }

    // MARK: Planning for an outing

    private var targetOuting: Outing? { appModel.outings.target.flatMap { appModel.outings.outing($0.outing) } }

    private func planTour(for target: OutingsModel.Target) {
        guard let outing = appModel.outings.outing(target.outing) else { return }
        hasPreparedSession = true
        openedRoute = nil
        planner.plannedStartAt = nil
        planner.reset()
        hasLeftResults = false
        session.clear(profile: appModel.hikingProfile)
        let draft = target.isWholeTrip ? OutingPlan.wholeTrip(of: outing, profile: appModel.hikingProfile)
            : OutingPlan.day(target.day, of: outing, profile: appModel.hikingProfile, route: appModel.savedRoute)
        session.open(draft, suggestedPlace: OutingPlan.suggestedPlace(of: outing))
    }

    /// Says which outing and which of its days the tour is for.
    private var outingNote: String? {
        guard let target = appModel.outings.target, let outing = targetOuting else { return nil }
        guard outing.dayCount > 1 else { return outing.title }
        let words = OutingWords(language: languageController.language)
        return "\(outing.title): " + (target.isWholeTrip ? words.allDays(of: outing) : words.numberedDay(target.day, of: outing))
    }

    /// Taking a tour keeps it: it is among the saved ones from now on, also after the app was closed.
    private func take(_ opened: OpenedRouteSuggestion) {
        openedRoute = opened
        let route = opened.suggestion.route
        Task { await appModel.keep(route, start: planner.plannedStartAt) }
    }

    /// The chosen tour goes straight to its day, and the outing opens.
    private func takeIntoOuting(_ suggestion: RouteSuggestion) {
        guard let target = appModel.outings.target else { return }
        var route = suggestion.route
        route.plannedStartAt = route.plannedStartAt ?? planner.plannedStartAt
        Task {
            if await appModel.put(route, into: target.outing, day: target.day) {
                leaveResults()
                appModel.outings.opening = target.outing
            } else {
                couldNotTake = true
            }
        }
    }

    private var editClient: (any RouteEditServing)? { routeEditClient ?? BackendRouteEditClient.standard }

    private var readyRoutes: [TrailRoute] {
        guard case let .suggestionsReady(success) = planner.state else { return [] }
        return success.suggestions.map(\.route)
    }

    private func leaveResults() {
        appModel.outings.target = nil
        hasLeftResults = true
        session.clear(profile: appModel.hikingProfile)
    }

    private func startPlanning(_ prompt: String) {
        hasLeftResults = false
        withAnimation(reduceMotion ? nil : .smooth) {
            planner.interfaceLanguage = languageController.language
            planner.startPlanning(prompt: prompt)
        }
    }

    private func planFromCloserStart(_ start: ResearchRouteStart) {
        hasLeftResults = false
        withAnimation(reduceMotion ? nil : .smooth) {
            planner.interfaceLanguage = languageController.language
            planner.startPlanning(from: start)
        }
    }

    /// Offered only while the request's own words made it a multi-day tour.
    private var planOneDayAction: (() -> Void)? {
        guard planner.canPlanOneDayInstead else { return nil }
        return { planner.planOneDayInstead() }
    }

    /// The plan sheet's request: a sentence, and what was tapped rather than written.
    private func startPlanning(_ request: PlanSession.Request) {
        hasLeftResults = false
        withAnimation(reduceMotion ? nil : .smooth) {
            planner.interfaceLanguage = languageController.language
            planner.plannedStartAt = request.plannedStart
            planner.startPlanning(prompt: request.prompt, pinnedStart: request.start, routeType: request.routeType)
            // The sheet has done its part. It stays only while permission is still being asked.
            session.isOpen = planner.needsOnlinePlanningConsent
        }
    }

    private func editRequest() {
        session.resume(prompt: planner.prompt)
        planner.editRequest()
    }

    private func closePlanSheet() {
        session.isOpen = false
        appModel.outings.target = nil
        // Closing after an edit leaves the finished request behind.
        if planner.isEditing { planner.reset() }
    }

    private func startOver() {
        appModel.outings.target = nil
        planner.plannedStartAt = nil
        hasLeftResults = false
        planner.reset()
        session.clear(profile: appModel.hikingProfile)
    }

    private func startPlanningFromHere(_ prompt: String, start: LocationCandidate) {
        withAnimation(reduceMotion ? nil : .smooth) {
            planner.interfaceLanguage = languageController.language
            planner.startPlanning(prompt: prompt, pinnedStart: start)
        }
    }

    /// Plans the wish from the end of onboarding once. "Near me" reads the position
    /// once, like From here; without it the planner asks where the route should start.
    private func startPendingFirstRoute() async {
        guard let firstRoute = appModel.pendingFirstRoute else { return }
        appModel.pendingFirstRoute = nil
        switch firstRoute.start {
        case let .place(name):
            startPlanning(firstRoute.prompt(startName: name))
        case .nearMe:
            isLocatingFirstRoute = true
            let locationService = makeStartFromHereLocationProvider?() ?? CoreLocationCurrentLocationService()
            let start = try? await locationService.currentStart()
            isLocatingFirstRoute = false
            guard !Task.isCancelled else { return }
            if let start {
                startPlanningFromHere(firstRoute.prompt(startName: start.name), start: start)
            } else {
                startPlanning(firstRoute.wish)
            }
        }
    }
}

private struct FirstRouteLocatingBadge: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(theme.meadowText)
            Text("Finding your start…")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(theme.surface, in: Capsule())
        .shadow(color: theme.cardShadow, radius: 10, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.firstRoute.locating")
    }
}
