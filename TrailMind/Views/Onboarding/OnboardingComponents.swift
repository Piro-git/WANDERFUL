import SwiftUI

// MARK: - Card

/// The white card of the planning screens, with its visible lower edge.
struct OnboardingCardModifier: ViewModifier {
    @Environment(TrailTheme.self) private var theme
    var cornerRadius: CGFloat = 26

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content.background {
            shape.fill(theme.tileLine).offset(y: 3)
            shape.fill(theme.panel)
        }
    }
}

extension View {
    func onboardingCard(cornerRadius: CGFloat = 26) -> some View {
        modifier(OnboardingCardModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - Page Container

struct OnboardingPageContainer<Content: View>: View {
    @Environment(TrailTheme.self) private var theme
    let page: OnboardingView.Page
    let title: String
    var isActive: Bool = true
    private let bodyText: String
    private let content: Content
    @AccessibilityFocusState private var isHeadingFocused: Bool

    init(
        page: OnboardingView.Page,
        title: String,
        body: String,
        isActive: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.page = page
        self.title = title
        self.isActive = isActive
        bodyText = body
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(LocalizedStringKey(title))
                            .font(.wanderfulQuestion)
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($isHeadingFocused)

                        Text(LocalizedStringKey(bodyText))
                            .font(.body)
                            .foregroundStyle(theme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    content
                }
                .padding(.top, 18)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                .padding(.horizontal, 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            // Longer pages fade out above the button instead of ending at a hard edge.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 24)
                }
            }
        }
        .accessibilityIdentifier("onboarding.page.\(page.step.rawValue)")
        .task(id: page.step) {
            guard isActive else { return }
            await Task.yield()
            isHeadingFocused = true
        }
        .onChange(of: isActive) { _, active in
            guard active else { return }
            Task {
                await Task.yield()
                isHeadingFocused = true
            }
        }
    }
}

// MARK: - Progress

/// The way through the questions, with Buddy walking along it towards the flag.
struct OnboardingProgressRoute: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stepCount: Int
    let currentIndex: Int
    var onSelectStep: ((Int) -> Void)?

    private static let buddy: CGFloat = 34

    var body: some View {
        GeometryReader { proxy in
            let share = max(0, min(1, Double(currentIndex) / Double(max(stepCount - 1, 1))))
            let track = max(1, proxy.size.width - Self.buddy)
            ZStack(alignment: .leading) {
                Capsule().fill(theme.panel).frame(height: 10)
                Capsule().fill(theme.selection).frame(width: Self.buddy / 2 + track * share, height: 10)
                Image(systemName: "flag.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.change)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .offset(x: -8, y: -13)
                    .opacity(currentIndex == stepCount - 1 ? 0 : 1)
                BuddyAvatar(size: Self.buddy, background: theme.panel)
                    .overlay { Circle().strokeBorder(theme.selection, lineWidth: 2) }
                    .offset(x: track * share)
            }
            .frame(maxHeight: .infinity)
            .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.3), value: currentIndex)
            .contentShape(.rect)
            .onTapGesture { location in
                guard let onSelectStep, stepCount > 1 else { return }
                let ratio = max(0, min(1, (location.x - Self.buddy / 2) / track))
                let tapped = Int((ratio * Double(stepCount - 1)).rounded())
                if tapped < currentIndex { onSelectStep(tapped) }
            }
        }
    }
}

// MARK: - Welcome

/// Where the welcome picture ends and its white card begins.
enum OnboardingWelcomeLayout {
    static func ground(screen: CGFloat, isLargeText: Bool) -> CGFloat { isLargeText ? max(300, screen * 0.4) : screen * 0.57 }
    static let overlap: CGFloat = 36
}

