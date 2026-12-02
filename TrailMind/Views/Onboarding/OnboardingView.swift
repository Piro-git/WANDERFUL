import AuthenticationServices
import SwiftUI

/// V1 onboarding: a short personal setup that ends with a prepared first-route wish.
/// Every question is optional; unanswered questions add no planning default.
struct OnboardingView: View {
    enum Step: String, CaseIterable, Identifiable, Codable, Sendable {
        case welcome
        case experience
        case distance
        case companions
        case interests
        case trust
        case onlinePlanning = "online-planning"
        case location
        case account
        case firstRoute = "first-route"

        var id: Self { self }

        var illustrationAssetName: String {
            switch self {
            case .welcome: "OnboardingDreamOutcome"
            case .experience: "OnboardingAvoidancesJourney"
            case .distance: "OnboardingComfortJourney"
            case .companions: "OnboardingRouteShapeJourney"
            case .interests: "OnboardingExperiencesJourney"
            case .trust, .onlinePlanning: "OnboardingTrustJourney"
            case .location, .account, .firstRoute: "OnboardingProfileJourney"
            }
        }

        var illustrationAccessibilityLabel: String {
            "A planned mountain route travels from a forest trailhead, past a lake, to a viewpoint."
        }
    }

    struct Page: Identifiable, Sendable {
        let step: Step
        let eyebrow: String
        let title: String
        let body: String

        var id: Step { step }
    }

    struct Draft: Codable, Equatable, Sendable {
        enum ComfortUnit: String, Codable, CaseIterable, Identifiable, Sendable {
            case kilometers
            case hours

            var id: Self { self }

            var title: String {
                switch self {
                case .kilometers: "Distance"
                case .hours: "Time"
                }
            }
        }

        struct ComfortRange: Codable, Equatable, Hashable, Sendable {
            let minimum: Double
            let maximum: Double
            let unit: ComfortUnit

            var label: String {
                switch unit {
                case .kilometers:
                    "\(Int(minimum))–\(Int(maximum)) km"
                case .hours:
                    "\(Int(minimum))–\(Int(maximum)) hours"
                }
            }

            var midpointKilometers: Double? {
                guard unit == .kilometers else { return nil }
                return (minimum + maximum) / 2
            }
        }

        enum RouteShapePreference: String, Codable, CaseIterable, Identifiable, Sendable {
            case loop
            case pointToPoint = "point-to-point"

            var id: Self { self }

            var title: String {
                switch self {
                case .loop: "Loop route"
                case .pointToPoint: "Point to point"
                }
            }
        }

        enum SoftAvoidance: String, Codable, CaseIterable, Identifiable, Sendable {
            case steepClimbs = "steep-climbs"
            case longRoadSections = "long-road-sections"
            case repeatedSections = "repeated-sections"

            var id: Self { self }

            var title: String {
                switch self {
                case .steepClimbs: "Steep climbs"
                case .longRoadSections: "Long road sections"
                case .repeatedSections: "Repeated sections"
                }
            }
        }

        enum RequestedExperience: String, Codable, CaseIterable, Identifiable, Sendable {
            case viewpoints
            case forest
            case quietNature = "quiet-nature"
            case waterfalls
            case peaks
            case lakes
            case huts
            case landmarks

            var id: Self { self }

            var title: String {
                switch self {
                case .viewpoints: "Views"
                case .forest: "Forest"
                case .quietNature: "Quiet nature"
                case .waterfalls: "Waterfalls"
                case .peaks: "Peaks"
                case .lakes: "Lakes"
                case .huts: "Huts"
                case .landmarks: "Landmarks"
                }
            }

            var symbol: String {
                switch self {
                case .viewpoints: "mountain.2.fill"
                case .forest: "tree.fill"
                case .quietNature: "leaf.fill"
                case .waterfalls: "water.waves"
                case .peaks: "flag.fill"
                case .lakes: "drop.fill"
                case .huts: "house.lodge.fill"
                case .landmarks: "binoculars.fill"
                }
            }
        }

        // Earlier onboarding versions asked for these; resumed drafts and edited
        // Trail Profiles keep them, and this flow leaves them untouched.
        var activity: ActivityType?
        var comfortRange: ComfortRange?
        var distanceKilometers: Double?
        var effort: RouteDifficulty?
        var routeShape: RouteShapePreference?
        var softAvoidances: Set<SoftAvoidance>?
        var requestedExperiences: Set<RequestedExperience>?
        var persona = TrailPersona()

