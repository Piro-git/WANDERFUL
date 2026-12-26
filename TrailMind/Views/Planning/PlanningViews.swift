import SwiftUI

enum PlanningAccessibilityID {
    static let promptInput = "composer.prompt"
    static let submit = "composer.submit"
    static let loading = "planning.loading"
    static let clarificationQuestion = "planning.clarification.question"
    static let clarificationAnswer = "planning.clarification.answer"
    static let clarificationContinue = "planning.clarification.continue"
    static let clarificationOneDayInstead = "planning.clarification.oneDayInstead"
    static let clarificationGivenStart = "planning.clarification.givenStart"
    static let clarificationMultiDayTour = "planning.clarification.tripLength.multiDay"
    static let clarificationDayRoute = "planning.clarification.tripLength.dayRoute"
    static let cancel = "generation.cancel"
    static let retry = "planning.retry"
    static let editPrompt = "planning.editPrompt"
    static let error = "planning.error"
    static let noRoutes = "planning.noRoutes"
    static let cancelled = "planning.cancelled"
    static let suggestions = "planning.suggestions"
    static let requestSummary = "planning.requestSummary"
    static let freeFirstRouteHint = "planning.freeFirstRouteHint"
    static let startOver = "planning.startOver"
    static let startNote = "planning.startNote"
    static let closerStart = "planning.closerStart"
}

