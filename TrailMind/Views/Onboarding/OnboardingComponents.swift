import SwiftUI

// MARK: - Tactile Wanderful Button Style & Card Chrome

struct WanderfulPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var pressOffset: CGFloat = 2

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.982 : 1)
            .brightness(configuration.isPressed ? -0.025 : 0)
            .animation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0.28), value: configuration.isPressed)
    }
}

/// Adaptive Wanderful sticker surface: crisp ink framing and tactile ground shadow
/// in Light Mode, rich deep-forest surface with subtle mint-ink border in Dark Mode.
struct OnboardingStickerCardModifier: ViewModifier {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 26
    var lift: CGFloat = 3
    var fill: Color? = nil

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let cardFill = fill ?? (colorScheme == .dark ? theme.surface : OnboardingPalette.paper)
        let strokeColor = colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.82)
        let shadowColor = colorScheme == .dark ? Color.black.opacity(0.45) : OnboardingPalette.ink.opacity(0.16)

        content
            .background {
                ZStack {
                    shape.fill(shadowColor).offset(y: lift)
                    shape.fill(cardFill)
                }
            }
            .overlay {
                shape.strokeBorder(strokeColor, lineWidth: colorScheme == .dark ? 1.4 : 1.8)
            }
    }
}

extension View {
    func onboardingStickerCard(
        cornerRadius: CGFloat = 26,
        lift: CGFloat = 3,
        fill: Color? = nil
    ) -> some View {
        modifier(OnboardingStickerCardModifier(cornerRadius: cornerRadius, lift: lift, fill: fill))
    }
}

// MARK: - Eyebrow Pill

struct OnboardingEyebrowPill: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let text: String
    var dotColor: Color = OnboardingPalette.sun

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
                .overlay {
                    Circle().strokeBorder(OnboardingPalette.ink.opacity(0.75), lineWidth: 1)
                }
                .accessibilityHidden(true)

            Text(LocalizedStringKey(text))
                .font(.system(.caption, design: .rounded, weight: .heavy))
                .tracking(1.1)
                .foregroundStyle(theme.meadowText)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(
            colorScheme == .dark ? theme.surface : OnboardingPalette.cream,
            in: Capsule()
        )
        .overlay {
            Capsule().strokeBorder(
                colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.28),
                lineWidth: 1.2
            )
        }
    }
}

// MARK: - Page Container