        init(
            activity: ActivityType? = nil,
            comfortRange: ComfortRange? = nil,
            distanceKilometers: Double? = nil,
            effort: RouteDifficulty? = nil,
            routeShape: RouteShapePreference? = nil,
            softAvoidances: Set<SoftAvoidance>? = nil,
            requestedExperiences: Set<RequestedExperience>? = nil,
            persona: TrailPersona = TrailPersona()
        ) {
            self.activity = activity
            self.comfortRange = comfortRange
            self.distanceKilometers = distanceKilometers
            self.effort = effort
            self.routeShape = routeShape
            self.softAvoidances = softAvoidances
            self.requestedExperiences = requestedExperiences
            self.persona = persona
        }

        var legacyInterests: Set<String> {
            Set((requestedExperiences ?? []).map(\.title))
        }

        var interests: Set<String> { legacyInterests }
    }

    enum StartChoice: Equatable, Sendable {
        case nearMe, place
    }

    private enum AccountState: Equatable {
        case idle, working, failed
    }

    private enum Field: Hashable {
        case place, wish
    }

    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @Binding private var isComplete: Bool
    @State private var selectedPage: Int
    @State private var direction = 1
    @State private var draft: Draft
    @State private var comfortUnit: Draft.ComfortUnit
    @State private var locationService: CoreLocationRouteLocationService?
    @State private var locationAuthorization: RouteLocationAuthorization?
    @State private var accountState = AccountState.idle
    @State private var startChoice = StartChoice.place
    @State private var startPlace = ""
    @State private var wish = ""
    /// The wish last prepared from the answers; while the text still matches it,
    /// changed answers rebuild it. Once the person edits the wish, it stays theirs.
    @State private var preparedWish: String?
    @State private var hasChosenStart = false
    @State private var advanceTask: Task<Void, Never>?
    @State private var didSkipToFirstRoute = false
    @FocusState private var focusedField: Field?

    private let steps: [Step]
    private let account: AccountAccessCache.Access?
    private let onProgress: ((Draft, Step) -> Void)?
    private let onCompleteDraft: ((Draft) -> Void)?

    /// Sign in with Apple appears only in builds where accounts are enabled
    /// (`WANDERFUL_ACCOUNT_ENABLED` and `WANDERFUL_APPLE_SIGN_IN_ENABLED`).
    static func steps(includingAccount: Bool) -> [Step] {
        Step.allCases.filter { includingAccount || $0 != .account }
    }

    /// English source copy; the string catalog provides the German interface.
    static let pages = [
        Page(
            step: .welcome,
            eyebrow: "FROM IDEA TO TRAIL",
            title: "Say what you feel like. We’ll find the way.",
            body: "Describe your day outside. Wanderful plans a routed option with distance, time and elevation, and shows photos of places along the way where available."
        ),
        Page(
            step: .experience,
            eyebrow: "WHERE YOU ARE",
            title: "How often do you head outside?",
            body: "Every question here is optional. Your first route wish starts from your answer."
        ),
        Page(
            step: .distance,
            eyebrow: "YOUR COMFORT",
            title: "What feels like a comfortable day?",
            body: "A broad distance or time range is enough. You can change it for every route."
        ),
        Page(
            step: .companions,
            eyebrow: "YOUR COMPANY",
            title: "Who usually comes along?",
            body: "Wanderful adds your company to your first route wish. Check each route yourself before you go."
        ),
        Page(
            step: .interests,
            eyebrow: "YOUR TASTE",
            title: "What makes a day outside feel worth it?",
            body: "Choose up to three requested preferences. Wanderful only confirms them when route data can."
        ),
        Page(
            step: .trust,
            eyebrow: "PLAN WITH CLEAR LIMITS",
            title: "Routed options. Honest guidance.",
            body: "Wanderful combines AI-assisted planning with routed geometry and estimated stats. Review the route and current conditions before starting."
        ),
        Page(
            step: .onlinePlanning,
            eyebrow: "ONLINE PLANNING",
            title: "Allow once, then just plan.",
            body: "To turn your words into a real route, three services work together."
        ),
        Page(
            step: .location,
            eyebrow: "YOUR STARTING POINT",
            title: "Start right from your door",
            body: "With location access, routes can start where you are. You can always type a place instead."
        ),
        Page(
            step: .account,
            eyebrow: "ALMOST THERE",
            title: "Keep your Trail Profile",
            body: "Sign in with Apple, no password needed. You can skip this."
        ),
        Page(
            step: .firstRoute,
            eyebrow: "YOUR FIRST ROUTE",
            title: "Where to?",
            body: "We’ve prepared a wish from your answers. Change anything, then plan."
        )
    ]