struct GeneratingRouteView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let planner: PlannerViewModel
    @ScaledMetric(relativeTo: .subheadline) private var stageIconSize: CGFloat = 22

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: planner.cancelGeneration)
                    .font(.headline)
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 48)
                    .background(theme.surface, in: Capsule())
                    .accessibilityIdentifier(PlanningAccessibilityID.cancel)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 18) {
                    TrailBuddyPlanningScene()
                        .frame(height: dynamicTypeSize.isAccessibilitySize ? 150 : 180)

                    VStack(spacing: 10) {
                        Text(isGerman ? "Deine Route entsteht" : "Planning your route")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .foregroundStyle(theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(currentTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.inkSecondary)
                            .accessibilityIdentifier("planning.currentStage")
                        Text("“\(planner.prompt)”")
                            .font(.subheadline)
                            .foregroundStyle(theme.inkSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .background(SpeechCardShape(cornerRadius: 22).fill(theme.surface))

                    if let understanding = planner.understanding, understanding.summary != nil {
                        DisclosureGroup(isGerman ? "Deine Anfrage" : "Your request") {
                            IntentUnderstandingView(understanding: understanding, style: .results)
                        }
                        .font(.subheadline)
                        .foregroundStyle(theme.ink)
                        .padding(16)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20))
                    }

                    VStack(spacing: 0) {
                        ForEach(planner.generationStages) { stage in
                            HStack(alignment: .top, spacing: 12) {
                                stageIndicator(for: stage.status)
                                    .font(.system(size: stageIconSize, weight: .semibold))
                                    .frame(width: stageIconSize, height: stageIconSize)
                                    .accessibilityHidden(true)
                                Text(stageTitle(stage))
                                    .font(.subheadline.weight(stage.status == .active ? .bold : .medium))
                                    .foregroundStyle(stage.status == .pending ? theme.inkSecondary : theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 13)
                            .accessibilityElement(children: .combine)
                            .accessibilityValue(statusLabel(stage.status))
                            .accessibilityIdentifier("planning.stage.\(stage.stage.rawValue)")
                            if stage.id != planner.generationStages.last?.id { Divider() }
                        }
                        Divider().padding(.vertical, 8)
                        Text(isGerman ? "Start und Ziel suchen · Route auf kartierten Wegen berechnen" : planner.generationFooter)
                            .font(.caption)
                            .foregroundStyle(theme.inkSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .wanderfulCard()
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, WanderfulTabBar.barHeight + WanderfulTabBar.humpRise + 28)
            }
        }
        .background {
            LinearGradient(colors: [theme.valleyTop, theme.valleyBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(PlanningAccessibilityID.loading)
    }

    private var isGerman: Bool { languageController.language == .german }
    private var currentTitle: String {
        planner.generationStages.first { $0.status == .active }.map(stageTitle)
            ?? (isGerman ? "Route wird vorbereitet" : "Preparing your route")
    }

    private func stageTitle(_ stage: PlannerViewModel.GenerationStageState) -> String {
        guard isGerman else { return stage.title }
        switch stage.stage {
        case .understanding: return "Deine Anfrage verstehen"
        case .locations: return "Start und Ziel finden"
        case .routing: return "Die Route berechnen"
        case .preparation: return "Karte und Routendetails vorbereiten"
        }
    }

    @ViewBuilder
    private func stageIndicator(for status: PlannerViewModel.GenerationStageStatus) -> some View {
        switch status {
        case .completed:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.meadowText)
        case .active:
            WanderfulIconImage(.spark, size: 22, relativeTo: .subheadline).foregroundStyle(theme.meadowText)
        case .pending:
            Image(systemName: "circle").foregroundStyle(theme.inkSecondary.opacity(0.6))
        case .failed:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(theme.warning)
        }
    }

    private func statusLabel(_ status: PlannerViewModel.GenerationStageStatus) -> String {
        switch status {
        case .completed: isGerman ? "Abgeschlossen" : "Completed"
        case .active: isGerman ? "In Bearbeitung" : "In progress"
        case .pending: isGerman ? "Ausstehend" : "Pending"
        case .failed: isGerman ? "Fehlgeschlagen" : "Failed"
        }
    }
}

/// A decorative planning doodle, never a map or a claim about the route being built.
/// Native phases stop with the view; Reduce Motion/background removes the animator entirely.
private struct TrailBuddyPlanningScene: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30).fill(theme.skyTop)
            Ellipse().fill(theme.meadow.opacity(0.18))
                .frame(width: 230, height: 30).offset(y: 77)

            planningSketch
                .frame(width: 125, height: 90)
                .rotationEffect(.degrees(-12))
                .offset(x: -63, y: 44)

            Group {
                if reduceMotion || scenePhase != .active {
                    buddy
                } else {
                    buddy.phaseAnimator(PlanningPose.allCases) { content, pose in
                        content
                            .scaleEffect(x: pose == .crouch ? 1.04 : 1, y: pose == .crouch ? 0.94 : 1, anchor: .bottom)
                            .rotationEffect(.degrees(pose.tilt), anchor: .bottom)
                            .offset(x: pose == .ponder ? -4 : 0, y: pose.lift)
                    } animation: { pose in
                        switch pose {
                        case .ponder: .easeInOut(duration: 1.1)
                        case .look: .easeInOut(duration: 0.85)
                        case .crouch: .easeInOut(duration: 0.22)
                        case .hop: .easeOut(duration: 0.3)
                        case .rest: .spring(duration: 0.5, bounce: 0.2)
                        }
                    }
                }
            }
            .offset(x: 38, y: 0)

            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<3) { index in
                    Circle().fill(theme.inkSecondary.opacity(0.65))
                        .frame(width: CGFloat(5 + index * 2), height: CGFloat(5 + index * 2))
                }
            }
            .padding(12)
            .background(theme.surface, in: Capsule())
            .offset(x: -38, y: -70)
        }
        .accessibilityHidden(true)
    }

    private var buddy: some View { WanderfulMascot().frame(width: 128, height: 156) }

    private var planningSketch: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(theme.surface)
                .overlay { RoundedRectangle(cornerRadius: 14).stroke(theme.outline.opacity(0.5), lineWidth: 1) }
            Image(systemName: "map")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(theme.meadowText.opacity(0.7))
            Image(systemName: "pencil.tip")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(theme.ink)
                .offset(x: 37, y: 17)
        }
    }

    private enum PlanningPose: CaseIterable, Equatable {
        case ponder, look, crouch, hop, rest
        var tilt: Double {
            switch self { case .ponder: -5; case .look: 4; case .crouch: -2; case .hop: 2; case .rest: 0 }
        }
        var lift: CGFloat { self == .hop ? -15 : self == .crouch ? 3 : 0 }
    }
}

enum PlanningLocalizedCopy {
    private static let extraSearchSentence = "No extra route search was started."

