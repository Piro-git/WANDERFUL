import SwiftUI
import UIKit

struct PlanFlowView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(\.makeStartFromHereLocationProvider) private var makeStartFromHereLocationProvider
    @State private var planner: PlannerViewModel
    @State private var openedRoute: OpenedRouteSuggestion?
    @State private var isLocatingFirstRoute = false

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
                case .idle, .editing:
                    HomeView(
                        initialPrompt: planner.prompt,
                        automaticallyPresentsComposer: planner.isEditing,
                        routeTypeChoice: $planner.routeTypeChoice,
                        onPlan: startPlanning,
                        onPlanFromHere: startPlanningFromHere,
                        onPlanExample: startPlanningExample,
                        onDateChange: { planner.plannedStartAt = $0 },
                        initialPlannedStartAt: planner.plannedStartAt
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))

                case .understanding, .resolvingLocations, .generatingRoutes, .preparingSuggestions:
                    GeneratingRouteView(planner: planner)
                        .transition(.opacity)

                case let .awaitingClarification(clarification):
                    PlanningClarificationView(
                        clarification: clarification,
                        onSubmit: planner.submitClarification,
                        onCancel: planner.cancelGeneration,
                        onEditPrompt: planner.editRequest,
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
                        onStartOver: planner.reset,
                        onOpenRoute: { openedRoute = $0 }
                    )
                    .transition(.opacity.combined(with: .move(edge: .trailing)))

                case let .noRoutes(recovery):
                    PlanningRecoveryView(
                        recovery: recovery,
                        presentation: .noRoutes,
                        onRetry: planner.retryGeneration,
                        onEditPrompt: planner.editRequest
                    )
                    .transition(.opacity)

                case let .recoverableError(recovery):
                    PlanningRecoveryView(
                        recovery: recovery,
                        presentation: .error,
                        onRetry: planner.retryGeneration,
                        onEditPrompt: planner.editRequest
                    )
                    .transition(.opacity)

                case let .cancelled(recovery):
                    PlanningRecoveryView(
                        recovery: recovery,
                        presentation: .cancelled,
                        onRetry: planner.retryGeneration,
                        onEditPrompt: planner.editRequest
                    )
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .smooth, value: planner.phase)
            .navigationDestination(item: $openedRoute) { opened in
                RouteDetailView(route: opened.suggestion.route, researchPresentation: opened.researchPresentation,
                                plannedStartAt: planner.plannedStartAt)
            }
        }
        .sheet(isPresented: Binding(
            get: { planner.needsOnlinePlanningConsent },
            set: { if !$0 { planner.dismissOnlinePlanningConsent() } }
        )) {
            OnlinePlanningPermissionSheet(onAllow: planner.resumeAfterOnlinePlanningConsent)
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
        .task {
            await startPendingFirstRoute()
        }
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        .task {
            guard !hasStartedOwnerAcceptance, let ownerAcceptancePrompt else { return }
            hasStartedOwnerAcceptance = true
            startPlanning(ownerAcceptancePrompt)
        }
        #endif
    }

    private func startPlanning(_ prompt: String) {
        withAnimation(reduceMotion ? nil : .smooth) {
            planner.interfaceLanguage = languageController.language
            planner.startPlanning(prompt: prompt)
        }
    }

    private func planFromCloserStart(_ start: ResearchRouteStart) {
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

    private func startPlanningExample(_ prompt: String, routeType: TrailRouteType) {
        withAnimation(reduceMotion ? nil : .smooth) {
            planner.interfaceLanguage = languageController.language
            planner.startPlanning(prompt: prompt, routeType: routeType)
        }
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

struct HomeRouteExample: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let prompt: String
    let symbol: String

    var routeType: TrailRouteType = .loop
    var activity: ActivityType? = nil

    var icon: WanderfulIcon {
        if let activity { return WanderfulIcon(activity: activity) }
        return switch id {
        case "pointToPoint": .pointToPoint
        case "trailRun": .run
        case "bike": .bike
        default: .loop
        }
    }

    func displayTitle(for language: AppLanguage) -> String {
        guard language == .german else { return title }
        return switch id {
        case "loop":
            "15-km-Rundweg"
        case "pointToPoint":
            "Streckenwanderung"
        case "trailRun":
            "2-stündiger Trailrun"
        case "bike":
            "Radtour"
        default:
            title
        }
    }

    var needsDestination: Bool { routeType == .pointToPoint }

    func completedPrompt(start: String, destination: String) -> String? {
        let start = start.trimmingCharacters(in: .whitespacesAndNewlines)
        let destination = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !start.isEmpty, !needsDestination || !destination.isEmpty else { return nil }
        // Keep preferences after the location so the shipping parser can
        // distinguish the chosen place from requested features.
        let featureStart = prompt.range(of: " with ")?.lowerBound ?? prompt.endIndex
        let request = prompt[..<featureStart]
        let features = prompt[featureStart...]
        return needsDestination
            ? "\(request) from \(start) to \(destination)\(features)"
            : "\(request) around \(start)\(features)"
    }
}

struct HomeView: View {
    struct ComposerMode: Identifiable {
        let id = UUID()
        let startsListening: Bool
    }

    @Environment(\.makeStartFromHereLocationProvider) private var makeStartFromHereLocationProvider
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    let initialPrompt: String
    let automaticallyPresentsComposer: Bool
    @Binding var routeTypeChoice: TrailRouteType?
    let onPlan: (String) -> Void
    var onPlanFromHere: (String, LocationCandidate) -> Void = { _, _ in }
    var onPlanExample: (String, TrailRouteType) -> Void = { _, _ in }
    var onDateChange: (Date?) -> Void = { _ in }
    var initialPlannedStartAt: Date? = nil
    @State private var schedulesStart = false
    @State private var selectedStart = Date.now
    @State private var composerMode: ComposerMode?
    @State private var selectedExample: HomeRouteExample?
    @State private var isPlanningFromHere = false
    @State private var voiceLanguage = VoicePlanningLanguage.deviceDefault

    static let routeExamples = [
        HomeRouteExample(
            id: "loop",
            title: "15 km loop",
            prompt: "Plan a 15 km hiking loop",
            symbol: "arrow.trianglehead.2.clockwise.rotate.90"
        ),
        HomeRouteExample(
            id: "pointToPoint",
            title: "Point-to-point hike",
            prompt: "Plan a point-to-point hike",
            symbol: "point.bottomleft.forward.to.point.topright.scurvepath",
            routeType: .pointToPoint
        ),
        HomeRouteExample(
            id: "trailRun",
            title: "2-hour trail run",
            prompt: "Plan a 2 hour trail run loop",
            symbol: "figure.run"
        ),
        HomeRouteExample(
            id: "bike",
            title: "Bike route",
            prompt: "Plan a point-to-point bike route",
            symbol: "figure.outdoor.cycle",
            routeType: .pointToPoint
        )
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    header
                    HomeScene()
                }
                .background(alignment: .bottom) {
                    LinearGradient(colors: [theme.skyTop, theme.skyBottom], startPoint: .top, endPoint: .bottom)
                        .padding(.top, -600)
                }

                VStack(alignment: .leading, spacing: 0) {
                    promptCard
                        .padding(.top, -HomeScene.cardOverlap)
                    trustLine
                        .padding(.top, 12)

                    if let week = weekSummary {
                        sectionTitle(weekTitle)
                        weekStats(week)
                    }

                    if !recentSnapshots.isEmpty {
                        sectionTitle(recentTitle)
                        recentRoutes
                    }

                    sectionTitle(routeIdeasTitle)
                    routeIdeas
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 36)
                .background(alignment: .top) {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [theme.valleyTop, theme.valleyBottom], startPoint: .top, endPoint: .bottom)
                            .frame(height: 260)
                        theme.valleyBottom
                            .padding(.bottom, -600)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .background {
            VStack(spacing: 0) {
                theme.skyTop
                theme.valleyBottom
            }
            .ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedExample) { example in
            HomeExampleLocationView(
                example: example,
                displayTitle: example.displayTitle(for: languageController.language),
                onSubmit: { prompt in
                    // The idea already says which kind of route it is. That kind belongs to this
                    // attempt only; the shared picker keeps what the user picked.
                    onPlanExample(prompt, example.routeType)
                }
            )
                .environment(\.dynamicTypeSize, dynamicTypeSize)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isPlanningFromHere) {
            StartFromHereView(
                request: StartFromHereRequest(profile: appModel.hikingProfile),
                locationService: makeStartFromHereLocationProvider?(),
                onSubmit: { prompt, start in
                    guard isPlanningFromHere else { return }
                    onPlanFromHere(prompt, start)
                }
            )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(theme.valleyTop)
        }
        .sheet(item: $composerMode) { mode in
            PromptComposerView(
                startsListening: mode.startsListening,
                initialPrompt: initialPrompt,
                language: $voiceLanguage,
                onSubmit: onPlan
            )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(theme.valleyTop)
        }
        .onChange(of: schedulesStart) { _, enabled in onDateChange(enabled ? selectedStart : nil) }
        .onChange(of: selectedStart) { _, date in if schedulesStart { onDateChange(date) } }
        .onAppear {
            if let initialPlannedStartAt { selectedStart = initialPlannedStartAt; schedulesStart = true }
            presentComposerForEditingIfNeeded()
        }
    }

    // MARK: Header and prompt

    private var header: some View {
        HStack(spacing: 8) {
            WanderfulIconImage(.plan, size: 24, relativeTo: .headline)
            Text("WANDERFUL")
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .tracking(1.3)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(theme.ink)
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Wanderful")
        .accessibilityAddTraits(.isHeader)
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(promptTitle)
                .font(.wanderfulPrompt)
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(promptSubtitle)
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
                .padding(.top, 3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    composerMode = ComposerMode(startsListening: false)
                } label: {
                    Text(promptPlaceholder)
                        .font(.body)
                        .foregroundStyle(theme.inkSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Type your route")
                .accessibilityHint("Opens the route composer with the keyboard.")
                .accessibilityIdentifier("home.typeInstead")

                Button {
                    composerMode = ComposerMode(startsListening: true)
                } label: {
                    WanderfulIconImage(.mic, size: 22)
                        .frame(width: 42, height: 42)
                        .background(theme.meadow, in: Circle())
                        .shadow(color: theme.cardShadow, radius: 4, y: 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Plan a route by voice")
                .accessibilityHint("Opens the route composer and starts microphone permission handling.")
                .accessibilityIdentifier("home.voice")
            }
            .padding(.leading, 14)
            .padding(.trailing, 5)
            .padding(.vertical, 4)
            .background(theme.field, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 12)

            fromHereButton
                .padding(.top, 10)

            RouteShapeChoice(selection: $routeTypeChoice)
                .padding(.top, 12)

            scheduleRow
                .padding(.top, 10)
        }
        .padding(16)
        .background {
            SpeechCardShape(cornerRadius: 26, tailOffset: HomeScene.mascotCenterOffset)
                .fill(theme.surface)
                .shadow(color: theme.cardShadow.opacity(2), radius: 14, y: 8)
        }
        .overlay {
            SpeechCardShape(cornerRadius: 26, tailOffset: HomeScene.mascotCenterOffset)
                .stroke(theme.outline, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
    }

    /// The sheet asks for an activity and target distance before reading the location.
    private var fromHereButton: some View {
        Button {
            isPlanningFromHere = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "location.fill")
                    .font(.headline)
                    .foregroundStyle(ComposerPalette.ink)
                    .frame(width: 40, height: 40)
                    .background(ComposerPalette.sun, in: Circle())
                    .overlay { Circle().strokeBorder(ComposerPalette.ink, lineWidth: 1.5) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(isGerman ? "Von hier starten" : "Start from here")
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(theme.ink)
                    Text(isGerman ? "Rundtouren ab deinem Standort" : "Loops from your location")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.inkSecondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(theme.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(theme.field, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(isGerman
            ? "Wähle eine Distanz und plane Rundtouren ab deinem Standort."
            : "Choose a distance and plan loops from your current location.")
        .accessibilityIdentifier("home.fromHere")
    }

    private var scheduleRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $schedulesStart) {
                Label {
                    Text(scheduleToggleTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.ink)
                } icon: {
                    WanderfulIconImage(.calendar, size: 20, relativeTo: .subheadline)
                }
            }
            .tint(theme.meadow)
            .accessibilityIdentifier("planning.schedule.enabled")

            if schedulesStart {
                DatePicker("Start", selection: $selectedStart, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                    .font(.subheadline)
                    .accessibilityIdentifier("planning.schedule.date")
                Text(scheduleDateNote)
                    .font(.caption)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var trustLine: some View {
        Label {
            Text(trustText)
        } icon: {
            WanderfulIconImage(.shield, size: 17, relativeTo: .footnote)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
    }

    // MARK: Valley sections

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.wanderfulSection)
            .foregroundStyle(.white)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 6)
            .padding(.top, 22)
            .padding(.bottom, 8)
    }

    private func weekStats(_ week: HomeWeekSummary) -> some View {
        HStack(spacing: 8) {
            weekStat(icon: .hike, value: week.distanceLabel, label: weekDistanceLabel)
            weekStat(icon: .ascent, value: week.ascentLabel, label: weekAscentLabel)
            weekStat(icon: .map, value: week.routeCount.formatted(), label: weekRoutesLabel)
        }
    }

    private func weekStat(icon: WanderfulIcon, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            WanderfulIconDisc(icon: icon, diameter: 34, iconSize: 21)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption.weight(.semibold))
                .opacity(0.92)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .valleyGroup()
        .accessibilityElement(children: .combine)
    }

    private var recentRoutes: some View {
        VStack(spacing: 0) {
            ForEach(recentSnapshots) { snapshot in
                NavigationLink {
                    RouteDetailView(route: snapshot.route)
                } label: {
                    HomeRecentRouteRow(route: snapshot.route)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.recent.\(snapshot.id.uuidString.lowercased())")

                if snapshot.id != recentSnapshots.last?.id {
                    Divider().overlay(.white.opacity(0.16)).padding(.leading, 70)
                }
            }
        }
        .valleyGroup()
    }

    private var routeIdeas: some View {
        VStack(spacing: 0) {
            ForEach(displayedRouteExamples) { example in
                Button {
                    selectedExample = example
                } label: {
                    HStack(spacing: 12) {
                        WanderfulIconDisc(icon: example.icon, diameter: 34, iconSize: 20)
                        Text(example.displayTitle(for: languageController.language))
                            .font(.wanderfulRowTitle)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(minHeight: 54)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.example.\(example.id)")

                if example.id != displayedRouteExamples.last?.id {
                    Divider().overlay(.white.opacity(0.16)).padding(.leading, 58)
                }
            }
        }
        .valleyGroup()
    }

    // MARK: Data

    private var recentSnapshots: [SavedRouteSnapshot] {
        appModel.savedRoutes.recentSnapshots
    }

    private var isFirstLaunch: Bool {
        appModel.savedRoutes.snapshots.isEmpty
    }

    /// Real totals of routes saved in the last seven days; hidden when there are none.
    private var weekSummary: HomeWeekSummary? {
        HomeWeekSummary(snapshots: appModel.savedRoutes.snapshots, now: .now)
    }

    private var displayedRouteExamples: [HomeRouteExample] {
        if let personalizedRouteExample {
            return [personalizedRouteExample] + Self.routeExamples
        }
        return Self.routeExamples
    }

    // MARK: Copy

    private var isGerman: Bool { languageController.language == .german }

    private var promptTitle: String {
        switch (isFirstLaunch, isGerman) {
        case (true, true): "Hi! Wohin soll’s gehen?"
        case (true, false): "Hi! Where should we go?"
        case (false, true): "Wohin geht’s heute?"
        case (false, false): "Where to today?"
        }
    }

    private var promptSubtitle: String {
        switch (isFirstLaunch, isGerman) {
        case (true, true): "Sag es einfach, wie du es einer Freundin erzählen würdest."
        case (true, false): "Just say it like you’d tell a friend."
        case (false, true): "Beschreib es mit deinen Worten. Ich plane echte Routen."
        case (false, false): "Describe it in your own words. I’ll plan real routes."
        }
    }

    private var promptPlaceholder: String {
        isGerman ? "z. B. 15 km Runde um Ilsenburg" : "e.g. 15 km loop around Ilsenburg"
    }

    private var scheduleToggleTitle: String {
        isGerman ? "Für ein Datum planen" : "Plan for a date"
    }

    private var trustText: String {
        isGerman
            ? "Echte Routen auf kartierten Wegen · vor dem Start prüfen"
            : "Real routes on mapped paths · review before you go"
    }

    private var weekTitle: String { isGerman ? "Diese Woche gespeichert" : "Saved this week" }
    private var weekDistanceLabel: String { isGerman ? "Distanz" : "Distance" }
    private var weekAscentLabel: String { isGerman ? "Anstieg" : "Ascent" }
    private var weekRoutesLabel: String { isGerman ? "Routen" : "Routes" }
    private var recentTitle: String { isGerman ? "Zuletzt" : "Recent" }

    private var scheduleDateNote: String {
        return switch (isGerman, TrailMindBackendConfiguration.routeWeatherEnabled()) {
        case (true, true): "Wetter und lokale Hinweise nutzen diese Startzeit. Prüfe sie vor dem Start noch einmal."
        case (true, false): "Lokale Hinweise werden mit diesem Datum abgeglichen. Prüfe sie vor dem Start noch einmal."
        case (false, true): "Weather and local reports use this start time. Check again before starting."
        case (false, false): "Local reports will be compared with this date. Check again before starting."
        }
    }

    private var routeIdeasTitle: String {
        isGerman ? "Probier mal" : "Try asking"
    }

    private var personalizedRouteExample: HomeRouteExample? {
        guard let profile = appModel.hikingProfile,
              let activity = profile.defaultActivity,
              profile.preferredRouteShape == .loop,
              let comfort = profile.comfortableOuting
        else {
            return nil
        }

        let requestedFeatures = (profile.requestedExperiences ?? [])
            .map(Self.promptName)
            .prefix(2)
            .joined(separator: " and ")
        let featureSuffix = requestedFeatures.isEmpty ? "" : " with \(requestedFeatures)"
        let activityPhrase: String
        switch activity {
        case .hiking:
            activityPhrase = "hiking"
        case .trailRunning:
            activityPhrase = "trail run"
        case .biking:
            activityPhrase = "bike"
        }

        let prompt: String
        let title: String
        switch comfort {
        case let .distanceKilometers(minimum, maximum):
            let distance = Int(((minimum + maximum) / 2).rounded())
            prompt = "Plan a \(distance) km \(activityPhrase) loop\(featureSuffix)"
            title = "Your \(distance) km \(activityPhrase)"
        case let .durationMinutes(minimum, maximum):
            let minutes = Int((Double(minimum + maximum) / 2).rounded())
            prompt = "Plan a \(minutes)-minute \(activityPhrase) loop\(featureSuffix)"
            title = minutes.isMultiple(of: 60)
                ? "Your \(minutes / 60)-hour \(activityPhrase)"
                : "Your \(minutes)-minute \(activityPhrase)"
        }

        return HomeRouteExample(
            id: "personalized",
            title: title,
            prompt: prompt,
            symbol: activity.activityType.symbol,
            activity: activity.activityType
        )
    }

    private static func promptName(_ experience: HikingRequestedExperienceV1) -> String {
        switch experience {
        case .viewpoints: "viewpoints"
        case .forest: "forest"
        case .quietNature: "quiet paths"
        case .waterfalls: "waterfalls"
        case .lakes: "lakes"
        case .peaks: "peaks"
        case .huts: "huts"
        case .landmarks: "landmarks"
        }
    }


    private func presentComposerForEditingIfNeeded() {
        guard automaticallyPresentsComposer, composerMode == nil else { return }
        composerMode = ComposerMode(startsListening: false)
    }
}

/// The mountain scene with Trail Buddy standing on the ground line. The
/// prompt card overlaps the lower part of the scene and points at the mascot.
private struct HomeScene: View {
    static let aspectRatio: CGFloat = 390 / 244
    /// How far the prompt card reaches up into the scene ground.
    static let cardOverlap: CGFloat = 40
    /// Mascot center relative to the screen center, also used for the card's speech tail.
    static let mascotCenterOffset: CGFloat = 10

    var body: some View {
        Image("wf.home.scene")
            .resizable()
            .interpolation(.high)
            .aspectRatio(Self.aspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) {
                WanderfulMascot()
                    .containerRelativeFrame(.horizontal) { width, _ in width * 0.33 }
                    .offset(x: Self.mascotCenterOffset, y: -Self.cardOverlap + 10)
            }
            .accessibilityHidden(true)
    }
}

struct HomeWeekSummary: Equatable {
    let distanceKilometers: Double
    let ascentMeters: Int
    let routeCount: Int

    init?(snapshots: [SavedRouteSnapshot], now: Date, calendar: Calendar = .current) {
        guard let start = calendar.date(byAdding: .day, value: -7, to: now) else { return nil }
        let recent = snapshots.filter { $0.savedAt >= start && $0.savedAt <= now }
        guard !recent.isEmpty else { return nil }
        distanceKilometers = recent.reduce(0) { $0 + $1.route.distanceKilometers }
        ascentMeters = recent.reduce(0) { $0 + $1.route.elevationGainMeters }
        routeCount = recent.count
    }

    var distanceLabel: String {
        distanceKilometers.formatted(.number.precision(.fractionLength(distanceKilometers >= 100 ? 0 : 1))) + " km"
    }

    var ascentLabel: String {
        ascentMeters.formatted() + " m"
    }
}

private struct HomeRecentRouteRow: View {
    @Environment(AppLanguageController.self) private var languageController
    let route: TrailRoute
    private var copy: RouteLocalizedCopy { RouteLocalizedCopy(route: route, language: languageController.language) }

    var body: some View {
        HStack(spacing: 12) {
            RouteThumbnailView(route: route)
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(.white.opacity(0.5), lineWidth: 1)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(route.title)
                    .font(.wanderfulRowTitle)
                    .lineLimit(1)
                Text("\(copy.distance) · \(copy.duration) · ↑ \(copy.climb)")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .opacity(0.92)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .opacity(0.75)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(copy.accessibilitySummary)
    }
}

private struct HomeExampleLocationView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(AppLanguageController.self) private var languageController
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    let example: HomeRouteExample
    let displayTitle: String
    let onSubmit: (String) -> Void
    @State private var start = ""
    @State private var destination = ""
    @FocusState private var focusedField: Field?
    @ScaledMetric(relativeTo: .body) private var minimumHeightForPinnedConsent: CGFloat = 360
    @ScaledMetric(relativeTo: .body) private var minimumHeightForPinnedButton: CGFloat = 220
    private enum Field: Hashable { case start, destination }

    private var allowsOnlinePlanning: Bool { OnlinePlanningConsent.isGranted(storedVersion: consentVersion) }
    private var completedPrompt: String? { example.completedPrompt(start: start, destination: destination) }

    var body: some View {
        NavigationStack {
            GeometryReader { viewport in
                locationForm(availableHeight: viewport.size.height)
            }
            .task {
                if !dynamicTypeSize.isAccessibilitySize { focusedField = .start }
            }
            .navigationTitle(displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .accessibilityIdentifier("home.example.keyboardDone")
                }
            }
        }
    }

    private func locationForm(availableHeight: CGFloat) -> some View {
        let copy = OnlinePlanningConsentCopy(language: languageController.language)
        // The keyboard can leave too little room for both places above a pinned disclosure.
        let minimumHeight = allowsOnlinePlanning ? minimumHeightForPinnedButton : minimumHeightForPinnedConsent
        let inlineAction = dynamicTypeSize.isAccessibilitySize || availableHeight < minimumHeight
        return Form {
            Section {
                TextField("Start town or trailhead", text: $start)
                    .focused($focusedField, equals: .start)
                    .submitLabel(example.needsDestination ? .next : .done)
                    .onSubmit { focusedField = example.needsDestination ? .destination : nil }
                    .accessibilityLabel("Start place")
                    .accessibilityIdentifier("home.example.start")
                if example.needsDestination {
                    TextField("Destination", text: $destination)
                        .focused($focusedField, equals: .destination)
                        .submitLabel(.done)
                        .onSubmit { focusedField = nil }
                        .accessibilityIdentifier("home.example.destination")
                }
            } header: {
                Text("Where would you like to go?")
            } footer: {
                Text("Choose your places. Wanderful will check them before calculating a route.")
            }
            Section {
                if allowsOnlinePlanning {
                    OnlinePlanningStatusRow()
                } else {
                    OnlinePlanningConsentCard()
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            if inlineAction {
                Section {
                    submitControls(copy)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(TrailBackground())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !inlineAction {
                submitControls(copy)
                    .padding(.horizontal, TrailSpacing.page)
                    .padding(.vertical, 10)
                    .background(theme.warmWhite, ignoresSafeAreaEdges: .bottom)
            }
        }
    }

    private func submitControls(_ copy: OnlinePlanningConsentCopy) -> some View {
        VStack(spacing: 6) {
            if !allowsOnlinePlanning {
                OnlinePlanningSubmitDisclosure(copy: copy)
                    .accessibilityIdentifier("home.example.disclosure")
            }
            ComposerBuildButton(
                title: allowsOnlinePlanning ? copy.build : copy.allowAndBuild,
                isEnabled: completedPrompt != nil
            ) {
                guard let prompt = completedPrompt else { return }
                // Tapping "Allow & build route" is the explicit, one-time permission.
                if !allowsOnlinePlanning { consentVersion = OnlinePlanningConsent.currentVersion }
                dismiss()
                onSubmit(prompt)
            }
            .accessibilityHint(allowsOnlinePlanning ? "" : copy.allowAndBuildHint)
            .accessibilityIdentifier("home.example.submit")
        }
    }
}

/// Loop, point to point or multi-day, picked before describing the route. Tapping the
/// selected kind again clears it, so the prompt alone decides again.
struct RouteShapeChoice: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: TrailRouteType?

    private static let kinds: [TrailRouteType] = [.loop, .pointToPoint, .multiDay]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ForEach(Self.kinds, id: \.self) { kind in
                    let isSelected = selection == kind
                    Button {
                        selection = isSelected ? nil : kind
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: symbol(for: kind))
                                .font(.body.weight(.semibold))
                            Text(title(for: kind))
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isSelected ? theme.meadowText : theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.mint)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .background(theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("home.routeShape.\(kind.accessibilityKey)")
                }
            }
            .sensoryFeedback(.selection, trigger: selection)
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: selection)

            Text(hint)
                .font(.caption)
                .foregroundStyle(theme.inkSecondary)
                .contentTransition(.opacity)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isGerman ? "Art der Tour" : "Kind of route")
    }

    private var isGerman: Bool { languageController.language == .german }

    private func title(for kind: TrailRouteType) -> String {
        switch kind {
        case .loop: isGerman ? "Rundtour" : "Loop"
        case .pointToPoint: isGerman ? "Strecke" : "A to B"
        case .multiDay: isGerman ? "Mehrtägig" : "Multi-day"
        }
    }

    private func symbol(for kind: TrailRouteType) -> String {
        switch kind {
        case .loop: "arrow.trianglehead.2.clockwise.rotate.90"
        case .pointToPoint: "point.bottomleft.forward.to.point.topright.scurvepath"
        case .multiDay: "calendar"
        }
    }

    private var hint: String {
        switch selection {
        case nil:
            isGerman ? "Ohne Auswahl erkennt Wanderful die Art aus deinem Text." : "Without a choice, Wanderful reads it from your words."
        case .loop?:
            isGerman ? "Start und Ziel am selben Ort." : "Start and finish at the same place."
        case .pointToPoint?:
            isGerman ? "Von einem Ort zum anderen. Nenne Start und Ziel." : "From one place to another. Name start and destination."
        case .multiDay?:
            isGerman ? "Von A nach B, dazu kartierte Übernachtungsorte, wo vorhanden." : "From A to B, plus mapped places to stay where available."
        }
    }
}

private extension TrailRouteType {
    var accessibilityKey: String {
        switch self {
        case .loop: "loop"
        case .pointToPoint: "pointToPoint"
        case .multiDay: "multiDay"
        }
    }
}

struct PromptComposerView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @FocusState private var isFocused: Bool
    @ScaledMetric(relativeTo: .body) private var minimumHeightForPinnedConsent: CGFloat = 600
    @State private var voiceModel: VoicePlanningModel
    @Binding private var language: VoicePlanningLanguage

    let startsListening: Bool
    let onSubmit: (String) -> Void

    init(
        startsListening: Bool,
        initialPrompt: String,
        language: Binding<VoicePlanningLanguage>,
        service: (any VoicePlanningService)? = nil,
        onSubmit: @escaping (String) -> Void
    ) {
        self.startsListening = startsListening
        self.onSubmit = onSubmit
        _language = language
        _voiceModel = State(
            initialValue: VoicePlanningModel(
                service: service ?? AppleSpeechVoicePlanningService(),
                initialPrompt: initialPrompt,
                language: language.wrappedValue
            )
        )
    }

    private var allowsOnlinePlanning: Bool { OnlinePlanningConsent.isGranted(storedVersion: consentVersion) }
    private var isGerman: Bool { languageController.language == .german }
    private var consentCopy: OnlinePlanningConsentCopy { OnlinePlanningConsentCopy(language: languageController.language) }
    private func text(_ english: String, _ german: String) -> String { isGerman ? german : english }

    private func composerContent(height: CGFloat) -> some View {
        // Allow space for the whole disclosure and its details button, including
        // the longer German copy. On short screens they scroll with the editor.
        let inlineAction = dynamicTypeSize.isAccessibilitySize ||
            (!allowsOnlinePlanning && height < minimumHeightForPinnedConsent)
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    greeting
                    promptField
                    voiceStatus
                    if inlineAction { submitControls }
                    if allowsOnlinePlanning {
                        OnlinePlanningStatusRow()
                    } else {
                        OnlinePlanningConsentCard()
                    }
                }
                .padding(.horizontal, TrailSpacing.page)
                .padding(.top, 4)
                .padding(.bottom, 12)
                .animation(reduceMotion ? nil : .snappy, value: allowsOnlinePlanning)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            if !inlineAction {
                submitControls
                    .padding(.horizontal, TrailSpacing.page)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
            }
        }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { viewport in
                composerContent(height: viewport.size.height)
            }
            .background {
                LinearGradient(
                    colors: [theme.valleyTop, theme.valleyBottom],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.5)
                )
                .ignoresSafeArea()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if voiceModel.state.isCapturing {
                        Button("Cancel") {
                            voiceModel.cancelRecording()
                        }
                        .accessibilityHint("Stops listening and restores the text from before recording.")
                    } else {
                        languageMenu
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if voiceModel.state == .completed {
                        Button {
                            voiceModel.cancelRecording()
                        } label: {
                            Label(text("Undo recording", "Aufnahme rückgängig machen"), systemImage: "arrow.uturn.backward")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityHint(text("Restores the text from before recording.",
                                                "Stellt den Text vor der Aufnahme wieder her."))
                    }
                    Button("Close", systemImage: "xmark") {
                        voiceModel.dismiss()
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isFocused = false
                    }
                    .accessibilityIdentifier("composer.keyboardDone")
                }
            }
            .task {
                if startsListening {
                    await voiceModel.start()
                } else {
                    isFocused = true
                }
            }
            .onChange(of: voiceModel.language) {
                language = voiceModel.language
            }
            .onChange(of: voiceModel.state) { oldState, newState in
                if oldState != .listening, newState == .listening {
                    AccessibilityNotification.Announcement(locale.language.languageCode?.identifier == "de" ? "Aufnahme gestartet" : "Listening started").post()
                } else if oldState == .listening, newState != .listening {
                    AccessibilityNotification.Announcement(locale.language.languageCode?.identifier == "de" ? "Aufnahme beendet" : "Listening stopped").post()
                }
            }
            .onChange(of: scenePhase) {
                guard scenePhase != .active, voiceModel.state.isCapturing else { return }
                if voiceModel.state == .listening {
                    voiceModel.stop()
                } else {
                    voiceModel.dismiss()
                }
            }
            .onDisappear {
                voiceModel.dismiss()
            }
        }
    }

    // MARK: Greeting

    private var greeting: some View {
        HStack(alignment: .bottom, spacing: 12) {
            WanderfulMascot()
                .frame(width: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(greetingTitle)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                Text(greetingSubtitle)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ComposerPalette.inkSecondary)
            }
            .foregroundStyle(ComposerPalette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .composerSticker(cornerRadius: 20)
            .overlay(alignment: .bottomLeading) {
                ZStack {
                    BubbleTail().fill(ComposerPalette.cream)
                    BubbleTail(closed: false).stroke(ComposerPalette.ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
                .frame(width: 11, height: 18)
                .offset(x: -9, y: -14)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var greetingTitle: String {
        switch voiceModel.state {
        case .idle: text("Where to?", "Wohin soll's gehen?")
        case .completed: text("Review your request", "Passt das so?")
        default: title
        }
    }

    private var greetingSubtitle: String {
        switch voiceModel.state {
        case .completed:
            text("Edit anything you like, then build your route.", "Ändere, was du magst, dann bau die Route.")
        case .permissionDenied:
            text("Enable microphone and speech recognition access in Settings to plan by voice.",
                 "Erlaube Mikrofon und Spracherkennung in den Einstellungen, um per Stimme zu planen.")
        default:
            text("Just tell me, like you'd tell a friend.", "Erzähl's mir einfach, wie einem Freund.")
        }
    }

    // MARK: Prompt

    private var promptField: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if voiceModel.prompt.isEmpty {
                    Text(text("A loop from your town, about 10 km, with views…", "Eine Runde ab deinem Ort, ca. 10 km, mit Aussicht…"))
                        .foregroundStyle(ComposerPalette.inkSecondary.opacity(0.8))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                TextEditor(text: $voiceModel.prompt)
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(ComposerPalette.ink)
                    .tint(ComposerPalette.forest)
                    .focused($isFocused)
                    .textInputAutocapitalization(.sentences)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Route request")
                    .accessibilityHint("Describe a start, destination or loop, plus distance or time.")
                    .accessibilityIdentifier(PlanningAccessibilityID.promptInput)
            }
            .font(.system(.body, design: .rounded, weight: .semibold))
            .frame(minHeight: 96)

            HStack(spacing: 8) {
                wishChips
                micButton
            }
        }
        .padding(12)
        .composerSticker(cornerRadius: 24, lift: 4)
    }

    private struct WishChip: Identifiable {
        let id: String
        let english: String
        let german: String
        let englishPhrase: String
        let germanPhrase: String
    }

    private static let wishes = [
        WishChip(id: "views", english: "Views", german: "Aussicht", englishPhrase: "with views", germanPhrase: "mit Aussicht"),
        WishChip(id: "water", english: "Water", german: "Wasser", englishPhrase: "past water", germanPhrase: "am Wasser vorbei"),
        WishChip(id: "forest", english: "Forest", german: "Wald", englishPhrase: "through forest", germanPhrase: "durch den Wald"),
        WishChip(id: "quiet", english: "Quiet", german: "Ruhig", englishPhrase: "on quiet paths", germanPhrase: "auf ruhigen Wegen"),
        WishChip(id: "food", english: "Food stop", german: "Einkehr", englishPhrase: "with a place to eat", germanPhrase: "mit Einkehr")
    ]

    private var openWishes: [WishChip] {
        let prompt = voiceModel.prompt.lowercased()
        return Self.wishes.filter { !prompt.contains((isGerman ? $0.germanPhrase : $0.englishPhrase).lowercased()) }
    }

    private var wishChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(openWishes) { wish in
                    Button {
                        addWish(isGerman ? wish.germanPhrase : wish.englishPhrase)
                    } label: {
                        Label(isGerman ? wish.german : wish.english, systemImage: "plus")
                            .labelStyle(WishChipLabelStyle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(text("Add \(wish.english.lowercased())", "\(wish.german) hinzufügen"))
                    .accessibilityIdentifier("composer.wish.\(wish.id)")
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .mask {
            LinearGradient(stops: [.init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .disabled(voiceModel.state.isCapturing)
    }

    private func addWish(_ phrase: String) {
        let current = voiceModel.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if current.isEmpty {
            voiceModel.prompt = phrase.prefix(1).uppercased() + phrase.dropFirst()
        } else {
            let separator = current.hasSuffix(",") ? " " : ", "
            voiceModel.prompt = current + separator + phrase
        }
    }

    @ViewBuilder
    private var micButton: some View {
        let isListening = voiceModel.state == .listening
        Button {
            if isListening {
                voiceModel.stop()
            } else {
                isFocused = false
                Task { await voiceModel.start() }
            }
        } label: {
            Group {
                if isListening {
                    Image(systemName: "stop.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(ComposerPalette.ink)
                        .symbolEffect(.pulse, isActive: !reduceMotion)
                } else {
                    WanderfulIconImage(.mic, size: 26, relativeTo: .title3)
                }
            }
            .frame(width: 46, height: 46)
            .background {
                ZStack {
                    Circle().fill(ComposerPalette.ink).offset(y: 3)
                    Circle().fill(ComposerPalette.sun)
                }
            }
            .overlay { Circle().strokeBorder(ComposerPalette.ink, lineWidth: 2) }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!(voiceModel.state == .idle || voiceModel.state == .completed || isListening))
        .accessibilityLabel(isListening ? "Stop" : (voiceModel.state == .completed ? "Record again" : "Use voice"))
        .accessibilityHint(isListening ? "Stops microphone capture and keeps the transcript for review." : "Plans by voice.")
        .accessibilityIdentifier("composer.voice")
    }

    // MARK: Voice status

    @ViewBuilder
    private var voiceStatus: some View {
        switch voiceModel.state {
        case .idle, .completed:
            EmptyView()

        case .requestingPermission, .preparing:
            HStack(spacing: 12) {
                ProgressView().tint(.white)
                Text(LocalizedStringKey(title))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Cancel") { voiceModel.cancelRecording() }
                    .fontWeight(.bold)
            }
            .accessibilityElement(children: .combine)
            .modifier(VoiceStatusPanel())

        case .listening:
            HStack(spacing: 12) {
                listeningIcon
                Text("Listening…")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button("Stop") { voiceModel.stop() }
                    .fontWeight(.bold)
                    .accessibilityHint("Stops microphone capture and keeps the transcript for review.")
            }
            .modifier(VoiceStatusPanel())

        case .permissionDenied:
            VStack(alignment: .leading, spacing: 10) {
                Label(LocalizedStringKey(permissionMessage), systemImage: "mic.slash.fill")
                    .font(.subheadline)
                Button("Open Settings") {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settingsURL)
                    }
                }
                .fontWeight(.bold)
            }
            .modifier(VoiceStatusPanel())

        case let .unavailable(message), let .failed(message):
            VStack(alignment: .leading, spacing: 10) {
                Label(LocalizedStringKey(message), systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                Button("Try again") {
                    Task { await voiceModel.retry() }
                }
                .fontWeight(.bold)
            }
            .modifier(VoiceStatusPanel())

        case .stopping:
            Label("Finishing transcription…", systemImage: "stop.circle")
                .font(.subheadline.weight(.semibold))
                .modifier(VoiceStatusPanel())
        }
    }

    @ViewBuilder
    private var listeningIcon: some View {
        if reduceMotion {
            Image(systemName: "mic.fill")
                .foregroundStyle(ComposerPalette.sun)
        } else {
            Image(systemName: "mic.fill")
                .foregroundStyle(ComposerPalette.sun)
                .symbolEffect(.pulse)
        }
    }

    // MARK: Language and action

    private var languageMenu: some View {
        Menu {
            Picker("Voice language", selection: $voiceModel.language) {
                ForEach(VoicePlanningLanguage.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
        } label: {
            Label(voiceModel.language.displayName, systemImage: "waveform")
                .labelStyle(.titleAndIcon)
        }
        .accessibilityLabel("Voice language")
        .accessibilityValue(voiceModel.language.displayName)
        .accessibilityHint("Chooses the language used for speech recognition.")
        .accessibilityIdentifier("composer.voiceLanguage")
    }

    private var submitControls: some View {
        VStack(spacing: 6) {
            if !allowsOnlinePlanning {
                OnlinePlanningSubmitDisclosure(copy: consentCopy)
            }
            ComposerBuildButton(
                title: allowsOnlinePlanning ? consentCopy.build : consentCopy.allowAndBuild,
                isEnabled: voiceModel.canSubmit,
                action: submit
            )
            .accessibilityHint(allowsOnlinePlanning ? "" : consentCopy.allowAndBuildHint)
            .accessibilityIdentifier(PlanningAccessibilityID.submit)
        }
    }

    private func submit() {
        guard voiceModel.canSubmit else { return }
        // Tapping "Allow & build route" is the explicit, one-time permission.
        if !allowsOnlinePlanning {
            consentVersion = OnlinePlanningConsent.currentVersion
        }
        let prompt = voiceModel.trimmedPrompt
        voiceModel.dismiss()
        dismiss()
        onSubmit(prompt)
    }

    private var title: String {
        switch voiceModel.state {
        case .requestingPermission: "Waiting for microphone access…"
        case .preparing: "Preparing microphone…"
        case .listening: "Listening…"
        case .stopping: "Finishing transcription…"
        case .completed: "Review your request"
        case .permissionDenied: "Voice permission needed"
        case .unavailable: "Voice input unavailable"
        case .failed: "Voice input stopped"
        case .idle: "Describe your route"
        }
    }

    private var permissionMessage: String {
        guard case let .permissionDenied(reason) = voiceModel.state else { return "" }
        return switch reason {
        case .microphone:
            "Wanderful needs microphone access to turn your route request into text."
        case .speechRecognition:
            "Wanderful needs speech recognition access to transcribe your route request."
        case .microphoneRestricted:
            "Microphone access is restricted on this device."
        case .speechRecognitionRestricted:
            "Speech recognition is restricted on this device."
        case .microphoneUnavailable:
            "A microphone is not currently available on this device."
        case .speechRecognitionUnavailable:
            "Speech recognition is not currently available on this device."
        }
    }
}

private struct WishChipLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.caption2.weight(.heavy))
            configuration.title
        }
        .font(.system(.caption, design: .rounded, weight: .heavy))
        .foregroundStyle(ComposerPalette.ink)
        .padding(.horizontal, 10)
        .frame(minHeight: 32)
        .background(.white, in: Capsule())
        .overlay { Capsule().strokeBorder(ComposerPalette.ink, lineWidth: 1.5) }
        .contentShape(Capsule())
    }
}

private struct VoiceStatusPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .valleyGroup()
    }
}

/// The speech tail on the greeting bubble, pointing at Trail Buddy.
private struct BubbleTail: Shape {
    var closed = true

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        if closed { path.closeSubpath() }
        return path
    }
}

#if DEBUG
#Preview("Voice composer") {
    PromptComposerView(
        startsListening: false,
        initialPrompt: "15 km Rundwanderung um Ilsenburg",
        language: .constant(.german),
        service: FakeVoicePlanningService(),
        onSubmit: { _ in }
    )
    .environment(TrailTheme())
    .environment(AppLanguageController())
}
#endif