struct OnboardingPageContainer<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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

    private var eyebrowDotColor: Color {
        switch page.step {
        case .welcome, .firstRoute: OnboardingPalette.sun
        case .experience: OnboardingPalette.meadow
        case .distance: OnboardingPalette.sky
        case .companions: OnboardingPalette.terracotta
        case .interests: OnboardingPalette.ember
        case .trust: OnboardingPalette.forest
        case .onlinePlanning: OnboardingPalette.sand
        case .location: OnboardingPalette.ember
        case .account: OnboardingPalette.berry
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Spacer(minLength: 6)

                    VStack(alignment: .leading, spacing: 9) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            OnboardingEyebrowPill(text: page.eyebrow, dotColor: eyebrowDotColor)
                        }

                        Text(LocalizedStringKey(title))
                            .font(.system(.title, design: .rounded, weight: .heavy))
                            .tracking(-0.5)
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($isHeadingFocused)

                        Text(LocalizedStringKey(bodyText))
                            .font(.subheadline)
                            .foregroundStyle(theme.inkSecondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    content

                    Spacer(minLength: 16)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                .padding(.horizontal, 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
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

// MARK: - Scenic Trail Progress Bar

/// A playful Wanderful hiking trail progress track with a miniature hiker/Buddy
/// marker advancing toward a tiny ember summit flag.
struct OnboardingProgressRoute: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stepCount: Int
    let currentIndex: Int
    let progress: Double
    var onSelectStep: ((Int) -> Void)? = nil

    var body: some View {
        GeometryReader { proxy in
            let normalized = max(
                0,
                min(1, Double(currentIndex) / Double(max(stepCount - 1, 1)))
            )
            let leadingInset: CGFloat = 14
            let trailingInset: CGFloat = 26
            let trackWidth = max(1, proxy.size.width - leadingInset - trailingInset)
            let filledWidth = trackWidth * normalized
            let markerX = leadingInset + filledWidth

            ZStack(alignment: .leading) {
                // Base trail track with crisp ink border
                Capsule()
                    .fill(colorScheme == .dark ? theme.surface : OnboardingPalette.cream)
                    .frame(height: 10)
                    .overlay {
                        Capsule().strokeBorder(
                            colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.65),
                            lineWidth: 1.5
                        )
                    }
                    .padding(.leading, leadingInset)
                    .padding(.trailing, trailingInset)

                // Completed meadow path fill
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [OnboardingPalette.meadow, OnboardingPalette.forest],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(10, filledWidth), height: 10)
                    .overlay {
                        Capsule().strokeBorder(
                            colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.8),
                            lineWidth: 1.4
                        )
                    }
                    .padding(.leading, leadingInset)

                // Subtle milestone ticks along the trail
                HStack(spacing: 0) {
                    ForEach(0..<stepCount, id: \.self) { index in
                        let isReached = index <= currentIndex
                        let isCurrent = index == currentIndex
                        Circle()
                            .fill(isReached ? OnboardingPalette.sun : (colorScheme == .dark ? theme.inkSecondary.opacity(0.45) : OnboardingPalette.ink.opacity(0.24)))
                            .frame(width: isCurrent ? 0 : 4.5, height: isCurrent ? 0 : 4.5)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.leading, leadingInset - 2)
                .padding(.trailing, trailingInset - 2)

                // Summit goal flag at the trailing end
                Canvas { context, size in
                    var pole = Path()
                    pole.move(to: CGPoint(x: 2, y: size.height))
                    pole.addLine(to: CGPoint(x: 2, y: 1))
                    context.stroke(pole, with: .color(colorScheme == .dark ? OnboardingPalette.cream : OnboardingPalette.ink), lineWidth: 1.8)
                    var flag = Path()
                    flag.move(to: CGPoint(x: 2, y: 1))
                    flag.addLine(to: CGPoint(x: size.width - 1, y: 4.5))
                    flag.addLine(to: CGPoint(x: 2, y: 8.5))
                    flag.closeSubpath()
                    context.fill(flag, with: .color(currentIndex == stepCount - 1 ? OnboardingPalette.sun : OnboardingPalette.ember))
                    context.stroke(flag, with: .color(OnboardingPalette.ink), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
                }
                .frame(width: 12, height: 16)
                .position(x: proxy.size.width - 8, y: proxy.size.height / 2 - 4)

                // Trail Buddy moving along the path
                ZStack {
                    Circle()
                        .fill(OnboardingPalette.sun)
                        .frame(width: 24, height: 24)
                        .overlay {
                            Circle().strokeBorder(OnboardingPalette.ink, lineWidth: 1.8)
                        }
                        .shadow(color: OnboardingPalette.ink.opacity(0.22), radius: 2, y: 1.5)
                    WanderfulMascot()
                        .frame(width: 17, height: 18)
                        .offset(y: -0.5)
                }
                .position(x: markerX, y: proxy.size.height / 2)
                .animation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.28), value: currentIndex)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard let onSelectStep, stepCount > 1 else { return }
                let ratio = max(0, min(1, (location.x - leadingInset) / trackWidth))
                let tapped = Int((ratio * Double(stepCount - 1)).rounded())
                if tapped < currentIndex {
                    onSelectStep(tapped)
                }
            }
        }
    }
}

// MARK: - Legacy Illustration Wrapper (Preserved for Catalog Compatibility)

struct OnboardingJourneyIllustration: View {
    let assetName: String
    let accessibilityLabel: String
    var height: CGFloat = 112

    var body: some View {
        OnboardingWelcomeHeroScene(height: height)
    }
}