    static func string(_ value: String, locale: Locale) -> String {
        guard let code = locale.language.languageCode?.identifier,
              let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return value }
        func lookup(_ key: String) -> String {
            bundle.localizedString(forKey: key, value: key, table: nil)
        }
        // Planner messages may end with a fixed second sentence.
        let suffix = " " + extraSearchSentence
        if value.hasSuffix(suffix), value.count > suffix.count {
            return lookup(String(value.dropLast(suffix.count))) + " " + lookup(extraSearchSentence)
        }
        // Messages quoting the user's own place keep that text verbatim.
        for (prefix, end) in quotedPlaceTemplates {
            let closing = "”" + end
            guard value.hasPrefix(prefix), value.hasSuffix(closing),
                  value.count > prefix.count + closing.count else { continue }
            let query = String(value.dropFirst(prefix.count).dropLast(closing.count))
            let key = prefix + "%@" + closing
            let format = lookup(key)
            if format != key { return String(format: format, query) }
        }
        return lookup(value)
    }

    private static let quotedPlaceTemplates: [(prefix: String, end: String)] = [
        ("Wanderful couldn’t find “", ". Check the spelling or choose a nearby trailhead."),
        ("Wanderful needs a more specific town, valley or trailhead for “", "."),
    ]
}

struct PlanningClarificationView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.locale) private var locale
    @FocusState private var isTextAnswerFocused: Bool
    let clarification: PlannerViewModel.PendingClarification
    let onSubmit: (PlannerViewModel.ClarificationAnswer) -> Void
    let onCancel: () -> Void
    let onEditPrompt: () -> Void
    /// Offered only when the request's own words made it a multi-day tour.
    var onPlanOneDay: (() -> Void)? = nil
    @State private var textAnswer = ""
    @State private var routeTypeSelection: TrailRouteType?
    @State private var selectedLocationCandidateID: String?

    var body: some View {
        ScrollView {
            VStack(spacing: TrailSpacing.section) {
                ClarificationHeader(originalPrompt: clarification.originalPrompt)

                VStack(alignment: .leading, spacing: 18) {
                    Group {
                        if isMultiDay {
                            // Two questions can follow (start, then end): name the tour, not "one" detail.
                            Label("Multi-day", systemImage: "calendar")
                        } else {
                            Label("One quick detail", systemImage: "questionmark.bubble.fill")
                        }
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.moss)

                    if let multiDayStartName {
                        Label("Start: \(multiDayStartName)", systemImage: "mappin.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.graphite)
                            .accessibilityIdentifier(PlanningAccessibilityID.clarificationGivenStart)
                    }

                    Text(locale.language.languageCode?.identifier == "de"
                         ? (clarification.germanQuestion ?? PlanningLocalizedCopy.string(clarification.question, locale: locale))
                         : clarification.question)
                        .font(.trailSection)
                        .foregroundStyle(theme.graphite)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(PlanningAccessibilityID.clarificationQuestion)

                    if let supportingText = clarification.supportingText {
                        Text(locale.language.languageCode?.identifier == "de"
                             ? (clarification.germanSupportingText ?? PlanningLocalizedCopy.string(supportingText, locale: locale))
                             : supportingText)
                            .font(.subheadline)
                            .foregroundStyle(theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let researchClarificationPresentation {
                        ResearchClarificationContextView(
                            presentation: researchClarificationPresentation
                        )
                    }

                    answerContent

                    // The trip-length choice answers with one tap; every other question continues.
                    if clarification.kind != .tripLength {
                        PrimaryButton(title: "Continue", symbol: "arrow.right") {
                            submitAnswer()
                        }
                        .disabled(!canContinue)
                        .opacity(canContinue ? 1 : 0.45)
                        .accessibilityIdentifier(PlanningAccessibilityID.clarificationContinue)
                    }

                    if let onPlanOneDay {
                        Button("Plan a one-day route instead", action: onPlanOneDay)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.forest)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                            .buttonStyle(.plain)
                            .accessibilityHint("Plans this request as a route for one day, without the multi-day questions.")
                            .accessibilityIdentifier(PlanningAccessibilityID.clarificationOneDayInstead)
                    }
                }
                .trailCard()

                HStack(spacing: 12) {
                    Button("Edit prompt", action: onEditPrompt)
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(PlanningAccessibilityID.editPrompt)

                    Button("Cancel", role: .cancel, action: onCancel)
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(PlanningAccessibilityID.cancel)
                }

                if clarification.kind != .tripLength {
                    Text("Wanderful will only add this answer to the missing part of your request.")
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(TrailSpacing.page)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Clarify route")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    isTextAnswerFocused = false
                }
                .accessibilityIdentifier("composer.keyboardDone")
            }
        }
    }

    @ViewBuilder
    private var answerContent: some View {
        switch clarification.kind {
        case .location:
            VStack(alignment: .leading, spacing: 12) {
                if !clarification.locationCandidates.isEmpty {
                    Text("Matching places")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(theme.moss)
                        .textCase(.uppercase)
                        .tracking(0.7)

                    ForEach(clarification.locationCandidates) { candidate in
                        ClarificationLocationChoiceButton(
                            candidate: candidate,
                            isSelected: selectedLocationCandidateID == candidate.id
                        ) {
                            selectedLocationCandidateID = candidate.id
                            textAnswer = ""
                            isTextAnswerFocused = false
                        }
                    }
                }

                if clarification.allowsFreeText {
                    if !clarification.locationCandidates.isEmpty {
                        Text("Or enter a specific starting area")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.secondaryText)
                    }

                    TextField("Town, valley or trailhead", text: $textAnswer)
                        .focused($isTextAnswerFocused)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 15)
                        .padding(.vertical, 14)
                        .frame(minHeight: 52)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(theme.forest.opacity(0.12), lineWidth: 1)
                        }
                        .onChange(of: textAnswer) { _, newValue in
                            if !newValue.isEmpty {
                                selectedLocationCandidateID = nil
                            }
                        }
                        .accessibilityLabel("Specific town, valley or trailhead")
                        .accessibilityHint("Enter a precise place Wanderful can use to calculate the route.")
                        .accessibilityIdentifier(PlanningAccessibilityID.clarificationAnswer)
                }
            }

        case .routeType:
            VStack(spacing: 10) {
                ClarificationChoiceButton(
                    title: "Loop route",
                    symbol: "arrow.trianglehead.2.clockwise.rotate.90",
                    isSelected: routeTypeSelection == .loop
                ) {
                    routeTypeSelection = .loop
                }
                ClarificationChoiceButton(
                    title: "Route to a destination",
                    symbol: "point.bottomleft.forward.to.point.topright.scurvepath",
                    isSelected: routeTypeSelection == .pointToPoint
                ) {
                    routeTypeSelection = .pointToPoint
                }
            }
            .accessibilityIdentifier(PlanningAccessibilityID.clarificationAnswer)

        case .tripLength:
            VStack(spacing: 10) {
                TripLengthChoiceButton(title: "Multi-day tour", symbol: "calendar") {
                    onSubmit(.tripLength(.multiDay))
                }
                .accessibilityIdentifier(PlanningAccessibilityID.clarificationMultiDayTour)
                TripLengthChoiceButton(title: "Day route", symbol: "sun.max") {
                    onSubmit(.tripLength(.dayRoute))
                }
                .accessibilityIdentifier(PlanningAccessibilityID.clarificationDayRoute)
            }
        }
    }

    private var isMultiDay: Bool {
        clarification.intent.routeType == .multiDay
    }

    /// The start already given, shown on the multi-day end question.
    private var multiDayStartName: String? {
        guard isMultiDay, case .location(.endLocationQuery) = clarification.kind else { return nil }
        let name = clarification.preparedAttempt?.selectedLocations[.startLocationQuery]?.name
            ?? clarification.intent.startLocationQuery
        return name.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    }

    private var canContinue: Bool {
        switch clarification.kind {
        case .location:
            selectedLocationCandidateID != nil
                || !textAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .routeType:
            routeTypeSelection != nil
        case .tripLength:
            false
        }
    }

    private var researchClarificationPresentation:
        ResearchClarificationPresentation?
    {
        ResearchPresentationProjector.clarificationPresentation(
            context: clarification.researchClarificationContext
        ).map {
            ResearchPresentationLocalizer.localized(
                $0,
                language: locale.language.languageCode?.identifier == "de" ? .german : .english
            )
        }
    }

    private func submitAnswer() {
        switch clarification.kind {
        case .location:
            if let selectedLocationCandidateID,
               let candidate = clarification.locationCandidates.first(where: { $0.id == selectedLocationCandidateID }) {
                onSubmit(.locationCandidate(candidate))
            } else {
                onSubmit(.text(textAnswer))
            }
        case .routeType:
            guard let routeTypeSelection else { return }
            onSubmit(.routeType(routeTypeSelection))
        case .tripLength:
            return
        }
    }
}