/// Buddy waves in the landscape behind the first page.
struct OnboardingWelcomeScene: View {
    let height: CGFloat
    let isLargeText: Bool
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        let ground = OnboardingWelcomeLayout.ground(screen: height, isLargeText: isLargeText)
        ZStack(alignment: .top) {
            theme.panel
            LandscapeView(landscape: .morning, ground: ground - 30).frame(height: ground)
            BuddyView(motion: .lively)
                .frame(height: ground * (isLargeText ? 0.48 : 0.56))
                .frame(height: ground - OnboardingWelcomeLayout.overlap + 6, alignment: .bottom)
            UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous)
                .fill(theme.panel)
                .padding(.top, ground - OnboardingWelcomeLayout.overlap)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct OnboardingWelcomePage: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(TrailTheme.self) private var theme
    let page: OnboardingView.Page
    let screenHeight: CGFloat
    var isActive: Bool = true
    @AccessibilityFocusState private var isHeadingFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let ground = OnboardingWelcomeLayout.ground(screen: screenHeight, isLargeText: dynamicTypeSize.isAccessibilitySize)
            ScrollView {
                VStack(spacing: 12) {
                    Text(LocalizedStringKey(page.title))
                        .font(dynamicTypeSize.isAccessibilitySize ? .wanderfulQuestion : .system(.largeTitle, design: .rounded, weight: .heavy))
                        .foregroundStyle(theme.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($isHeadingFocused)

                    Text(LocalizedStringKey(page.body))
                        .font(.body)
                        .foregroundStyle(theme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("onboarding.welcome.summary")
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, 30)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            // The words belong onto the card, wherever the header ends.
            .padding(.top, max(0, ground - OnboardingWelcomeLayout.overlap - proxy.frame(in: .global).minY))
        }
        .accessibilityIdentifier("onboarding.page.\(page.step.rawValue)")
        .task(id: page.step) {
            guard isActive else { return }
            await Task.yield()
            isHeadingFocused = true
        }
        .onChange(of: isActive) { _, active in
            guard active else { return }
            Task {
                await Task.yield()
                isHeadingFocused = true
            }
        }
    }
}

// MARK: - Answers so far

struct OnboardingProfileStamp: Identifiable, Equatable {
    let id: String
    let label: String
    let accent: Color
}

/// One answer as a small chip.
private struct OnboardingStampChip: View {
    @Environment(TrailTheme.self) private var theme
    let stamp: OnboardingProfileStamp
    let fill: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(stamp.accent).frame(width: 8, height: 8)
            Text(LocalizedStringKey(stamp.label))
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(theme.ink)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(fill, in: Capsule())
    }
}

/// What has been answered so far. Each page adds to it.
struct OnboardingLiveProfileStrip: View {
    @Environment(TrailTheme.self) private var theme
    let stamps: [OnboardingProfileStamp]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(stamps) { stamp in
                    OnboardingStampChip(stamp: stamp, fill: theme.panel.opacity(0.75))
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.trailing, for: .sizeChanges)
        .accessibilityHidden(true)
    }
}

// MARK: - Buddy's comment

/// Buddy reacting to an answer.
struct OnboardingBuddyNote: View {
    let text: String
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            WanderfulMascot(motion: .lively).frame(height: 66)
            Text(LocalizedStringKey(text))
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background { SideSpeechBubbleShape(cornerRadius: 20, tailSize: 8).fill(theme.panel) }
                .padding(.leading, 6)
                .padding(.bottom, 8)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Choice Panel & Choice Row

struct OnboardingChoicePanel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 6) {
            content
        }
        .padding(9)
        .onboardingCard(cornerRadius: 26)
    }
}

struct OnboardingChoiceRow: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let subtitle: String
    let sketchIcon: OnboardingSketchIcon
    let isSelected: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            HStack(spacing: 13) {
                OnboardingSketchBadge(icon: sketchIcon, size: 46)
                    .rotationEffect(.degrees(isSelected && !reduceMotion ? -4 : 0))
                    .scaleEffect(isSelected && !reduceMotion ? 1.06 : 1)
                    .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.38), value: isSelected)

                VStack(alignment: .leading, spacing: 1) {
                    Text(LocalizedStringKey(title))
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(isSelected ? theme.onToken : theme.ink)
                    Text(LocalizedStringKey(subtitle))
                        .font(.subheadline)
                        .foregroundStyle(isSelected ? theme.onToken.opacity(0.85) : theme.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)
                RoundCheck(isOn: isSelected)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .background(isSelected ? theme.token : .clear, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle(scale: 0.985))
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Selected" : "Not selected")))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityID)
    }
}

// MARK: - Wish tile

