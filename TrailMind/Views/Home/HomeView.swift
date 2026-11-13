import SwiftUI
import UIKit

struct PlanFlowView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TrailTheme.self) private var theme
    @State private var planner: PlannerViewModel
    @State private var openedRoute: OpenedRouteSuggestion?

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
                        onEditPrompt: planner.editRequest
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
                RouteDetailView(route: opened.suggestion.route, researchPresentation: opened.researchPresentation)
            }
        }
        .onChange(of: languageController.language, initial: true) { _, language in
            planner.interfaceLanguage = language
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

    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    let initialPrompt: String
    let automaticallyPresentsComposer: Bool
    @Binding var routeTypeChoice: TrailRouteType?
    let onPlan: (String) -> Void
    var onDateChange: (Date?) -> Void = { _ in }
    var initialPlannedStartAt: Date? = nil
    @State private var schedulesStart = false
    @State private var selectedStart = Date.now
    @State private var composerMode: ComposerMode?
    @State private var selectedExample: HomeRouteExample?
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
                    // The idea already says which kind of route it is.
                    routeTypeChoice = example.routeType
                    onPlan(prompt)
                }
            )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $composerMode) { mode in
            PromptComposerView(
                startsListening: mode.startsListening,
                initialPrompt: initialPrompt,
                language: $voiceLanguage,
                onSubmit: onPlan
            )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(theme.warmWhite)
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
        isGerman
            ? "Lokale Hinweise werden mit diesem Datum abgeglichen. Prüfe sie vor dem Start noch einmal."
            : "Local reports will be compared with this date. Check again before starting."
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
    @Environment(\.dismiss) private var dismiss
    let example: HomeRouteExample
    let displayTitle: String
    let onSubmit: (String) -> Void
    @State private var allowsOnlinePlanning = false
    @State private var start = ""
    @State private var destination = ""
    @FocusState private var focusedField: Field?
    private enum Field: Hashable { case start, destination }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Start town or trailhead", text: $start)
                        .focused($focusedField, equals: .start)
                        .accessibilityLabel("Start place")
                        .accessibilityIdentifier("home.example.start")
                    if example.needsDestination {
                        TextField("Destination", text: $destination)
                            .focused($focusedField, equals: .destination)
                            .accessibilityIdentifier("home.example.destination")
                    }
                } header: {
                    Text("Where would you like to go?")
                } footer: {
                    Text("Choose your places. Wanderful will check them before calculating a route.")
                }
                Section {
                    OnlinePlanningPermissionView(isAllowed: $allowsOnlinePlanning)
                }
                Section {
                    Button("Build my route") {
                        guard allowsOnlinePlanning, let prompt = example.completedPrompt(start: start, destination: destination) else { return }
                        dismiss()
                        onSubmit(prompt)
                    }
                    .disabled(!allowsOnlinePlanning || example.completedPrompt(start: start, destination: destination) == nil)
                    .accessibilityIdentifier("home.example.submit")
                }
            }
            .task { focusedField = .start }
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TrailTheme.self) private var theme
    @FocusState private var isFocused: Bool
    @State private var allowsOnlinePlanning = false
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(LocalizedStringKey(title))
                        .font(.trailTitle)
                    Text(LocalizedStringKey(subtitle))
                        .foregroundStyle(theme.secondaryText)
                }

                Picker("Voice language", selection: $voiceModel.language) {
                    ForEach(VoicePlanningLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(voiceModel.state.isCapturing)
                .accessibilityHint("Chooses the language used for speech recognition.")

                ZStack(alignment: .topLeading) {
                    if voiceModel.prompt.isEmpty {
                        Text("Describe your route and where to start")
                            .foregroundStyle(theme.secondaryText.opacity(0.7))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }

                    TextEditor(text: $voiceModel.prompt)
                        .scrollContentBackground(.hidden)
                        .padding(11)
                        .focused($isFocused)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Route request")
                        .accessibilityHint("Describe a start, destination or loop, plus distance or time.")
                        .accessibilityIdentifier(PlanningAccessibilityID.promptInput)
                }
                .frame(minHeight: 155)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(theme.forest.opacity(0.1), lineWidth: 1)
                }

                voiceControls

                OnlinePlanningPermissionView(isAllowed: $allowsOnlinePlanning)

                PrimaryButton(title: "Build my route", symbol: "sparkles") {
                    guard allowsOnlinePlanning, voiceModel.canSubmit else { return }
                    let prompt = voiceModel.trimmedPrompt
                    voiceModel.dismiss()
                    dismiss()
                    onSubmit(prompt)
                }
                .disabled(!voiceModel.canSubmit || !allowsOnlinePlanning)
                .opacity(voiceModel.canSubmit && allowsOnlinePlanning ? 1 : 0.45)
                .accessibilityIdentifier(PlanningAccessibilityID.submit)

                }
                .padding(TrailSpacing.page)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(TrailBackground())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if voiceModel.state.isCapturing || voiceModel.state == .completed {
                        Button("Cancel") {
                            voiceModel.cancelRecording()
                        }
                        .accessibilityHint("Stops listening and restores the text from before recording.")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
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

    @ViewBuilder
    private var voiceControls: some View {
        switch voiceModel.state {
        case .requestingPermission, .preparing:
            HStack(spacing: 12) {
                ProgressView()
                Text(LocalizedStringKey(title))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Cancel") { voiceModel.cancelRecording() }
            }
            .accessibilityElement(children: .combine)

        case .listening:
            HStack(spacing: 12) {
                listeningIcon
                Text("Listening…")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button("Stop") { voiceModel.stop() }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.forest)
                    .accessibilityHint("Stops microphone capture and keeps the transcript for review.")
            }

        case .permissionDenied:
            VStack(alignment: .leading, spacing: 12) {
                Label(LocalizedStringKey(permissionMessage), systemImage: "mic.slash.fill")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
                Button("Open Settings") {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settingsURL)
                    }
                }
                .buttonStyle(.bordered)
            }

        case let .unavailable(message), let .failed(message):
            VStack(alignment: .leading, spacing: 12) {
                Label(LocalizedStringKey(message), systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
                Button("Try again") {
                    Task { await voiceModel.retry() }
                }
                .buttonStyle(.bordered)
            }

        case .idle, .completed:
            Button {
                isFocused = false
                Task { await voiceModel.start() }
            } label: {
                Label(LocalizedStringKey(voiceModel.state == .completed ? "Record again" : "Use voice"), systemImage: "mic.fill")
            }
            .buttonStyle(.bordered)
            .tint(theme.forest)

        case .stopping:
            Label("Finishing transcription…", systemImage: "stop.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.secondaryText)
        }
    }

    @ViewBuilder
    private var listeningIcon: some View {
        if reduceMotion {
            Image(systemName: "mic.fill")
                .foregroundStyle(theme.warning)
        } else {
            Image(systemName: "mic.fill")
                .foregroundStyle(theme.warning)
                .symbolEffect(.pulse)
        }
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

    private var subtitle: String {
        switch voiceModel.state {
        case .completed:
            "Edit anything you like, then build your route."
        case .permissionDenied:
            "Enable microphone and speech recognition access in Settings to plan by voice."
        default:
            "Tell me where to start and finish. German or English both work naturally."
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
}
#endif

private struct OnlinePlanningPermissionView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Binding var isAllowed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(permissionTitle)
                .font(.subheadline.weight(.semibold))
            Text(permissionDetail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let privacyURL = WanderfulPublicLinks.current.privacyPolicy.url {
                Link(privacyPolicyTitle, destination: privacyURL)
                    .font(.footnote)
                    .accessibilityIdentifier("planning.privacyPolicy")
            }
            Toggle(permissionToggleTitle, isOn: $isAllowed)
                .font(.subheadline)
                .accessibilityIdentifier("planning.onlinePermission")
            Text(permissionFooter)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var isGerman: Bool { languageController.language == .german }

    private var permissionTitle: String {
        isGerman ? "So verwendet die Online-Planung deine Anfrage" : "How online planning uses your request"
    }

    private var permissionDetail: String {
        isGerman
            ? "Mit deiner Erlaubnis sendet Wanderful diese Anfrage, angefragte Orte oder Koordinaten sowie relevante Einstellungen deines Wanderprofils an das Backend. Die KI-Planung nutzt Google Gemini, Recherche-Dienste erhalten passende Suchanfragen und GraphHopper erhält Routing-Koordinaten und Vorgaben. Das gilt auch für Rückfragen und erneute Versuche zu dieser Anfrage. Teile keine privaten Informationen, die diese Dienste nicht erhalten sollen."
            : TrailMindAboutContent.onlinePlanningPermissionDetail
    }

    private var privacyPolicyTitle: String {
        isGerman ? "Datenschutzrichtlinie" : "Privacy policy"
    }

    private var permissionToggleTitle: String {
        isGerman ? "Online-Planung für diese Anfrage erlauben" : "Allow online planning for this request"
    }

    private var permissionFooter: String {
        isGerman
            ? "Du kannst diesen Bildschirm schließen, ohne eine Anfrage zu senden. Gespeicherte Routen bleiben verfügbar."
            : "You can close this screen without sending a request. Saved routes remain available."
    }
}