/// One of the two answers to "Multi-day tour or day route?". A tap answers at once.
private struct TripLengthChoiceButton: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .foregroundStyle(theme.moss)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(LocalizedStringKey(title))
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.secondaryText)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(theme.graphite)
            .padding(.horizontal, 15)
            .padding(.vertical, 14)
            .frame(minHeight: 52)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(theme.forest.opacity(0.1), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct ClarificationLocationChoiceButton: View {
    @Environment(TrailTheme.self) private var theme
    let candidate: LocationCandidate
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.moss)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.graphite)
                        .multilineTextAlignment(.leading)
                    Text(LocalizedStringKey(candidate.semanticKind.userFacingLabel))
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? theme.moss : theme.secondaryText.opacity(0.4))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(minHeight: 56)
            .background(
                isSelected ? theme.mossSoft.opacity(0.7) : theme.surface,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? theme.moss.opacity(0.45) : theme.forest.opacity(0.1), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(LocalizedStringKey(candidate.semanticKind.isUsableRouteAnchor
            ? "Selects this place for route planning."
            : "This is a broad area and still needs a specific town, valley or trailhead.")))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Selected" : "Not selected")))
    }

    private var symbol: String {
        switch candidate.semanticKind {
        case .settlement:
            "building.2.fill"
        case .trailhead:
            "figure.hiking"
        case .landmark:
            "mappin.and.ellipse"
        case .park:
            "tree.fill"
        case .mountainRange, .broadRegion:
            "mountain.2.fill"
        case .unknown:
            "mappin"
        }
    }
}

