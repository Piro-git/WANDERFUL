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
    @Environment(\.buddyTalkClient) private var buddyTalkClient
    @Environment(RouteAccessGate.self) private var routeAccess: RouteAccessGate?
    @State private var openedRoute: OpenedRouteSuggestion?
    @State private var adjusting: RouteSuggestion?
    @State private var isLocatingFirstRoute = false
    /// Home in front of finished routes. They stay until a new plan replaces them.
    @State private var hasLeftResults = false
    @State private var couldNotTake = false
    @State private var servedTarget: UUID?
    /// The tours of a talk in front of it, on the big map.
    @State private var showsTalkMap = false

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

                case .suggestionsReady where talks.isOpen ? !showsTalkMap : session.isOpen || hasLeftResults: start

                // Buddy says himself what did not work, and the talk goes on.
                case .noRoutes, .recoverableError, .cancelled:
                    if talks.isOpen { start } else { recovery }

                case .understanding, .resolvingLocations, .generatingRoutes, .preparingSuggestions:
                    GeneratingRouteView(planner: planner)
                        .transition(.opacity)

                case let .awaitingClarification(clarification):
                    PlanningClarificationView(
                        clarification: clarification,
                        onSubmit: planner.submitClarification,
                        onCancel: planner.cancelGeneration,
                        onEditPrompt: talks.isOpen ? planner.reset : editRequest,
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
                        onStartOver: talks.isOpen ? closeTalkMap : startOver,
                        onOpenRoute: { talks.isOpen ? takeFromTalk($0.suggestion.route) : take($0) },
                        onLeave: talks.isOpen ? closeTalkMap : leaveResults,
                        onEditRequest: { if talks.isOpen { closeTalkMap() } else { session.resume(prompt: planner.prompt) } },
                        onAdjust: editClient == nil ? nil : { adjusting = $0 },
                        onDaysChange: { replace($0, with: $1) },
                        outing: talks.isOpen ? talkOuting : targetOuting,
                        onTake: { talks.isOpen ? takeFromTalk($0.route) : takeIntoOuting($0) },
                        isInTalk: talks.isOpen,
                        chosen: talks.chosen?.id,
                        onChoose: talks.choose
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
                                onChange: { replace(opened.suggestion, with: $0) })
            }
        }
        .fullScreenCover(item: $adjusting) { suggestion in
            RouteEditorView(route: suggestion.route, client: editClient, language: languageController.language) { route in
                replace(suggestion, with: route)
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
            talks.language = language
        }
        .onChange(of: planner.phase) { if talks.isOpen { tellBuddy() } }
        .onChange(of: talks.request) { _, request in if let request { serve(request) } }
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

    /// A plan that did not work out.
    @ViewBuilder private var recovery: some View {
        switch planner.state {
        case let .noRoutes(recovery): page(recovery, .noRoutes)
        case let .recoverableError(recovery): page(recovery, .error)
        case let .cancelled(recovery): page(recovery, .cancelled)
        default: EmptyView()
        }
    }

    private func page(_ recovery: PlannerViewModel.PlanningRecovery, _ presentation: PlanningRecoveryPresentation) -> some View {
        PlanningRecoveryView(recovery: recovery, presentation: presentation, onRetry: planner.retryGeneration, onEditPrompt: editRequest, onClose: startOver)
            .transition(.opacity)
    }

    /// Home, the plan sheet in front of it, or a talk with Buddy.
    @ViewBuilder private var start: some View {
        if talks.isOpen {
            BuddyTalkView(talk: talks, outing: talkOuting, isTaken: isTalkTourTaken, language: languageController.language, onShowMap: showTalkTour, onClose: closeTalk)
                .subscriptionFailureAlert(routeAccess)
                .transition(.opacity)
        } else if session.isOpen {
            PlanSheetView(
                session: session,
                locationService: makeStartFromHereLocationProvider?(),
                outing: outingNote,
                onPlan: startPlanning,
                onClose: closePlanSheet
            )
            .transition(.opacity)
        } else {
            HomeView(session: session, readyRoutes: readyRoutes, onReturnToRoutes: { hasLeftResults = false }, onTalk: { openTalk(nil) })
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
        guard !target.isTalk else { return openTalk(outing) }
        talks.close()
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

    // MARK: Talking it over

    private var talks: BuddyTalkModel { appModel.talks }
    private var talkOuting: Outing? { talks.current?.outing.flatMap { appModel.outings.outing($0) } }

    /// The picked tour lies in the trip just as it is.
    private var isTalkTourTaken: Bool {
        guard let chosen = talks.chosen, talkOuting?.tours.contains(where: { $0.id == chosen.id }) == true else { return false }
        return appModel.savedRoute(chosen.id).map { $0.path == chosen.path && $0.stagesID == chosen.stagesID } ?? false
    }

    private func openTalk(_ outing: Outing?) {
        talks.client = buddyTalkClient ?? BackendBuddyTalkClient.standard
        talks.editClient = editClient
        talks.language = languageController.language
        session.isOpen = false
        showsTalkMap = false
        // Finished routes of another wish wait on Home.
        hasLeftResults = true
        talks.open(outing, tours: outing?.tours.compactMap { appModel.savedRoute($0.id) } ?? [])
    }

    private func closeTalk() {
        let outing = appModel.outings.target?.outing
        talks.close()
        showsTalkMap = false
        appModel.outings.target = nil
        // Back to the trip it was opened from.
        if let outing { appModel.outings.opening = outing }
    }

    private func closeTalkMap() { showsTalkMap = false }

    private func showTalkTour(_ route: TrailRoute) {
        if planner.suggestions.contains(where: { $0.route.id == route.id }) { showsTalkMap = true }
        else { openedRoute = OpenedRouteSuggestion(suggestion: RouteSuggestion(route: route, explanation: route.dynamicResearchExplanation ?? ""), researchPresentation: nil) }
    }

    /// What came out of the planning goes back into the talk.
    private func tellBuddy() {
        switch planner.state {
        case let .suggestionsReady(success):
            showsTalkMap = false
            talks.built(success.suggestions.map(\.route))
        case let .noRoutes(recovery), let .recoverableError(recovery):
            let reason = recovery.messageIsLocalized ? recovery.message : PlanningLocalizedCopy.string(recovery.message, locale: languageController.language.locale)
            planner.reset()
            talks.notBuilt((isGerman ? "Das hat noch nicht geklappt. " : "That didn’t work yet. ") + reason)
        case .cancelled: planner.reset()
        default: break
        }
    }

    private func serve(_ request: BuddyTalkModel.Request) {
        switch request.kind {
        case .build:
            guard let plan = talks.current?.plan else { return }
            let language = languageController.language, draft = PlanDraft(plan, profile: appModel.hikingProfile, language: language)
            startPlanning(.init(prompt: draft.prompt(here: "", language: language), routeType: draft.shape, plannedStart: draft.plannedStart))
        case let .take(route):
            if let routeAccess { routeAccess.open(route) { takeFromTalk(route) } } else { takeFromTalk(route) }
        case let .changed(old, route):
            if let suggestion = planner.suggestions.first(where: { $0.route.id == old }) { planner.replaceRoute(of: suggestion.id, with: route) }
            Task { await appModel.updateSavedTour(route) }
        }
    }

    /// The tour goes into its trip. A talk that began on Home gets a trip of its own.
    private func takeFromTalk(_ route: TrailRoute) {
        guard let talk = talks.current else { return }
        var route = route
        route.plannedStartAt = route.plannedStartAt ?? planner.plannedStartAt
        Task {
            if appModel.savedRoute(route.id) != nil { await appModel.updateSavedTour(route) }
            guard let outing = talkOuting?.id ?? newOuting(for: route, plan: talk.plan), await appModel.put(route, into: outing, day: 0) else {
                couldNotTake = true
                return
            }
            talks.attach(to: outing)
            talks.close()
            showsTalkMap = false
            leaveResults()
            appModel.outings.opening = outing
        }
    }

    private func newOuting(for route: TrailRoute, plan: TalkPlan) -> UUID? {
        let title = [plan.title, plan.area].first { !$0.isEmpty } ?? RouteLocalizedCopy(route: route, language: languageController.language).headline
        return appModel.outings.create(title: title, area: plan.area.isEmpty ? nil : plan.area, firstDay: plan.firstDay, dayCount: route.hikingDayCount ?? 1)?.id
    }

    /// A route that was changed by hand, wherever it is shown.
    private func replace(_ suggestion: RouteSuggestion, with route: TrailRoute) {
        planner.replaceRoute(of: suggestion.id, with: route)
        talks.replace(suggestion.route.id, with: route)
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