struct OnboardingExperienceCard: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let subtitle: String
    let sketchIcon: OnboardingSketchIcon
    let isSelected: Bool
    let isEnabled: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    OnboardingSketchBadge(icon: sketchIcon, size: 46)
                        .rotationEffect(.degrees(isSelected && !reduceMotion ? -5 : 0))
                        .scaleEffect(isSelected && !reduceMotion ? 1.08 : 1)
                        .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.42), value: isSelected)
                    Spacer(minLength: 6)
                    RoundCheck(isOn: isSelected)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(LocalizedStringKey(title)).font(.system(.body, design: .rounded, weight: .bold))
                    Text(LocalizedStringKey(subtitle))
                        .font(.footnote)
                        .foregroundStyle(isSelected ? theme.onToken.opacity(0.85) : theme.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
        }
        .buttonStyle(LipTileStyle(isOn: isSelected))
        .disabled(!isEnabled)
        .accessibilityLabel(Text(LocalizedStringKey(title)))
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Requested" : "Not requested")))
        .accessibilityHint("Requested preference; Wanderful confirms it only when route data can.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityID)
    }
}

// MARK: - Two ways to answer

/// One of two options on a white track.
struct OnboardingSwitch<Value: Hashable>: View {
    struct Option { let value: Value; let title: String; let symbol: String; let accessibilityID: String }
    let options: [Option]
    let selection: Value
    let onSelect: (Value) -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        layout {
            ForEach(options, id: \.value) { option in
                let isSelected = selection == option.value
                Button { onSelect(option.value) } label: {
                    Label(LocalizedStringKey(option.title), systemImage: option.symbol)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(isSelected ? theme.onToken : theme.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? theme.token : .clear, in: Capsule())
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier(option.accessibilityID)
            }
        }
        .padding(4)
        .background(theme.panel, in: shape)
        .accessibilityElement(children: .contain)
    }
}

struct OnboardingUnitPicker: View {
    @Binding var selection: OnboardingView.Draft.ComfortUnit
    let onChange: (OnboardingView.Draft.ComfortUnit) -> Void

    var body: some View {
        OnboardingSwitch(
            options: OnboardingView.Draft.ComfortUnit.allCases.map {
                .init(value: $0, title: $0.title, symbol: $0 == .kilometers ? "point.bottomleft.forward.to.point.topright.scurvepath" : "clock",
                      accessibilityID: "onboarding.comfort-unit.\($0.rawValue)")
            },
            selection: selection
        ) { unit in
            selection = unit
            onChange(unit)
        }
        .accessibilityLabel("Comfort measured by")
    }
}

// MARK: - Trust Card (Page 6)

struct OnboardingTrustCard: View {
    @Environment(TrailTheme.self) private var theme