private struct ClarificationHeader: View {
    @Environment(TrailTheme.self) private var theme
    let originalPrompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your request")
                .font(.caption.weight(.bold))
                .foregroundStyle(theme.moss)
                .textCase(.uppercase)
                .tracking(0.8)
            Text("“\(originalPrompt)”")
                .font(.body)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ClarificationChoiceButton: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .frame(width: 24)
                Text(LocalizedStringKey(title))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? theme.moss : theme.secondaryText.opacity(0.4))
            }
            .foregroundStyle(theme.graphite)
            .padding(.horizontal, 15)
            .padding(.vertical, 14)
            .frame(minHeight: 52)
            .background(
                isSelected ? theme.mossSoft.opacity(0.7) : theme.surface,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? theme.moss.opacity(0.45) : theme.forest.opacity(0.1), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Selected" : "Not selected")))
    }
}

enum PlanningRecoveryPresentation: Equatable {
    case error
    case noRoutes
    case cancelled

    var title: String {
        switch self {
        case .error:
            "We couldn’t finish that route"
        case .noRoutes:
            "No mapped route found"
        case .cancelled:
            "Planning cancelled"
        }
    }

    var symbol: String {
        switch self {
        case .error:
            "exclamationmark.triangle.fill"
        case .noRoutes:
            "map.fill"
        case .cancelled:
            "xmark.circle.fill"
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .error:
            PlanningAccessibilityID.error
        case .noRoutes:
            PlanningAccessibilityID.noRoutes
        case .cancelled:
            PlanningAccessibilityID.cancelled
        }
    }
}

