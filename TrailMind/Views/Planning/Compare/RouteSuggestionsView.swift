import SwiftUI

/// The finished routes: one map, one switch between shapes, one yellow button.
/// Pulling the panel up shows photos, highlights and every note about the plan.
struct RouteSuggestionsView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(TrailTheme.self) private var theme
    @Environment(RouteAccessGate.self) private var routeAccess: RouteAccessGate?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let prompt: String
    let suggestions: [RouteSuggestion]
    let notice: String?
    let understanding: IntentUnderstanding?
    let startNote: String?
    let closerStart: ResearchRouteStart?
    let onPlanFrom: ((ResearchRouteStart) -> Void)?
    let onStartOver: () -> Void
    /// Pushes a route; the parent owns the destination so it sits directly under the stack.
    var onOpenRoute: ((OpenedRouteSuggestion) -> Void)?
    /// Leaves for Home; the routes stay available there.
    var onLeave: (() -> Void)?
    var onEditRequest: (() -> Void)?
    var onAdjust: ((RouteSuggestion) -> Void)?
    /// Another end for one of its days. The way itself stays.
    var onDaysChange: ((RouteSuggestion, TrailRoute) -> Void)?
    /// The outing these routes were planned for. Taking one puts it there.
    var outing: Outing?
    var onTake: ((RouteSuggestion) -> Void)?
    var photoService: RouteCardStopPhotoService = .shared
    @State private var selectedID: UUID?
    @State private var isOpen = false
    @State private var showsPlanningNotes = false
    @State private var galleries: [UUID: [RouteCardGalleryPhoto]] = [:]
    @State private var panelHeight: CGFloat = 380
    /// The days of the tours over several days, by route.
    @State private var stages: [UUID: [HikingStage]] = [:]
    @State private var dayEnd: DayEnd?
    private let researchPresentations: [UUID: ResearchRoutePresentation]

    init(
        prompt: String,
        suggestions: [RouteSuggestion],
        notice: String?,
        researchContext: PlannerViewModel.ResearchPlanningContext? = nil,
        understanding: IntentUnderstanding? = nil,
        startNote: String? = nil,
        closerStart: ResearchRouteStart? = nil,
        onPlanFrom: ((ResearchRouteStart) -> Void)? = nil,
        onStartOver: @escaping () -> Void,
        onOpenRoute: ((OpenedRouteSuggestion) -> Void)? = nil,
        onLeave: (() -> Void)? = nil,
        onEditRequest: (() -> Void)? = nil,
        onAdjust: ((RouteSuggestion) -> Void)? = nil,
        onDaysChange: ((RouteSuggestion, TrailRoute) -> Void)? = nil,
        outing: Outing? = nil,
        onTake: ((RouteSuggestion) -> Void)? = nil,
        startsOpen: Bool = false
    ) {
        _isOpen = State(initialValue: startsOpen)
        self.prompt = prompt
        self.suggestions = suggestions
        self.notice = notice
        self.understanding = understanding
        self.startNote = startNote
        self.closerStart = closerStart
        self.onPlanFrom = onPlanFrom
        self.onStartOver = onStartOver
        self.onOpenRoute = onOpenRoute
        self.onLeave = onLeave
        self.onEditRequest = onEditRequest
        self.onAdjust = onAdjust
        self.onDaysChange = onDaysChange
        self.outing = outing
        self.onTake = onTake
        researchPresentations = ResearchPresentationProjector.routePresentations(suggestions: suggestions, context: researchContext)
    }

    private var selected: RouteSuggestion? { suggestions.first { $0.id == selectedID } ?? suggestions.first }
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }
    private var isGerman: Bool { languageController.language == .german }
    private func text(_ english: String, _ german: String) -> String { isGerman ? german : english }

    var body: some View {
        GeometryReader { proxy in
            if isLarge {
                largeTextPage
            } else {
                ZStack(alignment: .bottom) {
                    map(bottom: panelHeight + 8)
                    panel(openHeight: proxy.size.height - 70)
                        .padding(.horizontal, 8)
                        .padding(.bottom, proxy.safeAreaInsets.bottom > 0 ? -proxy.safeAreaInsets.bottom + 10 : 8)
                }
                .overlay(alignment: .top) { bar.padding(.horizontal, 16).padding(.top, 6) }
            }
        }
        .background(theme.meadowPage.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(PlanningAccessibilityID.suggestions)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .alert("Subscription options unavailable", isPresented: paywallFailureBinding) {
            Button("Try again") { routeAccess?.retry() }
            Button("Cancel", role: .cancel) { routeAccess?.cancelRetry() }
        } message: {
            Text("Check your internet connection and try again. If the problem continues, reopen Wanderful.")
        }
        .task(id: selected?.id) { await loadPhotos() }
        .task(id: selected?.route.stagesID) {
            if let route = selected?.route { stages[route.id] = HikingStage.of(route) }
        }
        // A changed route comes back as a new proposal in the same place. It stays chosen.
        .onChange(of: suggestions) { old, new in
            guard old.count == new.count else { return }
            for (before, after) in zip(old, new) where before.id != after.id { galleries[after.route.id] = nil }
            if let index = old.firstIndex(where: { $0.id == selectedID }) { selectedID = new[index].id }
        }
        .sensoryFeedback(.selection, trigger: selectedID)
        .dayEndSheet($dayEnd, of: selected?.route, onChange: { route in
            if let selected { onDaysChange?(selected, route) }
        }, onMap: onAdjust.map { adjust in { if let selected { adjust(selected) } } })
    }

    // MARK: Map and bar

    private func map(bottom: CGFloat) -> some View {
        RouteComparisonMap(routes: suggestions.map(\.route), selectedID: $selectedID, photos: stopPhotos, stages: selected.flatMap { stages[$0.route.id] } ?? [], covered: bottom)
            .safeAreaPadding(.top, 62)
            .safeAreaPadding(.bottom, bottom)
            .ignoresSafeArea()
    }

    private var bar: some View {
        HStack(spacing: 10) {
            if let onLeave {
                FloatingIconButton(symbol: "chevron.left", label: "Back to start", identifier: "planning.leave", action: onLeave)
            }
            requestPill
        }
    }

    @ViewBuilder private var requestPill: some View {
        let words = selected.map { RouteLocalizedCopy.shortRequest(of: $0.route, prompt: prompt, language: languageController.language) } ?? prompt
        let label = HStack(spacing: 8) {
            Text(words)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .lineLimit(isLarge ? 3 : 1)
            if onEditRequest != nil {
                Image(systemName: "pencil").font(.subheadline.weight(.semibold)).opacity(0.75)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(.capsule)
        Group {
            if let onEditRequest {
                Button(action: onEditRequest) { label }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .accessibilityHint(text("Changes your request. These routes stay until you plan again.",
                                            "Ändert deinen Wunsch. Diese Routen bleiben, bis du neu planst."))
            } else {
                label.glassEffect(.regular, in: .capsule)
            }
        }
        .accessibilityLabel(text("Built around “\(prompt)”", "Geplant nach „\(prompt)“"))
        .accessibilityIdentifier(PlanningAccessibilityID.requestSummary)
    }

    // MARK: Panel

    private func panel(openHeight: CGFloat) -> some View {
        PullUpPanel(isOpen: $isOpen, openHeight: openHeight,
                    toggleLabel: { $0 ? text("Show less", "Weniger zeigen") : text("Show photos and details", "Fotos und Details zeigen") },
                    toggleIdentifier: "planning.panel.toggle", scrollIdentifier: "planning.panel") {
            summary.padding(.horizontal, 20)
        } more: {
            details.padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 24)
        } actions: {
            actions.padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 20)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in if !isOpen { panelHeight = height } }
    }

    private var largeTextPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RouteComparisonMap(routes: suggestions.map(\.route), selectedID: $selectedID, photos: stopPhotos, stages: selected.flatMap { stages[$0.route.id] } ?? [])
                    .frame(height: 260)
                VStack(alignment: .leading, spacing: 20) {
                    requestPill
                    summary
                    actions
                    details
                }
                .padding(20)
            }
        }
        .accessibilityIdentifier("planning.panel")
        // The way back stays in reach on this long page.
        .overlay(alignment: .topLeading) {
            if let onLeave {
                FloatingIconButton(symbol: "chevron.left", label: "Back to start", identifier: "planning.leave", action: onLeave)
                    .padding(12)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let route = selected?.route {
                let copy = RouteLocalizedCopy(route: route, language: languageController.language)
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(copy.headline)
                            .font(.wanderfulScreenTitle)
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineLimit(RouteSuggestionsHeaderLayoutPolicy.lineLimit(for: dynamicTypeSize))
                            .accessibilityAddTraits(.isHeader)
                        Text(copy.reason)
                            .font(.subheadline)
                            .foregroundStyle(theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !isLarge { photoButton(route) }
                }
                RouteNumbers(route: route)
                if suggestions.count > 1 { switcher }
                if let days = dayEnds(route) { peekRow(days, identifier: "planning.daysPeek") }
                if let peek { peekRow(peek, identifier: "planning.notesPeek") }
            }
        }
        .animation(.smooth(duration: 0.25), value: selected?.id)
    }

    /// The first photo of the chosen route. It opens the photos and highlights below.
    @ViewBuilder private func photoButton(_ route: TrailRoute) -> some View {
        if let photos = galleries[route.id], let first = photos.first {
            Button { withAnimation(.snappy) { isOpen = true } } label: {
                Image(uiImage: first.image).resizable().scaledToFill()
                    .frame(width: 64, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if photos.count > 1 {
                            Text("\(photos.count)").font(.caption2.weight(.heavy)).monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.black.opacity(0.65), in: Capsule())
                                .padding(4)
                        }
                    }
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(text("\(photos.count) photos of this route", "\(photos.count) Fotos dieser Route"))
            .accessibilityIdentifier("planning.photos")
            .transition(.scale(scale: 0.8).combined(with: .opacity))
        }
    }

    // MARK: Shapes

    private var switcher: some View {
        let routes = suggestions.map(\.route)
        let tiles = ForEach(suggestions) { suggestion in
            shapeTile(suggestion, label: RouteLocalizedCopy(route: suggestion.route, language: languageController.language).switchLabel(among: routes))
        }
        return Group {
            if isLarge {
                VStack(spacing: 10) { tiles }
            } else if suggestions.count <= 2 {
                HStack(spacing: 10) { tiles }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) { tiles }.padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -20)
            }
        }
    }

    private func shapeTile(_ suggestion: RouteSuggestion, label: String) -> some View {
        let isOn = suggestion.id == selected?.id
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let copy = RouteLocalizedCopy(route: suggestion.route, language: languageController.language)
        return Button { selectedID = suggestion.id } label: {
            HStack(spacing: 10) {
                RouteShapeGlyph(route: suggestion.route, color: isOn ? theme.selection : theme.inkSecondary.opacity(0.7))
                    .frame(width: 34, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(copy.distance)
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(theme.ink)
                    Text(label)
                        .font(.footnote)
                        .foregroundStyle(isOn ? theme.onToken : theme.inkSecondary)
                        .lineLimit(isLarge ? nil : 1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .frame(minWidth: suggestions.count > 2 && !isLarge ? 158 : nil, minHeight: 72)
            .background(isOn ? theme.token : theme.inset, in: shape)
            .overlay { if isOn { shape.strokeBorder(theme.selection, lineWidth: 2) } }
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(copy.headline), \(copy.distance), \(copy.duration), \(copy.climb), \(label)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("route.choose.\(suggestion.route.id.uuidString)")
    }

    // MARK: Notes that matter now

    private struct Peek { let words: String; let symbol: String }

    /// The one remark worth a line before pulling the panel up.
    private var peek: Peek? {
        if startNote != nil || closerStart != nil {
            return Peek(words: text("Note about the start", "Hinweis zum Start"), symbol: "mappin.and.ellipse")
        }
        if selected?.route.dynamicWebResearchStatus == .unavailable {
            return Peek(words: text("Built from map data only", "Nur nach Kartendaten geplant"), symbol: "info.circle")
        }
        if selected?.route.dynamicRouteOutcome?.isPartial == true {
            return Peek(words: text("Some wishes stay open", "Einige Wünsche bleiben offen"), symbol: "checklist.unchecked")
        }
        return nil
    }

    /// Where the days end. The whole list is one tap away.
    private func dayEnds(_ route: TrailRoute) -> Peek? {
        guard let stages = stages[route.id], !stages.isEmpty else { return nil }
        let words = TripStageCopy(route: route, stages: stages, language: languageController.language).dayEnds
        return Peek(words: words ?? text("See all \(stages.count) days", "Alle \(stages.count) Tage ansehen"), symbol: "moon.stars")
    }

    private func peekRow(_ peek: Peek, identifier: String) -> some View {
        Button { withAnimation(.snappy) { isOpen = true } } label: {
            HStack(spacing: 8) {
                Image(systemName: peek.symbol).foregroundStyle(theme.meadowText)
                Text(peek.words)
                    .foregroundStyle(theme.ink)
                    .lineLimit(isLarge ? nil : 2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up").font(.caption.weight(.bold)).foregroundStyle(theme.inkSecondary)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(theme.inset, in: .rect(cornerRadius: 22, style: .continuous))
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(identifier)
    }

    // MARK: The two buttons

    private var actions: some View {
        VStack(spacing: 8) {
            let layout = isLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                if let selected {
                    if let onAdjust, RouteEditing.isOffered(for: selected.route) {
                        Button(text("Adjust", "Anpassen")) { onAdjust(selected) }
                            .buttonStyle(.quietLip)
                            .accessibilityHint(text("Change the way by hand or in your own words.", "Ändere den Weg von Hand oder mit deinen Worten."))
                            .accessibilityIdentifier("route.adjust")
                    }
                    takeButton(selected)
                }
            }
            if routeAccess?.offersFreeRoute == true {
                Text("The first route you open is free, including Route Guidance.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(theme.meadowText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(PlanningAccessibilityID.freeFirstRouteHint)
            }
        }
    }

    @ViewBuilder private func takeButton(_ suggestion: RouteSuggestion) -> some View {
        let presentation = localizedResearchPresentations[suggestion.id]
        let summary = RouteComparisonAccessibilitySummary(route: suggestion.route, comparisonLabel: suggestion.explanation,
                                                          researchPresentation: presentation, language: languageController.language)
        Group {
            if let outing, let onTake, let routeAccess {
                Button(text("Add to trip", "In den Ausflug")) { routeAccess.open(suggestion.route) { onTake(suggestion) } }
                    .accessibilityHint(text("Adds the route to \(outing.title).", "Legt die Route in „\(outing.title)“."))
            } else if let openThroughGate {
                Button(text("Take it", "Nehmen")) { openThroughGate(suggestion) }
            } else {
                NavigationLink(text("Take it", "Nehmen")) {
                    RouteDetailView(route: suggestion.route, researchPresentation: presentation, photoService: photoService)
                }
            }
        }
        .buttonStyle(.sun)
        .accessibilityLabel((outing == nil ? text("Take it. ", "Nehmen. ") : text("Add to trip. ", "In den Ausflug. ")) + summary.label)
        .accessibilityHint(summary.hint)
        .accessibilityInputLabels([outing == nil ? text("Take it", "Nehmen") : text("Add to trip", "In den Ausflug")])
        .accessibilityIdentifier("route.open.\(suggestion.route.id.uuidString)")
    }

    // MARK: Everything else

    private var details: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let startNote {
                PlanningNoticeView(message: startNote, symbol: "mappin.and.ellipse")
                    .accessibilityIdentifier(PlanningAccessibilityID.startNote)
            }
            if let closerStart, let onPlanFrom {
                CloserStartHint(start: closerStart) { onPlanFrom(closerStart) }
            }
            if let route = suggestions.first?.route, route.dynamicWebResearchStatus == .unavailable {
                RouteWebResearchUnavailableNotice(route: route)
            }
            if let route = selected?.route, let stages = stages[route.id], !stages.isEmpty { days(route, stages) }
            Text(routeCountTitle)
                .font(.wanderfulScreenTitle)
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(suggestions) { suggestion in
                RouteSuggestionCardRow(
                    suggestion: suggestion,
                    researchPresentation: localizedResearchPresentations[suggestion.id],
                    photoService: photoService,
                    onOpen: openThroughGate,
                    mediaHeight: isLarge ? 250 : 220,
                    identifierPrefix: "route.card.open."
                )
            }
            if localizedNotice != nil || requestedPreferenceDisclosure != nil || understanding?.hasPlanningDetails == true {
                DisclosureGroup(isExpanded: $showsPlanningNotes) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let understanding, understanding.hasPlanningDetails {
                            IntentUnderstandingView(understanding: understanding, style: .results)
                        }
                        if let notice = localizedNotice { PlanningNoticeView(message: notice, symbol: "info.circle.fill") }
                        if let requestedPreferenceDisclosure {
                            PlanningNoticeView(message: requestedPreferenceDisclosure, symbol: "checklist.unchecked")
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Text(text("Planning notes", "Planungshinweise"))
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(theme.ink)
                        .frame(minHeight: 44)
                }
                .tint(theme.inkSecondary)
            }
            Button(action: onStartOver) {
                Label("Plan something different", systemImage: "arrow.counterclockwise")
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .foregroundStyle(theme.onToken)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(theme.token, in: Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier(PlanningAccessibilityID.startOver)
            Text("Always check local rules, weather, trail conditions and water availability before starting.")
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private func days(_ route: TrailRoute, _ stages: [HikingStage]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text("Your \(stages.count) days", "Deine \(stages.count) Tage"))
                .font(.wanderfulScreenTitle)
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            TripStages(route: route, stages: stages, language: languageController.language, fill: theme.inset, nightFill: theme.panel, identifier: "planning.stage", onEnd: { dayEnd = DayEnd(day: $0) }) {
                text("Day \($0 + 1)", "Tag \($0 + 1)")
            }
        }
    }

    // MARK: Photos

    /// Verified photos of named stops, shown at their place on the map.
    private var stopPhotos: [String: UIImage] {
        guard let route = selected?.route, let photos = galleries[route.id] else { return [:] }
        return photos.reduce(into: [:]) { result, item in
            let stop = item.photo.stopID
            guard item.placeName != nil, result[stop] == nil else { return }
            result[stop] = item.image
        }
    }

    private func loadPhotos() async {
        guard let route = selected?.route, galleries[route.id] == nil else { return }
        await photoService.loadGalleryUpdates(stops: RouteCardPhotoEligibility.stops(on: route), path: route.path) { loaded in
            guard !Task.isCancelled, !loaded.isEmpty else { return }
            withAnimation(.smooth) { galleries[route.id] = loaded }
        }
    }

    // MARK: Derived copy

    /// Nil keeps the plain navigation link (no gate or no parent destination).
    private var openThroughGate: ((RouteSuggestion) -> Void)? {
        guard let routeAccess, let onOpenRoute else { return nil }
        let presentations = localizedResearchPresentations
        return { suggestion in
            routeAccess.open(suggestion.route) {
                onOpenRoute(OpenedRouteSuggestion(suggestion: suggestion, researchPresentation: presentations[suggestion.id]))
            }
        }
    }

    private var paywallFailureBinding: Binding<Bool> {
        Binding(
            get: { routeAccess?.failure != nil },
            set: { if !$0 { routeAccess?.failure = nil } }
        )
    }

    private var localizedNotice: String? {
        if let route = suggestions.first?.route, route.dynamicRouteOutcome != nil {
            return RouteLocalizedCopy(route: route, language: languageController.language).outcomeExplanation
        }
        return notice.map { PlanningLocalizedCopy.string($0, locale: languageController.language.locale) }
    }

    private var requestedPreferenceDisclosure: String? {
        var summaries: [String] = []
        for suggestion in suggestions {
            guard let metadata = suggestion.route.planningMetadata else { continue }
            for summary in RouteLocalizedCopy.requestedPreferences(metadata, language: languageController.language)
                where !summaries.contains(summary) {
                summaries.append(summary)
            }
        }
        guard !summaries.isEmpty else { return nil }
        return summaries.joined(separator: " · ") + (isGerman
            ? ". Das sind Planungswünsche und keine bestätigten Zusagen."
            : ". These are planning preferences, not verified guarantees.")
    }

    private var localizedResearchPresentations: [UUID: ResearchRoutePresentation] {
        researchPresentations.mapValues {
            ResearchPresentationLocalizer.localized($0, language: languageController.language)
        }
    }

    private var routeCountTitle: String {
        let loops = !suggestions.isEmpty && suggestions.allSatisfy { $0.route.routeType == .loop }
        let count = suggestions.count
        if isGerman { return "\(count) " + (loops ? (count == 1 ? "Rundtour" : "Rundtouren") : (count == 1 ? "Route" : "Routen")) }
        return "\(count) " + (loops ? (count == 1 ? "loop" : "loops") : (count == 1 ? "route" : "routes"))
    }
}

struct OpenedRouteSuggestion: Hashable, Identifiable {
    let suggestion: RouteSuggestion
    let researchPresentation: ResearchRoutePresentation?

    var id: UUID { suggestion.id }
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.suggestion == rhs.suggestion }
    func hash(into hasher: inout Hasher) { hasher.combine(suggestion) }
}

enum RouteSuggestionsHeaderLayoutPolicy {
    static func lineLimit(for size: DynamicTypeSize) -> Int? {
        size.isAccessibilitySize ? nil : 3
    }
}