    init(
        isComplete: Binding<Bool>,
        initialDraft: Draft = Draft(),
        initialStep: Step = .welcome,
        account: AccountAccessCache.Access? = nil,
        onProgress: ((Draft, Step) -> Void)? = nil,
        onCompleteDraft: ((Draft) -> Void)? = nil
    ) {
        let steps = Self.steps(includingAccount: account != nil)
        _isComplete = isComplete
        _draft = State(initialValue: initialDraft)
        _comfortUnit = State(initialValue: initialDraft.comfortRange?.unit ?? .kilometers)
        _selectedPage = State(initialValue: steps.firstIndex(of: initialStep) ?? 0)
        self.steps = steps
        self.account = account
        self.onProgress = onProgress
        self.onCompleteDraft = onCompleteDraft
    }

    private var isGerman: Bool { languageController.language == .german }
    private var currentStep: Step { steps[selectedPage] }
    private var currentPage: Page { Self.pages.first { $0.step == currentStep } ?? Self.pages[0] }
    private var progress: Double { Double(selectedPage + 1) / Double(steps.count) }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.skyTop, theme.mint],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ContourLines()
                .stroke(.white.opacity(0.065), lineWidth: 1)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                header

                ZStack {
                    Group {
                        if currentStep == .welcome {
                            OnboardingWelcomePage(page: currentPage)
                        } else {
                            OnboardingPageContainer(
                                page: currentPage,
                                title: currentPage.title,
                                body: currentPage.body
                            ) {
                                stepContent
                            }
                        }
                    }
                    .id(currentStep)
                    .transition(pageTransition)
                }
                .animation(reduceMotion ? nil : .snappy, value: selectedPage)

                actions
            }
        }
        .sensoryFeedback(.selection, trigger: draft.persona)
    }

    // MARK: - Header

    @ViewBuilder
    private var header: some View {
        if selectedPage == 0 {
            HStack(spacing: 12) {
                TrailMindMark()
                Spacer(minLength: 12)
                Button {
                    didSkipToFirstRoute = true
                    move(to: steps.count - 1)
                } label: {
                    Text("Skip")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .padding(.horizontal, 12)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // The wider tap target extends into the margin, so the word stays aligned.
                .padding(.trailing, -12)
                .accessibilityHint("Goes straight to your first route.")
                .accessibilityIdentifier("onboarding.skipPersonalization")
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 2)
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    // A pre-alert screen offers no way around the system prompt.
                    if isLocationAsk {
                        Color.clear.frame(width: 48, height: 48).accessibilityHidden(true)
                    } else {
                        Button(action: moveBack) {
                            Image(systemName: "chevron.left")
                                .font(.headline.weight(.bold))
                                .frame(width: 48, height: 48)
                                .background(theme.surface, in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Previous step")
                        .accessibilityIdentifier("onboarding.back")
                    }

                    Spacer(minLength: 12)

                    Text("\(selectedPage + 1) of \(steps.count)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(theme.inkSecondary)
                        .contentTransition(.numericText())
                }
                .foregroundStyle(theme.ink)

                OnboardingProgressRoute(
                    stepCount: steps.count,
                    currentIndex: selectedPage,
                    progress: progress
                )
                .frame(height: 28)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Onboarding progress")
                .accessibilityValue(Text("Step \(selectedPage + 1) of \(steps.count)"))
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 2)
        }
    }

    // MARK: - Steps

    @ViewBuilder
    private var stepContent: some View {
        switch currentStep {
        case .welcome:
            EmptyView()
        case .experience:
            OnboardingChoicePanel {
                ForEach(TrailPersona.ExperienceLevel.allCases) { level in
                    OnboardingChoiceRow(
                        title: OnboardingPersonaCopy.title(level),
                        subtitle: OnboardingPersonaCopy.subtitle(level),
                        symbol: OnboardingPersonaCopy.symbol(level),
                        isSelected: draft.persona.experience == level,
                        accessibilityID: "onboarding.experience.\(level.rawValue)"
                    ) {
                        updateDraft {
                            $0.persona.experience = $0.persona.experience == level ? nil : level
                        }
                        if draft.persona.experience != nil { advanceSoon() }
                    }
                }
            }
        case .distance:
            distanceStep
        case .companions:
            OnboardingChoicePanel {
                ForEach(TrailPersona.Companion.allCases) { companion in
                    OnboardingChoiceRow(
                        title: OnboardingPersonaCopy.title(companion),
                        subtitle: OnboardingPersonaCopy.subtitle(companion),
                        symbol: OnboardingPersonaCopy.symbol(companion),
                        isSelected: draft.persona.companions.contains(companion),
                        accessibilityID: "onboarding.companion.\(companion.rawValue)"
                    ) {
                        toggleCompanion(companion)
                    }
                }
            }
        case .interests:
            interestsStep
        case .trust:
            VStack(alignment: .leading, spacing: 16) {
                currentStepIllustration
                OnboardingTrustCard()
            }
        case .onlinePlanning:
            OnboardingOnlinePlanningContent(
                copy: OnlinePlanningConsentCopy(language: languageController.language),
                isGranted: allowsOnlinePlanning
            )
        case .location:
            locationStep
        case .account:
            accountStep
        case .firstRoute:
            firstRouteStep
        }
    }

    private var currentStepIllustration: some View {
        OnboardingJourneyIllustration(
            assetName: currentStep.illustrationAssetName,
            accessibilityLabel: currentStep.illustrationAccessibilityLabel
        )
    }

    private var distanceStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            currentStepIllustration
            OnboardingUnitPicker(selection: $comfortUnit) { newUnit in
                guard newUnit != draft.comfortRange?.unit else { return }
                updateDraft {
                    $0.comfortRange = nil
                    $0.distanceKilometers = nil
                }
            }
            OnboardingChoicePanel {
                ForEach(comfortRanges, id: \.self) { range in
                    OnboardingChoiceRow(
                        title: localizedComfortLabel(range),
                        subtitle: comfortSubtitle(range, in: comfortRanges),
                        symbol: range.unit == .kilometers ? "ruler.fill" : "clock.fill",
                        isSelected: draft.comfortRange == range,
                        accessibilityID: comfortAccessibilityID(range)
                    ) {
                        let isDeselecting = draft.comfortRange == range
                        updateDraft {
                            $0.comfortRange = isDeselecting ? nil : range
                            $0.distanceKilometers = isDeselecting ? nil : range.midpointKilometers
                        }
                        if !isDeselecting { advanceSoon() }
                    }
                }
            }
        }
    }

    private var interestsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: experienceColumns, spacing: 10) {
                ForEach(Draft.RequestedExperience.allCases) { experience in
                    let selections = draft.requestedExperiences ?? []
                    OnboardingExperienceCard(
                        title: experience.title,
                        symbol: experience.symbol,
                        isSelected: selections.contains(experience),
                        isEnabled: selections.count < 3 || selections.contains(experience),
                        accessibilityID: "onboarding.interest.\(experience == .viewpoints ? "views" : experience.rawValue)"
                    ) {
                        toggleExperience(experience)
                    }
                }
            }
            Text("\(draft.requestedExperiences?.count ?? 0) of 3 chosen")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.inkSecondary)
                .contentTransition(.numericText())
            Text("Requested features are preferences, not verified guarantees.")
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var locationStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            currentStepIllustration
            OnboardingChoicePanel {
                OnboardingBenefitRow(
                    symbol: "location.fill",
                    title: "Routes from where you are",
                    subtitle: "No need to type a start"
                )
                OnboardingBenefitRow(
                    symbol: "hand.raised.fill",
                    title: "Only when you ask",
                    subtitle: "Read once when you plan near you, and during Route Guidance you start"
                )
                OnboardingBenefitRow(
                    symbol: "gearshape.fill",
                    title: "Change it any time",
                    subtitle: "In the iPhone Settings app"
                )
            }
            if let locationAuthorization, locationAuthorization != .notDetermined {
                Label {
                    Text(LocalizedStringKey(Self.locationStatusKey(locationAuthorization)))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: Self.canStartNearMe(locationAuthorization) ? "checkmark.circle.fill" : "info.circle.fill")
                        .foregroundStyle(theme.meadowText)
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.ink)
                .accessibilityIdentifier("onboarding.location.status")
            }
        }
        .onAppear(perform: readLocationAuthorization)
    }

    private var accountStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingChoicePanel {
                OnboardingBenefitRow(
                    symbol: "person.badge.key.fill",
                    title: "Your profile stays yours",
                    subtitle: "Linked to your Apple ID"
                )
                OnboardingBenefitRow(
                    symbol: "faceid",
                    title: "No password",
                    subtitle: "Sign in with Face ID or Touch ID"
                )
            }
            if accountState == .failed {
                Text("Sign-in didn’t work. Try again or skip for now.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("onboarding.account.error")
            }
        }
    }

    private var firstRouteStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                startChip(.nearMe, title: "Near me", symbol: "location.fill")
                startChip(.place, title: "From a place", symbol: "mappin.and.ellipse")
            }

            if let note = firstRouteLocationNote {
                Text(LocalizedStringKey(note))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("onboarding.firstRoute.locationNote")
            }

            if startChoice == .place {
                TextField("Town, valley or trailhead", text: $startPlace)
                    .textContentType(.addressCity)
                    .submitLabel(.next)
                    .focused($focusedField, equals: .place)
                    .onSubmit { focusedField = .wish }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 54)
                    .background(theme.surface, in: Capsule())
                    .accessibilityLabel("Start place")
                    .accessibilityIdentifier("onboarding.firstRoute.place")
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("Your wish", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.meadowText)
                TextField("Describe your route", text: $wish, axis: .vertical)
                    .lineLimit(3...6)
                    .focused($focusedField, equals: .wish)
                    .font(.body)
                    .foregroundStyle(theme.ink)
                    .accessibilityLabel("Your wish")
                    .accessibilityIdentifier("onboarding.firstRoute.wish")
                Label("Tip: tap the microphone on the keyboard to dictate.", systemImage: "mic.fill")
                    .font(.caption)
                    .foregroundStyle(theme.inkSecondary)
            }
            .padding(16)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: theme.cardShadow, radius: 14, y: 5)

            Label("Saved on this iPhone. No account needed.", systemImage: "iphone.gen3")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.meadowText)
        }
        .onAppear(perform: prepareFirstRoute)
    }

    private var firstRouteLocationNote: String? {
        Self.firstRouteLocationNote(for: locationAuthorization, startChoice: startChoice)
    }

    private func startChip(_ choice: StartChoice, title: LocalizedStringKey, symbol: String) -> some View {
        let isSelected = startChoice == choice
        return Button {
            hasChosenStart = true
            startChoice = choice
            focusedField = choice == .place ? .place : nil
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isSelected ? theme.onBrandPrimary : theme.ink)
                .background(isSelected ? theme.brandFillBright : theme.surface, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("onboarding.firstRoute.start.\(choice == .nearMe ? "near-me" : "place")")
    }

    // MARK: - Actions

    private var allowsOnlinePlanning: Bool { OnlinePlanningConsent.isGranted(storedVersion: consentVersion) }
    private var isOnlinePlanningAsk: Bool { currentStep == .onlinePlanning && !allowsOnlinePlanning }
    private var isLocationAsk: Bool {
        currentStep == .location && (locationAuthorization == nil || locationAuthorization == .notDetermined)
    }

    @ViewBuilder
    private var actions: some View {
        VStack(spacing: 2) {
            if currentStep == .account, let account {
                SignInWithAppleButton(.continue) { request in
                    accountState = .working
                    account.authenticator.prepare(request)
                } onCompletion: { result in
                    Task { await completeSignIn(result, account: account) }
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 56)
                .clipShape(Capsule())
                .disabled(accountState == .working)
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .accessibilityIdentifier("onboarding.account.apple")
            } else {
                primaryButton
            }

            if let secondaryTitle {
                Button(LocalizedStringKey(secondaryTitle), action: secondaryAction)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.ink)
                    .frame(minHeight: 44)
                    .accessibilityHint(Text(LocalizedStringKey(secondaryHint)))
                    .accessibilityIdentifier(secondaryIdentifier)
            }
        }
        .padding(.bottom, secondaryTitle == nil ? 14 : 6)
    }

    private var primaryButton: some View {
        Button(action: primaryAction) {
            HStack(spacing: 12) {
                Text(LocalizedStringKey(dynamicTypeSize.isAccessibilitySize ? compactPrimaryTitle : primaryTitle))
                    .multilineTextAlignment(.leading)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 12)
                    Image(systemName: currentStep == .firstRoute ? "sparkles" : "arrow.right")
                        .accessibilityHidden(true)
                }
            }
            .font(.wanderfulRowTitle)
            .foregroundStyle(theme.onBrandPrimary)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(theme.brandFillBright, in: Capsule())
            .opacity(isPrimaryEnabled ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!isPrimaryEnabled)
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .accessibilityLabel(Text(LocalizedStringKey(primaryTitle)))
        .accessibilityHint(Text(LocalizedStringKey(primaryHint)))
        .accessibilityIdentifier("onboarding.continue")
    }

    private var primaryTitle: String {
        if isOnlinePlanningAsk { return "Allow online planning" }
        return switch currentStep {
        case .welcome: "Make it mine"
        case .firstRoute: "Plan my first route"
        default: "Continue"
        }
    }

    private var compactPrimaryTitle: String {
        if isOnlinePlanningAsk { return "Allow" }
        return switch currentStep {
        case .welcome: "Make it mine"
        case .firstRoute: "Plan route"
        default: "Continue"
        }
    }

    private var primaryHint: String {
        if isOnlinePlanningAsk {
            return "Allows online planning for your route requests. You can turn it off in Profile."
        }
        if isLocationAsk { return "Shows the iPhone location permission prompt." }
        return switch currentStep {
        case .welcome: "Starts optional personalization."
        case .firstRoute: "Saves your answers on this iPhone and plans this route."
        default: "Continues with the current choice. Every question is optional."
        }
    }

    private var secondaryTitle: String? {
        // The location step is a pre-alert screen: its only button opens the system
        // prompt, where people choose (privacy.md › Pre-alert screens).
        if isOnlinePlanningAsk { return "Not now" }
        return switch currentStep {
        case .account: "Later"
        case .firstRoute: "Look around first"
        default: nil
        }
    }

    private var secondaryHint: String {
        if isOnlinePlanningAsk { return "Continues without permission. Wanderful asks before your first route request." }
        return currentStep == .firstRoute
            ? "Saves your answers on this iPhone and opens Home without planning."
            : "Continues without signing in."
    }

    private var secondaryIdentifier: String {
        if isOnlinePlanningAsk { return "onboarding.onlinePlanning.later" }
        return currentStep == .firstRoute ? "onboarding.firstRoute.later" : "onboarding.secondary"
    }

    private var isPrimaryEnabled: Bool {
        guard currentStep == .firstRoute else { return true }
        return firstRoute != nil
    }

    private func primaryAction() {
        if isOnlinePlanningAsk {
            // On the online planning step the primary button is the explicit permission.
            consentVersion = OnlinePlanningConsent.currentVersion
            moveForward()
            return
        }
        if isLocationAsk {
            requestLocation()
            return
        }
        if currentStep == .firstRoute {
            guard let firstRoute else { return }
            commitPreferences(firstRoute: firstRoute)
            return
        }
        moveForward()
    }

    private func secondaryAction() {
        if currentStep == .firstRoute {
            commitPreferences(firstRoute: nil)
        } else {
            moveForward()
        }
    }

    private func readLocationAuthorization() {
        let service = locationService ?? CoreLocationRouteLocationService()
        locationService = service
        locationAuthorization = service.authorization
    }

    private func requestLocation() {
        let service = locationService ?? CoreLocationRouteLocationService()
        locationService = service
        Task {
            let result = await service.requestWhenInUseAuthorization()
            // The first-route screen shows the outcome: Near me is preselected only
            // with precise location, otherwise a one-line note says why.
            locationAuthorization = result
            moveForward()
        }
    }

    /// Near me needs a precise position, like From here.
    static func canStartNearMe(_ authorization: RouteLocationAuthorization?) -> Bool {
        authorization == .authorized
    }

    static func startChoice(for authorization: RouteLocationAuthorization?) -> StartChoice {
        canStartNearMe(authorization) ? .nearMe : .place
    }

    /// One calm line on the first-route screen explaining the start options, or `nil`
    /// when Near me is ready. "Not asked yet" and "off" are worded differently.
    static func firstRouteLocationNote(
        for authorization: RouteLocationAuthorization?,
        startChoice: StartChoice
    ) -> String? {
        switch authorization {
        case .authorized:
            return nil
        case .notDetermined, nil:
            return startChoice == .nearMe ? "Wanderful will ask for location access when you plan." : nil
        case .reducedAccuracy:
            return startChoice == .nearMe
                ? "Precise Location is off, so Wanderful will ask where to start."
                : "Precise Location is off, so type a place to start."
        case .denied, .restricted, .servicesDisabled:
            return startChoice == .nearMe
                ? "Location access is off, so Wanderful will ask where to start."
                : "Location access is off, so type a place to start."
        }
    }

    static func locationStatusKey(_ authorization: RouteLocationAuthorization) -> String {
        switch authorization {
        case .authorized: "Location access is on."
        case .reducedAccuracy: "Precise Location is off, so you can type a place instead."
        default: "No problem. You can type a place instead."
        }
    }

    private func completeSignIn(_ result: Result<ASAuthorization, Error>, account: AccountAccessCache.Access) async {
        do {
            let credential = try account.authenticator.credential(from: result)
            try await account.store.signIn(with: credential)
            accountState = .idle
            moveForward()
        } catch AppleAccountAuthenticationError.cancelled {
            accountState = .idle
        } catch {
            accountState = .failed
        }
    }

    // MARK: - First route

    private var firstRoute: OnboardingFirstRoute? {
        OnboardingFirstRoute(
            wish: wish,
            start: startChoice == .nearMe ? .nearMe : .place(startPlace),
            language: languageController.language
        )
    }

    /// Runs each time the first-route screen appears, so answers changed after going
    /// Back still shape the wish, unless the person already edited it or picked a start.
    private func prepareFirstRoute() {
        readLocationAuthorization()
        if !hasChosenStart {
            startChoice = Self.startChoice(for: locationAuthorization)
        }
        let suggested = Self.suggestedWish(for: draft, language: languageController.language)
        if let updated = Self.refreshedWish(current: wish, prepared: preparedWish, suggested: suggested) {
            wish = updated
            preparedWish = updated
        }
    }

    /// The new wish text, or `nil` to keep the current one because the person edited it.
    static func refreshedWish(current: String, prepared: String?, suggested: String) -> String? {
        guard prepared == nil || current == prepared else { return nil }
        return current == suggested ? nil : suggested
    }

    /// Restates the answers as a first route wish the person can edit. It names only
    /// what was asked; the planner still decides what available paths allow.
    static func suggestedWish(for draft: Draft, language: AppLanguage) -> String {
        let de = language == .german
        let persona = draft.persona
        let hike = switch persona.experience {
        case .beginner: de ? "Leichte Rundwanderung" : "Easy loop hike"
        case .veryActive: de ? "Sportliche Rundwanderung" : "Challenging loop hike"
        default: de ? "Schöne Rundwanderung" : "Scenic loop hike"
        }
        var parts = [hike]
        if let range = draft.comfortRange {
            let low = Int(range.minimum), high = Int(range.maximum)
            switch range.unit {
            case .kilometers: parts.append(de ? "etwa \(low)–\(high) km" : "about \(low)–\(high) km")
            case .hours: parts.append(de ? "etwa \(low)–\(high) Stunden" : "about \(low)–\(high) hours")
            }
        }
        let companions: [(TrailPersona.Companion, String, String)] = [
            (.dog, "mit Hund", "with my dog"), (.children, "mit Kindern", "with kids"),
            (.partner, "zu zweit", "for two"), (.group, "mit Freunden", "with friends")
        ]
        parts += companions.filter { persona.companions.contains($0.0) }.map { de ? $0.1 : $0.2 }
        let highlights = Draft.RequestedExperience.allCases
            .filter { draft.requestedExperiences?.contains($0) == true }
            .map { wishPhrase($0, german: de) }
        if !highlights.isEmpty {
            let joined = highlights.count == 1 ? highlights[0]
                : highlights.dropLast().joined(separator: ", ") + (de ? " und " : " and ") + highlights[highlights.count - 1]
            parts.append((de ? "mit " : "with ") + joined)
        }
        return parts.joined(separator: ", ")
    }

    private static func wishPhrase(_ experience: Draft.RequestedExperience, german de: Bool) -> String {
        switch experience {
        case .viewpoints: de ? "Aussicht" : "views"
        case .forest: de ? "viel Wald" : "lots of forest"
        case .quietNature: de ? "ruhiger Natur" : "quiet nature"
        case .waterfalls: de ? "Wasserfall" : "a waterfall"
        case .peaks: de ? "Gipfel" : "a summit"
        case .lakes: de ? "See" : "a lake"
        case .huts: de ? "Hütteneinkehr" : "a hut stop"
        case .landmarks: de ? "Sehenswürdigkeiten" : "landmarks"
        }
    }

    // MARK: - Navigation

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let xOffset: CGFloat = direction > 0 ? 28 : -28
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: xOffset)),
            removal: .opacity.combined(with: .offset(x: -xOffset))
        )
    }

    /// Single-choice questions move on after a short beat, except with VoiceOver,
    /// where an unexpected page change would move focus away from the answer.
    private func advanceSoon() {
        guard !voiceOverEnabled else { return }
        advanceTask?.cancel()
        let step = currentStep
        advanceTask = Task {
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled, currentStep == step else { return }
            moveForward()
        }
    }

    private func moveForward() {
        guard selectedPage < steps.count - 1 else { return }
        move(to: selectedPage + 1)
    }

    private func moveBack() {
        guard selectedPage > 0 else { return }
        // After Skip, Back returns to the welcome screen rather than the skipped questions.
        if currentStep == .firstRoute, didSkipToFirstRoute {
            didSkipToFirstRoute = false
            move(to: 0)
            return
        }
        move(to: selectedPage - 1)
    }

    private func move(to index: Int) {
        advanceTask?.cancel()
        focusedField = nil
        direction = index < selectedPage ? -1 : 1
        if steps[index] == .account { accountState = .idle }
        withAnimation(reduceMotion ? nil : .snappy) {
            selectedPage = index
        }
        onProgress?(draft, steps[index])
    }

    private func updateDraft(_ mutation: (inout Draft) -> Void) {
        mutation(&draft)
        onProgress?(draft, currentStep)
    }

    private func toggleCompanion(_ companion: TrailPersona.Companion) {
        updateDraft {
            if companion == .solo {
                $0.persona.companions = $0.persona.companions.contains(.solo) ? [] : [.solo]
            } else {
                $0.persona.companions.remove(.solo)
                $0.persona.companions.formSymmetricDifference([companion])
            }
        }
    }

    private func toggleExperience(_ experience: Draft.RequestedExperience) {
        updateDraft {
            var selections = $0.requestedExperiences ?? []
            if selections.contains(experience) {
                selections.remove(experience)
            } else if selections.count < 3 {
                selections.insert(experience)
            }
            $0.requestedExperiences = selections
        }
    }

    private func commitPreferences(firstRoute: OnboardingFirstRoute?) {
        advanceTask?.cancel()
        appModel.pendingFirstRoute = firstRoute
        onCompleteDraft?(draft)
        if onCompleteDraft == nil {
            isComplete = true
        }
    }

    // MARK: - Comfort

    static func distanceOptions(for activity: ActivityType?) -> [Double] {
        switch activity {
        case .hiking: [5, 10, 15, 20]
        case .trailRunning: [5, 8, 12, 18]
        case .biking: [15, 25, 40, 60]
        case nil: [5, 10, 15, 25]
        }
    }

    static func comfortDistanceRanges(for activity: ActivityType?) -> [Draft.ComfortRange] {
        let values: [(Double, Double)]
        switch activity {
        case .hiking: values = [(5, 10), (10, 15), (15, 25)]
        case .trailRunning: values = [(5, 10), (10, 20), (20, 35)]
        case .biking: values = [(10, 25), (25, 50), (50, 100)]
        case nil: values = [(5, 10), (10, 20), (20, 40)]
        }
        return values.map { Draft.ComfortRange(minimum: $0.0, maximum: $0.1, unit: .kilometers) }
    }

    static let comfortDurationRanges = [
        Draft.ComfortRange(minimum: 1, maximum: 2, unit: .hours),
        Draft.ComfortRange(minimum: 2, maximum: 4, unit: .hours),
        Draft.ComfortRange(minimum: 4, maximum: 6, unit: .hours)
    ]

    /// The first route wish is a hike unless an earlier profile chose another activity.
    private var comfortRanges: [Draft.ComfortRange] {
        switch comfortUnit {
        case .kilometers: Self.comfortDistanceRanges(for: draft.activity ?? .hiking)
        case .hours: Self.comfortDurationRanges
        }
    }

    private var experienceColumns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())]
    }

    private func localizedComfortLabel(_ range: Draft.ComfortRange) -> String {
        guard isGerman, range.unit == .hours else { return range.label }
        return "\(Int(range.minimum))–\(Int(range.maximum)) Stunden"
    }

    /// Describes the option by its tier, so the three options read shorter, steady and longer.
    private func comfortSubtitle(_ range: Draft.ComfortRange, in ranges: [Draft.ComfortRange]) -> String {
        let tier = ranges.firstIndex(of: range) ?? 0
        switch range.unit {
        case .kilometers:
            switch tier {
            case 0: return "A shorter outing with room to explore"
            case 1: return "A steady day with time to look around"
            default: return "A longer day when the route and conditions fit"
            }
        case .hours:
            switch tier {
            case 0: return "A compact outing"
            case 1: return "A half-day adventure"
            default: return "A fuller day outside"
            }
        }
    }

    private func comfortAccessibilityID(_ range: Draft.ComfortRange) -> String {
        switch range.unit {
        case .kilometers: "onboarding.distance.\(Int(range.maximum))"
        case .hours: "onboarding.duration.\(Int(range.maximum))"
        }
    }
}