// MARK: - Welcome Page (Page 1)

struct OnboardingWelcomePage: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let page: OnboardingView.Page
    var isActive: Bool = true
    @AccessibilityFocusState private var isHeadingFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let heroHeight = min(232, max(168, proxy.size.height * 0.39))

            ScrollView {
                VStack(spacing: 16) {
                    Spacer(minLength: 2)

                    OnboardingWelcomeHeroScene(height: heroHeight)

                    VStack(spacing: 10) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            OnboardingEyebrowPill(text: page.eyebrow, dotColor: OnboardingPalette.sun)
                        }

                        Text(LocalizedStringKey(page.title))
                            .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                            .tracking(-0.7)
                            .foregroundStyle(theme.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($isHeadingFocused)

                        Text(LocalizedStringKey(page.body))
                            .font(.body)
                            .foregroundStyle(theme.inkSecondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("onboarding.welcome.summary")
                    }
                    .frame(maxWidth: 344)

                    if !dynamicTypeSize.isAccessibilitySize {
                        HStack(spacing: 6) {
                            welcomeFeatureChip(icon: .occasional, label: "Your pace")
                            welcomeFeatureChip(icon: .viewpoints, label: "Your taste")
                            welcomeFeatureChip(icon: .trailMap, label: "First route")
                        }
                        .padding(.top, 2)
                        .accessibilityElement(children: .ignore)
                        .accessibilityHidden(true)
                    }

                    Spacer(minLength: 8)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                .padding(.horizontal, 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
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

    private func welcomeFeatureChip(icon: OnboardingSketchIcon, label: String) -> some View {
        HStack(spacing: 6) {
            OnboardingSketchBadge(icon: icon, size: 24)
            Text(LocalizedStringKey(label))
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.leading, 5)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
        .background(
            colorScheme == .dark ? theme.surface : OnboardingPalette.cream,
            in: Capsule()
        )
        .overlay {
            Capsule().strokeBorder(
                colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.55),
                lineWidth: 1.3
            )
        }
    }
}

// MARK: - Live Trail Profile Stamp Ribbon (Steps 2–5)

struct OnboardingProfileStamp: Identifiable, Equatable {
    let id: String
    let label: String
    let accent: Color
}

/// A compact, joyful ribbon that fills up with your personal Trail Profile
/// choices as you answer — connecting each step to the profile you're building.
struct OnboardingLiveProfileStrip: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let stamps: [OnboardingProfileStamp]

    var body: some View {
        if !stamps.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    HStack(spacing: 5) {
                        WanderfulMascot()
                            .frame(width: 16, height: 17)
                        Text("Your Trail Profile")
                            .font(.system(.caption2, design: .rounded, weight: .heavy))
                            .foregroundStyle(theme.meadowText)
                    }
                    .padding(.trailing, 2)

                    ForEach(stamps) { stamp in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(stamp.accent)
                                .frame(width: 7, height: 7)
                                .overlay {
                                    Circle().strokeBorder(OnboardingPalette.ink.opacity(0.7), lineWidth: 0.9)
                                }
                            Text(LocalizedStringKey(stamp.label))
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(theme.ink)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            colorScheme == .dark ? theme.surface : OnboardingPalette.paper,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().strokeBorder(
                                colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.45),
                                lineWidth: 1.2
                            )
                        }
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 2)
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Trail Buddy Micro-Speech Note

/// Trail Buddy reacting warmly in a Wanderful speech bubble (same language as RouteBuddyNote).
struct OnboardingBuddyNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            WanderfulMascot()
                .frame(width: 46, height: 52)
                .padding(.bottom, -2)

            Text(LocalizedStringKey(text))
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(OnboardingPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background {
                    ZStack {
                        SideSpeechBubbleShape(cornerRadius: 18, tailSize: 8)
                            .fill(OnboardingPalette.ink)
                            .offset(y: 2.5)
                        SideSpeechBubbleShape(cornerRadius: 18, tailSize: 8)
                            .fill(OnboardingPalette.cream)
                        SideSpeechBubbleShape(cornerRadius: 18, tailSize: 8)
                            .stroke(OnboardingPalette.ink, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
                    }
                }
                .padding(.leading, 6)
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
        .onboardingStickerCard(cornerRadius: 26, lift: 3)
    }
}

