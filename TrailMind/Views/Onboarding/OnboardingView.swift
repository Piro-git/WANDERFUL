import AuthenticationServices
import SwiftUI

struct OnboardingView: View {
    enum Step: String, CaseIterable, Identifiable, Codable, Sendable {
        case welcome
        case avatar
        case goal
        case experience
        case distance
        case companions
        case interests
        case location
        case account
        case firstRoute = "first-route"

        var id: Self { self }

        var illustrationAssetName: String {
            switch self {
            case .distance: "OnboardingComfortJourney"
            case .interests: "OnboardingExperiencesJourney"
            case .location: "OnboardingRouteShapeJourney"
            default: "OnboardingDreamOutcome"
            }
        }

        var illustrationAccessibilityLabel: String {
            switch self {
            case .distance:
                "A forest route grows from a nearby trailhead toward a lake and distant ridge."
            case .interests:
                "A quiet forest opens onto a waterfall, alpine lake, viewpoint, hut, and peaks."
            case .location:
                "One route loops around a lake while another travels to a mountain shelter."
            default:
                "A planned mountain route travels from a forest trailhead, past a lake, to a viewpoint."
            }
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

            var subtitle: String {
                switch self {
                case .loop: "Finish where you started, when available paths allow"
                case .pointToPoint: "Travel from one place to another"
                }
            }

            var symbol: String {
                switch self {
                case .loop: "arrow.triangle.2.circlepath"
                case .pointToPoint: "point.bottomleft.forward.to.point.topright.scurvepath"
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

            var subtitle: String {
                switch self {
                case .steepClimbs: "Prefer gentler elevation when possible"
                case .longRoadSections: "Lean toward paths and trails"
                case .repeatedSections: "Reduce backtracking on loop routes"
                }
            }

            var symbol: String {
                switch self {
                case .steepClimbs: "mountain.2"
                case .longRoadSections: "road.lanes.curved.left"
                case .repeatedSections: "arrow.uturn.backward"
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

            var summaryTitle: String {
                switch self {
                case .viewpoints: "viewpoints"
                case .forest: "forest"
                case .quietNature: "quiet nature"
                case .waterfalls: "waterfalls"
                case .peaks: "peaks"
                case .lakes: "lakes"
                case .huts: "huts"
                case .landmarks: "landmarks"
                }
            }

            var subtitle: String {
                switch self {
                case .viewpoints: "Request viewpoints"
                case .forest: "Request forest surroundings"
                case .quietNature: "Request quieter-feeling options"
                case .waterfalls: "Request waterfall stops"
                case .peaks: "Request a peak or summit"
                case .lakes: "Request lakeside sections"
                case .huts: "Request huts along the way"
                case .landmarks: "Request notable trail landmarks"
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

        var activity: ActivityType?
        var comfortRange: ComfortRange?
        var distanceKilometers: Double?
        var effort: RouteDifficulty?
        var routeShape: RouteShapePreference?
        var softAvoidances: Set<SoftAvoidance>?
        var requestedExperiences: Set<RequestedExperience>?
        var persona = TrailPersona()
        /// The wish typed on the last screen; planning starts with it after onboarding.
        var firstRoutePrompt: String?

        init(
            activity: ActivityType? = nil,
            comfortRange: ComfortRange? = nil,
            distanceKilometers: Double? = nil,
            effort: RouteDifficulty? = nil,
            routeShape: RouteShapePreference? = nil,
            softAvoidances: Set<SoftAvoidance>? = nil,
            requestedExperiences: Set<RequestedExperience>? = nil,
            persona: TrailPersona = TrailPersona(),
            firstRoutePrompt: String? = nil
        ) {
            self.activity = activity
            self.comfortRange = comfortRange
            self.distanceKilometers = distanceKilometers
            self.effort = effort
            self.routeShape = routeShape
            self.softAvoidances = softAvoidances
            self.requestedExperiences = requestedExperiences
            self.persona = persona
            self.firstRoutePrompt = firstRoutePrompt
        }

        var legacyInterests: Set<String> {
            Set((requestedExperiences ?? []).map(\.title))
        }

        var interests: Set<String> { legacyInterests }
        var activityLabel: String { activity?.rawValue ?? "Not set" }
        var comfortLabel: String { comfortRange?.label ?? "Not set" }
        var routeShapeLabel: String { routeShape?.title ?? "Not set" }

        var softAvoidancesLabel: String {
            guard let softAvoidances else { return "Not set" }
            guard !softAvoidances.isEmpty else { return "None selected" }
            return Self.formattedList(softAvoidances.sorted { $0.rawValue < $1.rawValue }.map(\.title))
        }

        var requestedExperiencesLabel: String {
            guard let requestedExperiences else { return "Not set" }
            guard !requestedExperiences.isEmpty else { return "None selected" }
            return Self.formattedList(requestedExperiences.sorted { $0.rawValue < $1.rawValue }.map(\.title))
        }

        private static func formattedList(_ values: [String]) -> String {
            switch values.count {
            case 0: return ""
            case 1: return values[0]
            case 2: return "\(values[0]) and \(values[1])"
            default:
                return values.dropLast().joined(separator: ", ") + ", and " + (values.last ?? "")
            }
        }
    }


    private enum AccountState: Equatable {
        case idle, working, signedIn, failed
    }

    enum StartChoice: Equatable {
        case nearMe, place
    }

    private enum Field: Hashable {
        case name, place, wish
    }

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding private var isComplete: Bool
    @State private var selectedPage: Int
    @State private var direction = 1
    @State private var draft: Draft
    @State private var comfortUnit: Draft.ComfortUnit
    @State private var nameText: String
    @State private var locationService: CoreLocationRouteLocationService?
    @State private var locationAuthorization: RouteLocationAuthorization?
    @State private var accountState = AccountState.idle
    @State private var startChoice = StartChoice.nearMe
    @State private var startPlace = ""
    @State private var wish = ""
    @State private var hasPreparedWish = false
    @State private var advanceTask: Task<Void, Never>?
    @FocusState private var focusedField: Field?

    private let steps: [Step]
    private let account: AccountAccessCache.Access?
    private let onProgress: ((Draft, Step) -> Void)?
    private let onCompleteDraft: ((Draft) -> Void)?

    /// The account step appears only in builds where Sign in with Apple is configured.
    static func steps(includingAccount: Bool) -> [Step] {
        Step.allCases.filter { includingAccount || $0 != .account }
    }

    static var pages: [Page] { pages(german: false) }

    static func pages(german de: Bool) -> [Page] {
        [
            Page(step: .welcome, eyebrow: "WANDERFUL",
                 title: de ? "Sag, worauf du Lust hast. Wir finden den Weg." : "Say what you feel like. We’ll find the way.",
                 body: de ? "Wanderful versteht deinen Wunsch und plant eine echte Route – mit Distanz, Zeit, Höhenmetern und Fotos vom Weg."
                     : "Wanderful understands your wish and plans a real route – with distance, time, elevation and photos along the way."),
            Page(step: .avatar, eyebrow: de ? "DEIN PROFIL" : "YOUR PROFILE",
                 title: de ? "Wer ist hier unterwegs?" : "Who’s heading out?",
                 body: de ? "Wähle deinen Wegbegleiter und, wenn du magst, deinen Namen." : "Pick your trail companion and, if you like, your name."),
            Page(step: .goal, eyebrow: de ? "DEIN ZIEL" : "YOUR GOAL",
                 title: de ? "Wofür möchtest du Wanderful nutzen?" : "What will you use Wanderful for?",
                 body: de ? "Wähle alles, was passt." : "Choose everything that fits."),
            Page(step: .experience, eyebrow: de ? "DEIN STAND" : "WHERE YOU ARE",
                 title: de ? "Wie oft bist du draußen unterwegs?" : "How often do you head outside?",
                 body: de ? "So passen Länge und Anspruch deiner Routen zu dir." : "So route length and challenge fit you."),
            Page(step: .distance, eyebrow: de ? "DEINE KONDITION" : "YOUR FITNESS",
                 title: de ? "Wie viel ist ein schöner Tag für dich?" : "What makes a good day’s distance?",
                 body: de ? "Ein grober Rahmen reicht. Bei jeder Route kannst du ihn ändern." : "A rough range is enough. You can change it for every route."),
            Page(step: .companions, eyebrow: de ? "DEINE BEGLEITUNG" : "YOUR COMPANY",
                 title: de ? "Mit wem bist du meistens unterwegs?" : "Who usually comes along?",
                 body: de ? "Mit Hund oder Kindern? Wanderful sucht passende Wege." : "With a dog or kids? Wanderful looks for fitting paths."),
            Page(step: .interests, eyebrow: de ? "DEIN GESCHMACK" : "YOUR TASTE",
                 title: de ? "Was macht eine Tour für dich besonders?" : "What makes a tour special for you?",
                 body: de ? "Wähle bis zu drei." : "Choose up to three."),
            Page(step: .location, eyebrow: de ? "DEIN STARTPUNKT" : "YOUR STARTING POINT",
                 title: de ? "Touren direkt vor deiner Haustür" : "Tours right from your door",
                 body: de ? "Mit deinem Standort beginnen Routen dort, wo du gerade bist." : "With your location, routes start right where you are."),
            Page(step: .account, eyebrow: de ? "FAST GESCHAFFT" : "ALMOST THERE",
                 title: de ? "Sichere dein Profil" : "Save your profile",
                 body: de ? "Mit Apple anmelden – ohne Passwort, in einer Sekunde." : "Sign in with Apple – no password, in a second."),
            Page(step: .firstRoute, eyebrow: de ? "DEINE ERSTE ROUTE" : "YOUR FIRST ROUTE",
                 title: de ? "Wohin soll es gehen?" : "Where to?",
                 body: de ? "Wir haben deinen Wunsch schon vorbereitet. Pass ihn an oder sprich ihn ein."
                     : "We’ve prepared your wish. Adjust it or say it out loud.")
        ]
    }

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
        _nameText = State(initialValue: initialDraft.persona.displayName ?? "")
        _selectedPage = State(initialValue: steps.firstIndex(of: initialStep) ?? 0)
        self.steps = steps
        self.account = account
        self.onProgress = onProgress
        self.onCompleteDraft = onCompleteDraft
    }

    private var isGerman: Bool { languageController.language == .german }
    private var currentStep: Step { steps[selectedPage] }
    private var currentPage: Page {
        Self.pages(german: isGerman).first { $0.step == currentStep } ?? Self.pages[0]
    }
    private var progress: Double { Double(selectedPage + 1) / Double(steps.count) }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.brandFill, theme.brandFillBright],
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
                            OnboardingPageContainer(page: currentPage, title: currentPage.title, body: currentPage.body) {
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
        .onChange(of: nameText) { _, name in
            updateDraft { $0.persona.displayName = TrailPersona.cleanedName(name) }
        }
        .sensoryFeedback(.selection, trigger: draft.persona)
    }

    // MARK: - Header

    @ViewBuilder
    private var header: some View {
        if selectedPage == 0 {
            HStack {
                TrailMindMark()
                Spacer(minLength: 12)
                Button(isGerman ? "Überspringen" : "Skip") {
                    move(to: steps.count - 1)
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityHint(isGerman ? "Springt direkt zur ersten Route." : "Goes straight to your first route.")
                .accessibilityIdentifier("onboarding.skipPersonalization")
            }
            .foregroundStyle(theme.onBrandPrimary)
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 2)
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Button(action: moveBack) {
                        Image(systemName: "chevron.left")
                            .font(.headline.weight(.bold))
                            .frame(width: 44, height: 44)
                            .background(theme.onBrandSecondary.opacity(0.55), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isGerman ? "Zurück" : "Previous step")
                    .accessibilityIdentifier("onboarding.back")

                    Spacer(minLength: 12)

                    Text(isGerman ? "\(selectedPage + 1) von \(steps.count)" : "\(selectedPage + 1) of \(steps.count)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(theme.onBrandSecondary)
                        .contentTransition(.numericText())
                }
                .foregroundStyle(theme.onBrandPrimary)

                OnboardingProgressRoute(stepCount: steps.count, currentIndex: selectedPage, progress: progress)
                    .frame(height: 28)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isGerman ? "Fortschritt" : "Onboarding progress")
                    .accessibilityValue(isGerman ? "Schritt \(selectedPage + 1) von \(steps.count)"
                                                 : "Step \(selectedPage + 1) of \(steps.count)")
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
        case .avatar:
            avatarStep
        case .goal:
            OnboardingChoicePanel {
                ForEach(TrailPersona.Goal.allCases) { goal in
                    OnboardingChoiceRow(
                        title: title(goal), subtitle: subtitle(goal), symbol: symbol(goal),
                        isSelected: draft.persona.goals.contains(goal),
                        accessibilityID: "onboarding.goal.\(goal.rawValue)"
                    ) {
                        updateDraft { $0.persona.goals.formSymmetricDifference([goal]) }
                    }
                }
            }
        case .experience:
            OnboardingChoicePanel {
                ForEach(TrailPersona.ExperienceLevel.allCases) { level in
                    OnboardingChoiceRow(
                        title: title(level), subtitle: subtitle(level), symbol: symbol(level),
                        isSelected: draft.persona.experience == level,
                        accessibilityID: "onboarding.experience.\(level.rawValue)"
                    ) {
                        updateDraft { $0.persona.experience = level }
                        advanceSoon()
                    }
                }
            }
        case .distance:
            distanceStep
        case .companions:
            OnboardingChoicePanel {
                ForEach(TrailPersona.Companion.allCases) { companion in
                    OnboardingChoiceRow(
                        title: title(companion), subtitle: subtitle(companion), symbol: symbol(companion),
                        isSelected: draft.persona.companions.contains(companion),
                        accessibilityID: "onboarding.companion.\(companion.rawValue)"
                    ) {
                        toggleCompanion(companion)
                    }
                }
            }
        case .interests:
            interestsStep
        case .location:
            locationStep
        case .account:
            accountStep
        case .firstRoute:
            firstRouteStep
        }
    }

    private var avatarStep: some View {
        VStack(spacing: 18) {
            let selected = TrailAvatar.avatar(id: draft.persona.avatarID)
            VStack(spacing: 8) {
                Group {
                    if let selected {
                        TrailAvatarView(avatar: selected, size: 112)
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: 44, weight: .semibold))
                            .foregroundStyle(theme.onBrandSecondary)
                            .frame(width: 112, height: 112)
                            .background(theme.onBrandSecondary.opacity(0.25), in: Circle())
                    }
                }
                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 4))
                .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : .bouncy, value: draft.persona.avatarID)

                if let selected {
                    Text(selected.name(german: isGerman))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.onBrandSecondary)
                }
            }
            .frame(maxWidth: .infinity)