struct PlanningRecoveryView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.locale) private var locale
    let recovery: PlannerViewModel.PlanningRecovery
    let presentation: PlanningRecoveryPresentation
    let onRetry: () -> Void
    let onEditPrompt: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: TrailSpacing.section) {
                Spacer(minLength: 44)

                Image(systemName: presentation.symbol)
                    .font(.system(size: 46, weight: .medium))
                    .foregroundStyle(presentation == .error ? theme.warning : theme.forest)
                    .frame(width: 96, height: 96)
                    .background(theme.mossSoft.opacity(0.55), in: Circle())

                VStack(spacing: 10) {
                    Text(LocalizedStringKey(presentation.title))
                        .font(.trailTitle)
                        .multilineTextAlignment(.center)

                    Text(recovery.messageIsLocalized ? recovery.message : PlanningLocalizedCopy.string(recovery.message, locale: locale))
                        .font(.body)
                        .foregroundStyle(theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("Your request")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(theme.moss)
                        .textCase(.uppercase)
                        .tracking(0.8)
                    Text("“\(recovery.originalPrompt)”")
                        .font(.subheadline)
                        .foregroundStyle(theme.graphite)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .trailCard()

                if let researchClarificationPresentation {
                    ResearchClarificationContextView(
                        presentation: researchClarificationPresentation
                    )
                }

                VStack(spacing: 12) {
                    PrimaryButton(title: "Try again", symbol: "arrow.clockwise", action: onRetry)
                        .accessibilityIdentifier(PlanningAccessibilityID.retry)

                    Button("Edit prompt", action: onEditPrompt)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.forest)
                        .accessibilityIdentifier(PlanningAccessibilityID.editPrompt)
                }
            }
            .padding(TrailSpacing.page)
        }
        .accessibilityIdentifier(presentation.accessibilityIdentifier)
        .navigationTitle("Route planning")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var researchClarificationPresentation:
        ResearchClarificationPresentation?
    {
        ResearchPresentationProjector.clarificationPresentation(
            context: recovery.researchClarificationContext
        ).map {
            ResearchPresentationLocalizer.localized(
                $0,
                language: locale.language.languageCode?.identifier == "de" ? .german : .english
            )
        }
    }
}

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
    @State private var showsPlanningNotes = false
    private let researchPresentations: [
        UUID: ResearchRoutePresentation
    ]

    init(
        prompt: String,
        suggestions: [RouteSuggestion],
        notice: String?,
        researchContext:
            PlannerViewModel.ResearchPlanningContext? = nil,
        understanding: IntentUnderstanding? = nil,
        startNote: String? = nil,
        closerStart: ResearchRouteStart? = nil,
        onPlanFrom: ((ResearchRouteStart) -> Void)? = nil,
        onStartOver: @escaping () -> Void,
        onOpenRoute: ((OpenedRouteSuggestion) -> Void)? = nil
    ) {
        self.prompt = prompt
        self.suggestions = suggestions
        self.notice = notice
        self.understanding = understanding
        self.startNote = startNote
        self.closerStart = closerStart
        self.onPlanFrom = onPlanFrom
        self.onStartOver = onStartOver
        self.onOpenRoute = onOpenRoute
        researchPresentations =
            ResearchPresentationProjector.routePresentations(
                suggestions: suggestions,
                context: researchContext
            )
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                resultsHeader

                ForEach(suggestions) { suggestion in
                    RouteSuggestionCardRow(
                        suggestion: suggestion,
                        researchPresentation: localizedResearchPresentations[suggestion.id],
                        onOpen: openThroughGate,
                        mediaHeight: dynamicTypeSize.isAccessibilitySize ? 250 : 220
                    )
                }

                Button(action: onStartOver) {
                    Label("Plan something different", systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(PlanningAccessibilityID.startOver)

                Text("Always check local rules, weather, trail conditions and water availability before starting.")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, WanderfulTabBar.humpRise + 40)
        }
        .background {
            LinearGradient(colors: [theme.valleyTop, theme.valleyBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .accessibilityIdentifier(PlanningAccessibilityID.suggestions)
        .alert(
            "Subscription options unavailable",
            isPresented: paywallFailureBinding
        ) {
            Button("Try again") { routeAccess?.retry() }
            Button("Cancel", role: .cancel) { routeAccess?.cancelRetry() }
        } message: {
            Text("Check your internet connection and try again. If the problem continues, reopen Wanderful.")
        }
        .navigationTitle("Your routes")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var resultsHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let location = suggestions.first?.route.location, !location.isEmpty,
                       suggestions.allSatisfy({ $0.route.location == location }) {
                        Text(location).font(.caption.weight(.semibold))
                    }
                    Text(routeCountTitle)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: .bottomTrailing) {
                    Image("wf.home.scene").resizable().scaledToFill()
                        .frame(width: 108, height: 72).clipped()
                    WanderfulMascot().frame(width: 40, height: 52).padding(.trailing, 8)
                }
                .accessibilityHidden(true)
            }
            .foregroundStyle(theme.ink)
            .padding(.leading, 14)
            .background(theme.skyTop, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                Text("Built around “\(prompt)”")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(PlanningAccessibilityID.requestSummary)
                if let route = suggestions.first?.route, route.dynamicWebResearchStatus == .unavailable {
                    RouteWebResearchUnavailableNotice(route: route)
                }
                requestChips
                if let startNote {
                    PlanningNoticeView(message: startNote, symbol: "mappin.and.ellipse")
                        .accessibilityIdentifier(PlanningAccessibilityID.startNote)
                }
                if let closerStart, let onPlanFrom {
                    CloserStartHint(start: closerStart) { onPlanFrom(closerStart) }
                }
                if routeAccess?.offersFreeRoute == true {
                    Label("The first route you open is free, including Route Guidance.", systemImage: "gift.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(theme.meadowText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(PlanningAccessibilityID.freeFirstRouteHint)
                }
                if localizedNotice != nil || requestedPreferenceDisclosure != nil || understanding?.hasPlanningDetails == true {
                    DisclosureGroup(isGerman ? "Planungshinweise" : "Planning notes", isExpanded: $showsPlanningNotes) {
                        if let understanding, understanding.hasPlanningDetails {
                            IntentUnderstandingView(understanding: understanding, style: .results)
                        }
                        if let notice = localizedNotice { PlanningNoticeView(message: notice, symbol: "info.circle.fill") }
                        if let requestedPreferenceDisclosure {
                            PlanningNoticeView(message: requestedPreferenceDisclosure, symbol: "checklist.unchecked")
                        }
                    }
                    .font(.footnote)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SpeechCardShape(cornerRadius: 22).fill(theme.surface))
        }
    }

    @ViewBuilder
    private var requestChips: some View {
        if let metadata = suggestions.first?.route.planningMetadata, let route = suggestions.first?.route {
            let copy = RouteLocalizedCopy(route: route, language: languageController.language)
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            layout {
                requestChip(copy.activity, icon: WanderfulIcon(activity: metadata.activityType))
                requestChip(copy.routeType, icon: metadata.routeType == .loop ? .loop : .pointToPoint)
                if let distance = metadata.targetDistanceKm {
                    requestChip(RouteDisplayFormat.distance(kilometers: distance, language: languageController.language), icon: .pointToPoint)
                }
            }
        }
    }

    private func requestChip(_ title: String, icon: WanderfulIcon) -> some View {
        HStack(spacing: 4) {
            WanderfulIconImage(icon, size: 16, relativeTo: .caption)
            Text(title).font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var isGerman: Bool { languageController.language == .german }

    /// Nil keeps the plain navigation link (no gate or no parent destination).
    private var openThroughGate: ((RouteSuggestion) -> Void)? {
        guard let routeAccess, let onOpenRoute else { return nil }
        let presentations = localizedResearchPresentations
        return { suggestion in
            routeAccess.open(suggestion.route) {
                onOpenRoute(OpenedRouteSuggestion(
                    suggestion: suggestion,
                    researchPresentation: presentations[suggestion.id]
                ))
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

private struct PlanningNoticeView: View {
    @Environment(TrailTheme.self) private var theme
    let message: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(theme.moss)
                .accessibilityHidden(true)
            Text(message)
                .font(.footnote)
                .foregroundStyle(theme.graphite)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(theme.sand.opacity(0.62), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
    }
}

/// The user's own start stays. This offers a shorter day from a place closer to the sight.
private struct CloserStartHint: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    let start: ResearchRouteStart
    let onPlan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(message, systemImage: "arrow.down.right.and.arrow.up.left")
                .font(.footnote)
                .foregroundStyle(theme.graphite)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onPlan) {
                Text(isGerman ? "Ab \(place) planen" : "Plan from \(place)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.forest)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(PlanningAccessibilityID.closerStart)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.sand.opacity(0.62), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var isGerman: Bool { languageController.language == .german }
    private var place: String { start.label(languageController.language) }
    private var message: String {
        guard let meters = start.thereAndBackMeters else {
            return isGerman ? "Kürzer ab \(place)." : "Shorter from \(place)."
        }
        let kilometers = Int((meters / 1_000).rounded())
        return isGerman ? "Kürzer ab \(place): etwa \(kilometers) km hin und zurück."
            : "Shorter from \(place): about \(kilometers) km there and back."
    }
}

struct RouteWebResearchUnavailableNotice: View {
    let route: TrailRoute

    private var providerName: String {
        guard case let .routed(evidence) = route.provenance else { return "OpenStreetMap" }
        return evidence.provider.displayName
    }

    @Environment(\.locale) private var locale

    var body: some View {
        PlanningNoticeView(
            message: PlanningLocalizedCopy.string(
                "Web sources could not be verified. This route is based on map data and GraphHopper routing.",
                locale: locale
            ).replacingOccurrences(of: "GraphHopper", with: providerName),
            symbol: "info.circle"
        )
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("route.webResearchUnavailable")
    }
}