struct OnboardingChoiceRow: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let subtitle: String
    let symbol: String
    var sketchIcon: OnboardingSketchIcon? = nil
    let isSelected: Bool
    let accessibilityID: String
    var accessibilityHint: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                if let sketchIcon {
                    OnboardingSketchBadge(icon: sketchIcon, size: 46, isSelected: isSelected)
                        .rotationEffect(.degrees(isSelected && !reduceMotion ? -3 : 0))
                        .scaleEffect(isSelected && !reduceMotion ? 1.05 : 1)
                        .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.38), value: isSelected)
                } else {
                    WanderfulSymbol(symbol: symbol)
                        .font(.body.weight(.semibold))
                        .dynamicTypeSize(.large)
                        .foregroundStyle(theme.meadowText)
                        .frame(width: 44, height: 44)
                        .background(
                            isSelected ? theme.surface.opacity(0.88) : theme.mintSelected.opacity(0.32),
                            in: Circle()
                        )
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title))
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(LocalizedStringKey(subtitle))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                ZStack {
                    Circle()
                        .fill(isSelected ? OnboardingPalette.sun : Color.clear)
                        .frame(width: 26, height: 26)
                        .overlay {
                            Circle().strokeBorder(
                                isSelected
                                    ? OnboardingPalette.ink
                                    : (colorScheme == .dark ? theme.inkSecondary.opacity(0.6) : OnboardingPalette.ink.opacity(0.35)),
                                lineWidth: isSelected ? 1.8 : 1.6
                            )
                        }

                    if isSelected {
                        Image(systemName: "checkmark")
                            .dynamicTypeSize(.large)
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(OnboardingPalette.ink)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .background(
                isSelected ? theme.mintSelected.opacity(colorScheme == .dark ? 0.72 : 0.78) : Color.clear,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            colorScheme == .dark ? theme.meadowText : OnboardingPalette.ink.opacity(0.8),
                            lineWidth: 1.6
                        )
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(WanderfulPressStyle(pressOffset: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Selected" : "Not selected")))
        .accessibilityHint(Text(LocalizedStringKey(accessibilityHint)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityID)
    }
}

// MARK: - Experience Card (Page 5 of 9 — Hand-Sketched Multi-Color Taste Tiles)

struct OnboardingExperienceCard: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let subtitle: String
    let sketchIcon: OnboardingSketchIcon
    let isSelected: Bool
    let isEnabled: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let cardFill: Color = isSelected
            ? (colorScheme == .dark ? theme.sand : OnboardingPalette.sandWash)
            : (colorScheme == .dark ? theme.surface : OnboardingPalette.paper)
        let shadowColor = colorScheme == .dark ? Color.black.opacity(0.42) : OnboardingPalette.ink.opacity(isSelected ? 0.85 : 0.14)

        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    OnboardingSketchBadge(icon: sketchIcon, size: 46, isSelected: isSelected)
                        .rotationEffect(.degrees(isSelected && !reduceMotion ? -4 : 0))
                        .scaleEffect(isSelected && !reduceMotion ? 1.07 : 1)
                        .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.42), value: isSelected)

                    Spacer(minLength: 6)

                    ZStack {
                        Circle()
                            .fill(isSelected ? OnboardingPalette.sun : (colorScheme == .dark ? theme.field : OnboardingPalette.cream))
                            .frame(width: 24, height: 24)
                            .overlay {
                                Circle().strokeBorder(
                                    isSelected
                                        ? OnboardingPalette.ink
                                        : (colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.35)),
                                    lineWidth: isSelected ? 1.8 : 1.4
                                )
                            }
                        Image(systemName: isSelected ? "checkmark" : "plus")
                            .dynamicTypeSize(.large)
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(isSelected ? OnboardingPalette.ink : theme.inkSecondary)
                    }
                    .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title))
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(LocalizedStringKey(subtitle))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .background {
                ZStack {
                    shape.fill(shadowColor).offset(y: isSelected ? 3.5 : 2.5)
                    shape.fill(cardFill)
                }
            }
            .overlay {
                if isSelected {
                    // Wanderful's signature dashed sand border teaches that
                    // chosen tastes are requested preferences, not guarantees.
                    shape.strokeBorder(
                        colorScheme == .dark ? theme.warning : OnboardingPalette.ink,
                        style: StrokeStyle(lineWidth: 2, dash: [6, 4])
                    )
                } else {
                    shape.strokeBorder(
                        colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.68),
                        lineWidth: 1.5
                    )
                }
            }
            .opacity(isEnabled ? 1 : 0.40)
            .contentShape(shape)
        }
        .buttonStyle(WanderfulPressStyle(pressOffset: 2))
        .disabled(!isEnabled)
        .accessibilityLabel(Text(LocalizedStringKey(title)))
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Requested" : "Not requested")))
        .accessibilityHint("Requested preference; Wanderful confirms it only when route data can.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityID)
    }
}