/// English source copy for the persona questions; German comes from the string catalog.
enum OnboardingPersonaCopy {
    static func title(_ level: TrailPersona.ExperienceLevel) -> String {
        switch level {
        case .beginner: "I’m just starting"
        case .occasional: "Now and then"
        case .regular: "Regularly"
        case .veryActive: "Often, and I like it long"
        }
    }

    static func subtitle(_ level: TrailPersona.ExperienceLevel) -> String {
        switch level {
        case .beginner: "Easy, doable paths first"
        case .occasional: "A few times a year"
        case .regular: "Several times a month"
        case .veryActive: "Elevation is welcome"
        }
    }

    static func symbol(_ level: TrailPersona.ExperienceLevel) -> String {
        switch level {
        case .beginner: "leaf.fill"
        case .occasional: "figure.walk"
        case .regular: "figure.hiking"
        case .veryActive: "mountain.2.fill"
        }
    }

    static func title(_ companion: TrailPersona.Companion) -> String {
        switch companion {
        case .solo: "On my own"
        case .partner: "With my partner"
        case .children: "With kids"
        case .dog: "With my dog"
        case .group: "With friends"
        }
    }

    static func subtitle(_ companion: TrailPersona.Companion) -> String {
        switch companion {
        case .solo: "At my own pace"
        case .partner: "Out together"
        case .children: "Family outings"
        case .dog: "Out on four paws"
        case .group: "Out as a group"
        }
    }

    static func symbol(_ companion: TrailPersona.Companion) -> String {
        switch companion {
        case .solo: "figure.hiking"
        case .partner: "figure.2"
        case .children: "figure.and.child.holdinghands"
        case .dog: "dog.fill"
        case .group: "person.3.fill"
        }
    }
}

private struct OnboardingPreviewHost: View {
    @State private var isComplete = false

    var body: some View {
        OnboardingView(isComplete: $isComplete)
            .environment(TrailTheme())
            .environment(AppModel())
            .environment(AppLanguageController())
    }
}

#Preview("Onboarding") {
    OnboardingPreviewHost()
}
