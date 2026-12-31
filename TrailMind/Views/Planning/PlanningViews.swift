import SwiftUI

enum PlanningAccessibilityID {
    static let promptInput = "composer.prompt"
    static let submit = "composer.submit"
    static let loading = "planning.loading"
    static let clarificationQuestion = "planning.clarification.question"
    static let clarificationAnswer = "planning.clarification.answer"
    static let clarificationContinue = "planning.clarification.continue"
    static let clarificationFromHere = "planning.clarification.fromHere"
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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

    private var isGerman: Bool { locale.language.languageCode?.identifier == "de" }

    var body: some View {
        BuddyPage(pose: .map, onClose: onCancel) {
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center, spacing: 6) {
                if isMultiDay {
                    // Two questions can follow (start, then end): name the tour, not "one" detail.
                    Label("Multi-day", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.meadowText)
                }
                Text(isGerman ? (clarification.germanQuestion ?? PlanningLocalizedCopy.string(clarification.question, locale: locale))
                     : clarification.question)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(PlanningAccessibilityID.clarificationQuestion)
            }
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                if let multiDayStartName {
                    Label("Start: \(multiDayStartName)", systemImage: "mappin.circle.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(theme.ink)
                        .accessibilityIdentifier(PlanningAccessibilityID.clarificationGivenStart)
                }
                if let supportingText = clarification.supportingText {
                    Text(isGerman ? (clarification.germanSupportingText ?? PlanningLocalizedCopy.string(supportingText, locale: locale))
                         : supportingText)
                        .font(.body)
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let researchClarificationPresentation {
                    ResearchClarificationContextView(presentation: researchClarificationPresentation)
                }

                answerContent

                // The trip-length choice answers with one tap; every other question continues.
                if clarification.kind != .tripLength {
                    Button("Continue", action: submitAnswer)
                        .buttonStyle(.sun)
                        .disabled(!canContinue)
                        .accessibilityIdentifier(PlanningAccessibilityID.clarificationContinue)
                }

                if let onPlanOneDay {
                    Button("Plan a one-day route instead", action: onPlanOneDay)
                        .buttonStyle(.quietLip)
                        .accessibilityHint("Plans this request as a route for one day, without the multi-day questions.")
                        .accessibilityIdentifier(PlanningAccessibilityID.clarificationOneDayInstead)
                }

                RequestQuote(prompt: clarification.originalPrompt, onEdit: onEditPrompt)

                if clarification.kind != .tripLength {
                    Text("Wanderful will only add this answer to the missing part of your request.")
                        .font(.footnote)
                        .foregroundStyle(theme.inkSecondary)
                }
            }
        }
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
                        .font(.wanderfulCardTitle)
                        .foregroundStyle(theme.ink)
                        .accessibilityAddTraits(.isHeader)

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

                if offersFromHere {
                    AnswerRow(title: Text(isGerman ? "Von hier" : "From here"), symbol: "location.fill") {
                        isTextAnswerFocused = false
                        onSubmit(.text(CurrentLocationAwareResolver.query(in: isGerman ? .german : .english)))
                    }
                    .accessibilityHint(isGerman ? "Nutzt einmal deinen Standort als Start." : "Uses your location once as the start.")
                    .accessibilityIdentifier(PlanningAccessibilityID.clarificationFromHere)
                }

                if clarification.allowsFreeText {
                    if !clarification.locationCandidates.isEmpty {
                        Text("Or enter a specific starting area")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.inkSecondary)
                    }

                    TextField("Town, valley or trailhead", text: $textAnswer)
                        .focused($isTextAnswerFocused)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { if canContinue { submitAnswer() } }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .frame(minHeight: 56)
                        .background(theme.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(isTextAnswerFocused ? theme.selection : theme.tileLine, lineWidth: 2)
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
                AnswerRow(title: Text("Loop route"), symbol: "arrow.trianglehead.2.clockwise.rotate.90",
                          isSelected: routeTypeSelection == .loop) { routeTypeSelection = .loop }
                AnswerRow(title: Text("Route to a destination"), symbol: "point.bottomleft.forward.to.point.topright.scurvepath",
                          isSelected: routeTypeSelection == .pointToPoint) { routeTypeSelection = .pointToPoint }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(PlanningAccessibilityID.clarificationAnswer)

        case .tripLength:
            VStack(spacing: 10) {
                AnswerRow(title: Text("Multi-day tour"), symbol: "calendar") { onSubmit(.tripLength(.multiDay)) }
                    .accessibilityIdentifier(PlanningAccessibilityID.clarificationMultiDayTour)
                AnswerRow(title: Text("Day route"), symbol: "sun.max") { onSubmit(.tripLength(.dayRoute)) }
                    .accessibilityIdentifier(PlanningAccessibilityID.clarificationDayRoute)
            }
        }
    }

    private var isMultiDay: Bool {
        clarification.intent.routeType == .multiDay
    }

    /// The phone's position answers an open start question. It stays on offer after a failed
    /// reading, so the person can try again.
    private var offersFromHere: Bool {
        guard case .location(.startLocationQuery) = clarification.kind else { return false }
        return clarification.locationCandidates.isEmpty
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

private struct ClarificationLocationChoiceButton: View {
    let candidate: LocationCandidate
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        AnswerRow(title: Text(candidate.displayName), detail: Text(LocalizedStringKey(candidate.semanticKind.userFacingLabel)),
                  symbol: symbol, isSelected: isSelected, action: action)
            .accessibilityHint(Text(LocalizedStringKey(candidate.semanticKind.isUsableRouteAnchor
                ? "Selects this place for route planning."
                : "This is a broad area and still needs a specific town, valley or trailhead.")))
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

/// The user's own words with a way back to them.
private struct RequestQuote: View {
    @Environment(TrailTheme.self) private var theme
    let prompt: String
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Your request")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.inkSecondary)
            Text("“\(prompt)”")
                .font(.body)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onEdit) {
                Label("Edit prompt", systemImage: "pencil")
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .foregroundStyle(theme.onToken)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(PlanningAccessibilityID.editPrompt)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
    var onClose: (() -> Void)?

    var body: some View {
        BuddyPage(pose: presentation == .cancelled ? .wave : .oops, landscape: presentation == .cancelled ? .morning : .rain,
                  closeLabel: "Close", closeIdentifier: "planning.close", onClose: onClose) {
            Text(LocalizedStringKey(presentation.title))
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                Text(recovery.messageIsLocalized ? recovery.message : PlanningLocalizedCopy.string(recovery.message, locale: locale))
                    .font(.body)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if let researchClarificationPresentation {
                    ResearchClarificationContextView(presentation: researchClarificationPresentation)
                }

                Button("Try again", action: onRetry)
                    .buttonStyle(.sun)
                    .accessibilityIdentifier(PlanningAccessibilityID.retry)

                RequestQuote(prompt: recovery.originalPrompt, onEdit: onEditPrompt)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(presentation.accessibilityIdentifier)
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