/// Interactive 3-slot Taste Collector bar showing the user's picks filling up live.
struct OnboardingTasteCollector: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let selected: [OnboardingView.Draft.RequestedExperience]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                if index < selected.count {
                    let item = selected[index]
                    let icon = OnboardingSketchIcon(experience: item)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(icon.accentColor)
                            .frame(width: 8, height: 8)
                            .overlay { Circle().strokeBorder(OnboardingPalette.ink, lineWidth: 1) }
                        Text(LocalizedStringKey(item.title))
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(
                        colorScheme == .dark ? theme.sand : OnboardingPalette.sandWash,
                        in: Capsule()
                    )
                    .overlay {
                        Capsule().strokeBorder(
                            colorScheme == .dark ? theme.warning : OnboardingPalette.ink,
                            style: StrokeStyle(lineWidth: 1.4, dash: [4, 3])
                        )
                    }
                } else {
                    HStack(spacing: 4) {
                        Circle()
                            .strokeBorder(theme.inkSecondary.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [2, 2]))
                            .frame(width: 8, height: 8)
                        Text("\(index + 1)")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(theme.inkSecondary.opacity(0.75))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(
                        (colorScheme == .dark ? theme.surface : OnboardingPalette.cream).opacity(0.65),
                        in: Capsule()
                    )
                    .overlay {
                        Capsule().strokeBorder(
                            theme.inkSecondary.opacity(0.32),
                            style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])
                        )
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Unit Picker (Page 3)

struct OnboardingUnitPicker: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selection: OnboardingView.Draft.ComfortUnit
    let onChange: (OnboardingView.Draft.ComfortUnit) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingView.Draft.ComfortUnit.allCases) { unit in
                let isSelected = selection == unit
                Button {
                    selection = unit
                    onChange(unit)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: unit == .kilometers ? "point.bottomleft.forward.to.point.topright.scurvepath" : "clock")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                        Text(LocalizedStringKey(unit.title))
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    }
                    .foregroundStyle(
                        isSelected
                            ? OnboardingPalette.ink
                            : theme.inkSecondary
                    )
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        isSelected ? OnboardingPalette.sun : Color.clear,
                        in: Capsule()
                    )
                    .overlay {
                        if isSelected {
                            Capsule().strokeBorder(OnboardingPalette.ink, lineWidth: 1.6)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("onboarding.comfort-unit.\(unit.rawValue)")
            }
        }
        .padding(4)
        .background(
            colorScheme == .dark ? theme.surface : OnboardingPalette.cream,
            in: Capsule()
        )
        .overlay {
            Capsule().strokeBorder(
                colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.7),
                lineWidth: 1.6
            )
        }
        .accessibilityElement(children: .contain)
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
            .onboardingStickerCard(cornerRadius: 26, lift: 3)
        }
    }
}