            TextField(isGerman ? "Dein Vorname (optional)" : "Your first name (optional)", text: $nameText)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .focused($focusedField, equals: .name)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.graphite)
                .padding(.horizontal, 18)
                .frame(minHeight: 54)
                .background(theme.warmWhite, in: Capsule())
                .accessibilityIdentifier("onboarding.name")

            LazyVGrid(columns: avatarColumns, spacing: 14) {
                ForEach(TrailAvatar.all) { avatar in
                    let isSelected = draft.persona.avatarID == avatar.id
                    Button {
                        focusedField = nil
                        updateDraft { $0.persona.avatarID = avatar.id }
                    } label: {
                        TrailAvatarView(avatar: avatar, size: 58)
                            .padding(4)
                            .overlay(Circle().stroke(isSelected ? theme.onBrandAccent : .clear, lineWidth: 3))
                            .scaleEffect(isSelected ? 1.06 : 1)
                            .animation(reduceMotion ? nil : .snappy, value: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(avatar.name(german: isGerman))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("onboarding.avatar.\(avatar.id)")
                }
            }
        }
    }

    private var avatarColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: dynamicTypeSize.isAccessibilitySize ? 3 : 5)
    }

    private var distanceStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingJourneyIllustration(assetName: currentStep.illustrationAssetName,
                                          accessibilityLabel: currentStep.illustrationAccessibilityLabel)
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
                        title: label(range), subtitle: comfortSubtitle(range),
                        symbol: range.unit == .kilometers ? "ruler.fill" : "clock.fill",
                        isSelected: draft.comfortRange == range,
                        accessibilityID: comfortAccessibilityID(range)
                    ) {
                        updateDraft {
                            $0.comfortRange = range
                            $0.distanceKilometers = range.midpointKilometers
                        }
                        advanceSoon()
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
                        title: title(experience), symbol: experience.symbol,
                        isSelected: selections.contains(experience),
                        isEnabled: selections.count < 3 || selections.contains(experience),
                        accessibilityID: "onboarding.interest.\(experience == .viewpoints ? "views" : experience.rawValue)"
                    ) {
                        toggleExperience(experience)
                    }
                }
            }
            Text(isGerman ? "\(draft.requestedExperiences?.count ?? 0) von 3 gewählt" : "\(draft.requestedExperiences?.count ?? 0) of 3 chosen")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.onBrandSecondary)
                .contentTransition(.numericText())
        }
    }

    private var locationStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingJourneyIllustration(assetName: currentStep.illustrationAssetName,
                                          accessibilityLabel: currentStep.illustrationAccessibilityLabel)
            OnboardingChoicePanel {
                benefitRow("location.fill", isGerman ? "Routen ab deinem Standort" : "Routes from where you are",
                           isGerman ? "Kein Tippen von Adressen" : "No typing addresses")
                benefitRow("lock.fill", isGerman ? "Nur beim Planen genutzt" : "Only used while planning",
                           isGerman ? "Kein Tracking im Hintergrund" : "No background tracking")
                benefitRow("gearshape.fill", isGerman ? "Jederzeit änderbar" : "Change it any time",
                           isGerman ? "In den iPhone-Einstellungen" : "In your iPhone settings")
            }
            if let locationAuthorization, locationAuthorization != .notDetermined {
                Text(locationStatusText(locationAuthorization))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.onBrandPrimary)
                    .accessibilityIdentifier("onboarding.location.status")
            }
        }
    }

    private var accountStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                if let avatar = TrailAvatar.avatar(id: draft.persona.avatarID) {
                    TrailAvatarView(avatar: avatar, size: 64)
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(theme.moss)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.persona.displayName ?? (isGerman ? "Dein Profil" : "Your profile"))
                        .font(.headline)
                        .foregroundStyle(theme.graphite)
                    Text(profileSummary)
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(theme.warmWhite, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .accessibilityElement(children: .combine)

            OnboardingChoicePanel {
                benefitRow("person.badge.key.fill", isGerman ? "Dein Profil bleibt bei dir" : "Your profile stays yours",
                           isGerman ? "Verknüpft mit deiner Apple-ID" : "Linked to your Apple ID")
                benefitRow("envelope.badge.shield.half.filled.fill", isGerman ? "Keine Werbung ohne Zustimmung" : "No marketing without consent",
                           isGerman ? "Auf Wunsch mit „E-Mail verbergen“" : "Works with Hide My Email")
            }

            if accountState == .failed {
                Text(isGerman ? "Die Anmeldung hat nicht geklappt. Versuch es noch einmal oder später."
                              : "Sign-in didn’t work. Try again or later.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.onBrandPrimary)
                    .accessibilityIdentifier("onboarding.account.error")
            }
        }
    }

    private var firstRouteStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                startChip(.nearMe, isGerman ? "In meiner Nähe" : "Near me", "location.fill")
                startChip(.place, isGerman ? "Ab einem Ort" : "From a place", "mappin.and.ellipse")
            }

            if startChoice == .place {
                TextField(isGerman ? "Ort, z. B. Garmisch" : "Place, e.g. Garmisch", text: $startPlace)
                    .textContentType(.addressCity)
                    .submitLabel(.next)
                    .focused($focusedField, equals: .place)
                    .onSubmit { focusedField = .wish }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.graphite)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 54)
                    .background(theme.warmWhite, in: Capsule())
                    .accessibilityIdentifier("onboarding.firstRoute.place")
            }

            VStack(alignment: .leading, spacing: 8) {
                Label(isGerman ? "Dein Wunsch" : "Your wish", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.moss)
                TextField(isGerman ? "Beschreib deine Tour" : "Describe your tour", text: $wish, axis: .vertical)
                    .lineLimit(3...6)
                    .focused($focusedField, equals: .wish)
                    .font(.body)
                    .foregroundStyle(theme.graphite)
                    .accessibilityIdentifier("onboarding.firstRoute.wish")
                Label(isGerman ? "Tipp: Tippe auf das Mikrofon der Tastatur und sprich einfach."
                               : "Tip: tap the keyboard microphone and just speak.",
                      systemImage: "mic.fill")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
            .padding(16)
            .background(theme.warmWhite, in: RoundedRectangle(cornerRadius: 24, style: .continuous))

            Label(isGerman ? "Deine erste Route ist geschenkt." : "Your first route is on us.", systemImage: "gift.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.onBrandPrimary)
        }
        .onAppear(perform: prepareWishIfNeeded)
    }

    private func startChip(_ choice: StartChoice, _ title: String, _ symbol: String) -> some View {
        let isSelected = startChoice == choice
        return Button {
            startChoice = choice
            focusedField = choice == .place ? .place : nil
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isSelected ? theme.onBrandAccentForeground : theme.onBrandPrimary)
                .background(isSelected ? theme.onBrandAccent : Color.white.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("onboarding.firstRoute.start.\(choice == .nearMe ? "near-me" : "place")")
    }

    private func benefitRow(_ symbol: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.forest)
                .frame(width: 42, height: 42)
                .background(theme.mossSoft.opacity(0.32), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.graphite)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    @ViewBuilder
    private var actions: some View {
        VStack(spacing: 6) {
            if currentStep == .account, let account {
                SignInWithAppleButton(.continue) { request in
                    accountState = .working
                    account.authenticator.prepare(request)
                } onCompletion: { result in
                    Task { await completeSignIn(result, account: account) }
                }
                .signInWithAppleButtonStyle(.white)
                .frame(height: 56)
                .clipShape(Capsule())
                .disabled(accountState == .working)
                .accessibilityIdentifier("onboarding.account.apple")
            } else {
                Button(action: primaryAction) {
                    HStack(spacing: 12) {
                        Text(primaryTitle)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 12)
                        if !dynamicTypeSize.isAccessibilitySize {
                            Image(systemName: currentStep == .firstRoute ? "sparkles" : "arrow.right")
                                .accessibilityHidden(true)
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(theme.forest)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(theme.warmWhite, in: Capsule())
                    .opacity(isPrimaryEnabled ? 1 : 0.7)
                }
                .buttonStyle(.plain)
                .disabled(!isPrimaryEnabled)
                .accessibilityIdentifier("onboarding.continue")
            }

            if let secondaryTitle {
                Button(secondaryTitle, action: secondaryAction)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.onBrandPrimary)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("onboarding.secondary")
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var primaryTitle: String {
        switch currentStep {
        case .welcome: isGerman ? "Los geht’s" : "Let’s go"
        case .location where locationAuthorization == nil || locationAuthorization == .notDetermined:
            isGerman ? "Standort verwenden" : "Use my location"
        case .firstRoute: isGerman ? "Route planen" : "Plan my route"
        default: isGerman ? "Weiter" : "Continue"
        }
    }

    private var secondaryTitle: String? {
        switch currentStep {
        case .location where locationAuthorization == nil || locationAuthorization == .notDetermined:
            isGerman ? "Später" : "Not now"
        case .account: isGerman ? "Später" : "Later"
        case .firstRoute: isGerman ? "Erst mal umsehen" : "Look around first"
        default: nil
        }
    }

    private var isPrimaryEnabled: Bool {
        guard currentStep == .firstRoute else { return true }
        return firstRoutePrompt != nil
    }

    private func primaryAction() {
        switch currentStep {
        case .location where locationAuthorization == nil || locationAuthorization == .notDetermined:
            requestLocation()
        case .firstRoute:
            guard let prompt = firstRoutePrompt else { return }
            updateDraft { $0.firstRoutePrompt = prompt }
            commitPreferences()
        default:
            moveForward()
        }
    }

    private func secondaryAction() {
        switch currentStep {
        case .firstRoute:
            updateDraft { $0.firstRoutePrompt = nil }
            commitPreferences()
        default:
            moveForward()
        }
    }

    private func requestLocation() {
        let service = locationService ?? CoreLocationRouteLocationService()
        locationService = service
        Task {
            let result = await service.requestWhenInUseAuthorization()
            locationAuthorization = result
            startChoice = Self.startChoice(for: result)
            moveForward()
        }
    }

    static func startChoice(for authorization: RouteLocationAuthorization?) -> StartChoice {
        switch authorization {
        case .authorized, .reducedAccuracy: .nearMe
        default: .place
        }
    }

    private func completeSignIn(_ result: Result<ASAuthorization, Error>, account: AccountAccessCache.Access) async {
        do {
            let credential = try account.authenticator.credential(from: result)
            try await account.store.signIn(with: credential)
            accountState = .signedIn
            moveForward()
        } catch AppleAccountAuthenticationError.cancelled {
            accountState = .idle
        } catch {
            accountState = .failed
        }
    }

    // MARK: - First route

    private var firstRoutePrompt: String? {
        Self.firstRoutePrompt(wish: wish, start: startChoice, place: startPlace, german: isGerman)
    }

    static func firstRoutePrompt(wish: String, start: StartChoice, place: String, german: Bool) -> String? {
        let wish = wish.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wish.isEmpty else { return nil }
        switch start {
        case .nearMe:
            return wish + (german ? " in meiner Nähe" : " near me")
        case .place:
            let place = place.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !place.isEmpty else { return nil }
            return wish + (german ? " ab \(place)" : " from \(place)")
        }
    }

    private func prepareWishIfNeeded() {
        guard !hasPreparedWish else { return }
        hasPreparedWish = true
        if locationAuthorization == nil {
            locationAuthorization = CoreLocationRouteLocationService().authorization
        }
        startChoice = Self.startChoice(for: locationAuthorization)
        wish = Self.suggestedWish(for: draft, german: isGerman)
    }

    /// Restates the onboarding answers as a first route wish the person can edit.
    static func suggestedWish(for draft: Draft, german de: Bool) -> String {
        let persona = draft.persona
        var hike = de ? "Rundwanderung" : "loop hike"
        switch persona.experience {
        case .beginner: hike = de ? "Leichte Rundwanderung" : "Easy loop hike"
        case .veryActive: hike = de ? "Sportliche Rundwanderung" : "Challenging loop hike"
        default: hike = de ? "Schöne Rundwanderung" : "Scenic loop hike"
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

    /// Single-choice questions move on by themselves after a short beat.
    private func advanceSoon() {
        advanceTask?.cancel()
        let step = currentStep
        advanceTask = Task {
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled, currentStep == step else { return }
            moveForward()
        }
    }

    private func moveForward() {
        guard selectedPage < steps.count - 1 else {
            commitPreferences()
            return
        }
        move(to: selectedPage + 1)
    }

    private func moveBack() {
        guard selectedPage > 0 else { return }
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

    private func commitPreferences() {
        advanceTask?.cancel()
        onCompleteDraft?(draft)
        if onCompleteDraft == nil {
            isComplete = true
        }
    }

    // MARK: - Copy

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
        case .hiking, nil: values = [(3, 8), (8, 15), (15, 25)]
        case .trailRunning: values = [(5, 10), (10, 20), (20, 35)]
        case .biking: values = [(10, 25), (25, 50), (50, 100)]
        }
        return values.map { Draft.ComfortRange(minimum: $0.0, maximum: $0.1, unit: .kilometers) }
    }

    static let comfortDurationRanges = [
        Draft.ComfortRange(minimum: 1, maximum: 2, unit: .hours),
        Draft.ComfortRange(minimum: 2, maximum: 4, unit: .hours),
        Draft.ComfortRange(minimum: 4, maximum: 6, unit: .hours)
    ]

    private var comfortRanges: [Draft.ComfortRange] {
        switch comfortUnit {
        case .kilometers: Self.comfortDistanceRanges(for: draft.activity)
        case .hours: Self.comfortDurationRanges
        }
    }

    private var experienceColumns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())]
    }

    private var profileSummary: String {
        var parts: [String] = []
        if let level = draft.persona.experience { parts.append(title(level)) }
        if let range = draft.comfortRange { parts.append(label(range)) }
        parts += draft.persona.companions.sorted { $0.rawValue < $1.rawValue }.filter { $0 != .solo }.map(title)
        return parts.isEmpty ? (isGerman ? "Bereit für deine erste Tour" : "Ready for your first tour") : parts.joined(separator: " · ")
    }

    private func label(_ range: Draft.ComfortRange) -> String {
        let low = Int(range.minimum), high = Int(range.maximum)
        switch range.unit {
        case .kilometers: return "\(low)–\(high) km"
        case .hours: return isGerman ? "\(low)–\(high) Std." : "\(low)–\(high) hours"
        }
    }

    private func comfortSubtitle(_ range: Draft.ComfortRange) -> String {
        switch (range.unit, range.maximum) {
        case (.kilometers, ...8), (.hours, ...2): isGerman ? "Eine entspannte Runde" : "A relaxed outing"
        case (.kilometers, ...15), (.hours, ...4): isGerman ? "Ein halber Tag draußen" : "Half a day outside"
        default: isGerman ? "Ein ganzer Tag in den Bergen" : "A full day in the hills"
        }
    }

    private func comfortAccessibilityID(_ range: Draft.ComfortRange) -> String {
        switch range.unit {
        case .kilometers: "onboarding.distance.\(Int(range.maximum))"
        case .hours: "onboarding.duration.\(Int(range.maximum))"
        }
    }

    private func locationStatusText(_ authorization: RouteLocationAuthorization) -> String {
        switch authorization {
        case .authorized, .reducedAccuracy:
            isGerman ? "Standort ist aktiv." : "Location is on."
        default:
            isGerman ? "Kein Problem – du kannst gleich einen Ort eingeben." : "No problem – you can type a place instead."
        }
    }

    private func title(_ goal: TrailPersona.Goal) -> String {
        switch goal {
        case .weekendTours: isGerman ? "Touren am Wochenende" : "Weekend tours"
        case .travel: isGerman ? "Auf Reisen und im Urlaub" : "Trips and holidays"
        case .family: isGerman ? "Zeit mit Familie" : "Family time"
        case .fitness: isGerman ? "Fit bleiben" : "Staying fit"
        case .discoverNearby: isGerman ? "Neues in der Nähe entdecken" : "Discovering nearby"
        }
    }

    private func subtitle(_ goal: TrailPersona.Goal) -> String {
        switch goal {
        case .weekendTours: isGerman ? "Raus aus dem Alltag" : "Get out of the routine"
        case .travel: isGerman ? "Die schönsten Wege vor Ort" : "The best trails wherever you are"
        case .family: isGerman ? "Wege, die allen Spaß machen" : "Paths everyone enjoys"
        case .fitness: isGerman ? "Regelmäßig in Bewegung" : "Moving regularly"
        case .discoverNearby: isGerman ? "Die Ecken, die du noch nicht kennst" : "Corners you don’t know yet"
        }
    }

    private func symbol(_ goal: TrailPersona.Goal) -> String {
        switch goal {
        case .weekendTours: "sun.max.fill"
        case .travel: "suitcase.rolling.fill"
        case .family: "figure.2.and.child.holdinghands"
        case .fitness: "heart.fill"
        case .discoverNearby: "binoculars.fill"
        }
    }

    private func title(_ level: TrailPersona.ExperienceLevel) -> String {
        switch level {
        case .beginner: isGerman ? "Ich fange gerade an" : "I’m just starting"
        case .occasional: isGerman ? "Ab und zu" : "Now and then"
        case .regular: isGerman ? "Regelmäßig" : "Regularly"
        case .veryActive: isGerman ? "Sehr oft und gern lang" : "Often, and I like it long"
        }
    }

    private func subtitle(_ level: TrailPersona.ExperienceLevel) -> String {
        switch level {
        case .beginner: isGerman ? "Lieber gut machbare Wege" : "Rather easy, doable paths"
        case .occasional: isGerman ? "Ein paar Mal im Jahr" : "A few times a year"
        case .regular: isGerman ? "Mehrmals im Monat" : "Several times a month"
        case .veryActive: isGerman ? "Höhenmeter dürfen sein" : "Elevation is welcome"
        }
    }

    private func symbol(_ level: TrailPersona.ExperienceLevel) -> String {
        switch level {
        case .beginner: "leaf.fill"
        case .occasional: "figure.walk"
        case .regular: "figure.hiking"
        case .veryActive: "mountain.2.fill"
        }
    }

    private func title(_ companion: TrailPersona.Companion) -> String {
        switch companion {
        case .solo: isGerman ? "Allein" : "On my own"
        case .partner: isGerman ? "Zu zweit" : "With my partner"
        case .children: isGerman ? "Mit Kindern" : "With kids"
        case .dog: isGerman ? "Mit Hund" : "With my dog"
        case .group: isGerman ? "Mit Freunden" : "With friends"
        }
    }

    private func subtitle(_ companion: TrailPersona.Companion) -> String {
        switch companion {
        case .solo: isGerman ? "Ganz in meinem Tempo" : "At my own pace"
        case .partner: isGerman ? "Gemeinsam unterwegs" : "Out together"
        case .children: isGerman ? "Kurzweilig und sicher" : "Fun and safe"
        case .dog: isGerman ? "Wege mit Wasser und Schatten" : "Paths with water and shade"
        case .group: isGerman ? "Gesellig mit Einkehr" : "Social, with a stop"
        }
    }

    private func symbol(_ companion: TrailPersona.Companion) -> String {
        switch companion {
        case .solo: "figure.hiking"
        case .partner: "figure.2"
        case .children: "figure.and.child.holdinghands"
        case .dog: "dog.fill"
        case .group: "person.3.fill"
        }
    }

    private func title(_ experience: Draft.RequestedExperience) -> String {
        guard isGerman else { return experience.title }
        switch experience {
        case .viewpoints: return "Aussicht"
        case .forest: return "Wald"
        case .quietNature: return "Ruhige Natur"
        case .waterfalls: return "Wasserfälle"
        case .peaks: return "Gipfel"
        case .lakes: return "Seen"
        case .huts: return "Hütten"
        case .landmarks: return "Sehenswertes"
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