    private let items: [(OnboardingSketchIcon, String)] = [
        (.trailMap, "AI-assisted route. Review the mapped route before starting."),
        (.weatherSun, "Check weather, local rules, trail conditions and water availability."),
        (.mountainSignpost, "Outdoor conditions can change quickly.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            OnboardingBuddyNote(text: "Real paths, honest estimates — you stay the guide outside.")

            VStack(alignment: .leading, spacing: 14) {
                ForEach(items, id: \.1) { item in
                    HStack(alignment: .center, spacing: 13) {
                        OnboardingSketchBadge(icon: item.0, size: 42)
                        Text(LocalizedStringKey(item.1))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }

                Divider().overlay(theme.meadowText.opacity(0.16))

                Text("Requested features are preferences, not verified guarantees.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .onboardingCard(cornerRadius: 26)
        }
    }
}

// MARK: - Benefit Row (Location & Account Steps)

struct OnboardingBenefitRow: View {
    @Environment(TrailTheme.self) private var theme
    let sketchIcon: OnboardingSketchIcon
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 13) {
            OnboardingSketchBadge(icon: sketchIcon, size: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(LocalizedStringKey(title))
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.ink)
                Text(LocalizedStringKey(subtitle))
                    .font(.subheadline)
                    .foregroundStyle(theme.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Finished profile

/// The answers in one place, right above the first route wish.
struct OnboardingProfilePassportCard: View {
    @Environment(TrailTheme.self) private var theme
    let stamps: [OnboardingProfileStamp]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                BuddyAvatar(size: 52, background: theme.inset)
                VStack(alignment: .leading, spacing: 1) {
                    Text(stamps.isEmpty ? "Ready when you are" : "Your Trail Profile is ready")
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(theme.ink)
                    Text(stamps.isEmpty
                         ? "Tell me where to start — you can tune preferences anytime."
                         : "Saved on this iPhone to shape your first route.")
                        .font(.subheadline)
                        .foregroundStyle(theme.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            if !stamps.isEmpty {
                WrappingChipLayout(spacing: 6) {
                    ForEach(stamps) { OnboardingStampChip(stamp: $0, fill: theme.inset) }
                }
            }
        }
        .padding(14)
        .onboardingCard(cornerRadius: 24)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Brand Mark & Recovery View

struct TrailMindMark: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        HStack(spacing: 8) {
            WanderfulIconImage(.plan, size: 24)
                .font(.wanderfulRowTitle)
            Text("WANDERFUL")
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .tracking(1.2)
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Wanderful")
    }
}

struct OnboardingRecoveryView: View {
    @Environment(TrailTheme.self) private var theme
    let discard: () -> Void

    var body: some View {
        BuddyPage(pose: .oops) {
            Text("Your local Trail Profile needs a fresh start")
                .font(.wanderfulCardTitle)
                .accessibilityAddTraits(.isHeader)
        } content: {
            Text("The saved record can’t be read safely. Discard it to begin again. No account or network connection is required.")
                .font(.body).foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Discard unreadable record", action: discard)
                .buttonStyle(.sun)
                .accessibilityIdentifier("onboarding.recovery.discard")
        }
    }
}

// MARK: - Online Planning Step (Page 7)

/// The online planning step: who does what, said once, with the permission
/// given by the step's primary button.
struct OnboardingOnlinePlanningContent: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let copy: OnlinePlanningConsentCopy
    let isGranted: Bool

    private struct Service: Identifiable {
        let id: String
        let stepNumber: Int
        let icon: WanderfulIcon
        let wash: Color
        let name: String
        let role: String
    }

    private var services: [Service] {
        let german = copy.isGerman
        return [
            Service(id: "gemini", stepNumber: 1, icon: .spark, wash: OnboardingPalette.sunWash, name: "Gemini",
                    role: german ? "versteht deinen Wunsch" : "understands your request"),
            Service(id: "research", stepNumber: 2, icon: .map, wash: OnboardingPalette.skyWash, name: german ? "Recherche" : "Research",
                    role: german ? "findet passende Orte" : "finds matching places"),
            Service(id: "routing", stepNumber: 3, icon: .loop, wash: OnboardingPalette.mintWash,
                    name: german ? "Routendienst" : "Routing",
                    role: german ? "berechnet den Weg" : "calculates the path")
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                ForEach(services) { service in
                    VStack(spacing: 6) {
                        ZStack(alignment: .topTrailing) {
                            WanderfulIconImage(service.icon, size: 22)
                                .frame(width: 40, height: 40)
                                .background(service.wash, in: Circle())

                            Text("\(service.stepNumber)")
                                .font(.system(.caption2, design: .rounded, weight: .black))
                                .foregroundStyle(theme.onToken)
                                .frame(width: 20, height: 20)
                                .background(theme.token, in: Circle())
                                .offset(x: 6, y: -4)
                                .accessibilityHidden(true)
                        }
                        Text(service.name)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                        Text(service.role)
                            .font(.footnote)
                            .foregroundStyle(theme.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .onboardingCard(cornerRadius: 20)
                    .accessibilityElement(children: .combine)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Text(copy.sharedData)
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if let url = WanderfulPublicLinks.current.privacyPolicyURL(for: copy.language) {
                    Link(copy.privacyPolicy, destination: url)
                        .font(.footnote.weight(.bold))
                        .tint(theme.meadowText)
                }
                Spacer()
            }

            if isGranted {
                Label(copy.isGerman ? "Online-Planung ist erlaubt. Du kannst sie im Profil ausschalten."
                                    : "Online planning is allowed. You can turn it off in Profile.",
                      systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.meadowText)
                    .accessibilityIdentifier("onboarding.onlinePlanning.granted")
            } else {
                Text(copy.permissionScope)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.inkSecondary)
            }
        }
    }
}