// MARK: - Benefit Row (Location & Account Steps)

struct OnboardingBenefitRow: View {
    @Environment(TrailTheme.self) private var theme
    let symbol: String
    var sketchIcon: OnboardingSketchIcon? = nil
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 13) {
            if let sketchIcon {
                OnboardingSketchBadge(icon: sketchIcon, size: 44)
            } else {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .dynamicTypeSize(.large)
                    .foregroundStyle(theme.meadowText)
                    .frame(width: 44, height: 44)
                    .background(theme.mintSelected.opacity(0.32), in: Circle())
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title))
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(theme.ink)
                Text(LocalizedStringKey(subtitle))
                    .font(.caption.weight(.medium))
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

// MARK: - Personal Trail Profile Passport (Page 9 — First Route)

/// Celebrates the personalized Trail Profile built during onboarding right above
/// the tailored first-route wish.
struct OnboardingProfilePassportCard: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let stamps: [OnboardingProfileStamp]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(OnboardingPalette.mintWash)
                        .frame(width: 46, height: 46)
                        .overlay { Circle().strokeBorder(OnboardingPalette.ink, lineWidth: 1.6) }
                    WanderfulMascot()
                        .frame(width: 32, height: 36)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(stamps.isEmpty ? "Ready when you are" : "Your Trail Profile is ready")
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(theme.ink)
                    Text(stamps.isEmpty
                         ? "Tell me where to start — you can tune preferences anytime."
                         : "Saved on this iPhone to shape your first route.")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if !stamps.isEmpty {
                WrappingChipLayout(spacing: 6) {
                    ForEach(stamps) { stamp in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(stamp.accent)
                                .frame(width: 7, height: 7)
                                .overlay { Circle().strokeBorder(OnboardingPalette.ink.opacity(0.7), lineWidth: 0.9) }
                            Text(LocalizedStringKey(stamp.label))
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(theme.ink)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            colorScheme == .dark ? theme.field : OnboardingPalette.cream,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().strokeBorder(
                                colorScheme == .dark ? theme.outline : OnboardingPalette.ink.opacity(0.45),
                                lineWidth: 1.2
                            )
                        }
                    }
                }
            }
        }
        .padding(12)
        .onboardingStickerCard(cornerRadius: 22, lift: 3)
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
        ScrollView {
            VStack(spacing: 20) {
                WanderfulMascot().frame(width: 92, height: 112)
                VStack(spacing: 16) {
                    Text("Your local Trail Profile needs a fresh start")
                        .font(.trailTitle).foregroundStyle(theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("The saved record can’t be read safely. Discard it to begin again. No account or network connection is required.")
                        .font(.body).foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .padding(24)
                .background(theme.surface, in: SpeechCardShape())
                .shadow(color: theme.cardShadow, radius: 14, y: 5)
                Button("Discard unreadable record", action: discard)
                    .buttonStyle(.borderedProminent)
                    .tint(theme.brandFillBright)
                    .frame(minHeight: 48)
                    .accessibilityIdentifier("onboarding.recovery.discard")
            }
            .padding(24)
        }
        .background(theme.mint)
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
                                .overlay { Circle().strokeBorder(ComposerPalette.ink, lineWidth: 1.6) }

                            Text("\(service.stepNumber)")
                                .font(.system(.caption2, design: .rounded, weight: .black))
                                .foregroundStyle(ComposerPalette.ink)
                                .frame(width: 18, height: 18)
                                .background(OnboardingPalette.sun, in: Circle())
                                .overlay { Circle().strokeBorder(ComposerPalette.ink, lineWidth: 1.2) }
                                .offset(x: 6, y: -4)
                                .accessibilityHidden(true)
                        }
                        Text(service.name)
                            .font(.system(.footnote, design: .rounded, weight: .heavy))
                        Text(service.role)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ComposerPalette.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(ComposerPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .composerSticker(cornerRadius: 18)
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
