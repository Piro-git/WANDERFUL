import SwiftUI

struct OnboardingPageContainer<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(TrailTheme.self) private var theme
    let page: OnboardingView.Page
    let title: String
    private let bodyText: String
    private let content: Content
    @AccessibilityFocusState private var isHeadingFocused: Bool

    init(
        page: OnboardingView.Page,
        title: String,
        body: String,
        @ViewBuilder content: () -> Content
    ) {
        self.page = page
        self.title = title
        bodyText = body
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Spacer(minLength: 12)

                    VStack(alignment: .leading, spacing: 10) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            Text(LocalizedStringKey(page.eyebrow))
                                .font(.caption.weight(.bold))
                                .tracking(1.5)
                                .foregroundStyle(theme.inkSecondary)
                        }

                        Text(LocalizedStringKey(title))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .tracking(-0.7)
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($isHeadingFocused)

                        Text(LocalizedStringKey(bodyText))
                            .font(.body)
                            .foregroundStyle(theme.inkSecondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    content

                    Spacer(minLength: 18)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                .padding(.horizontal, 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .accessibilityIdentifier("onboarding.page.\(page.step.rawValue)")
        .task(id: page.step) {
            await Task.yield()
            isHeadingFocused = true
        }
    }
}

struct OnboardingProgressRoute: View {
    @Environment(TrailTheme.self) private var theme
    let stepCount: Int
    let currentIndex: Int
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            let normalized = max(
                0,
                min(1, (progress * Double(stepCount) - 1) / Double(max(stepCount - 1, 1)))
            )

            ZStack {
                Capsule()
                    .fill(theme.inkSecondary)
                    .frame(height: 4)

                HStack(spacing: 0) {
                    Capsule()
                        .fill(theme.meadowText)
                        .frame(width: proxy.size.width * normalized, height: 4)
                    Spacer(minLength: 0)
                }

                HStack(spacing: 0) {
                    ForEach(0..<stepCount, id: \.self) { index in
                        ZStack {
                            Circle()
                                .fill(
                                    index <= currentIndex
                                        ? theme.meadowText
                                        : theme.inkSecondary
                                )
                                .frame(
                                    width: index == currentIndex ? 18 : 14,
                                    height: index == currentIndex ? 18 : 14
                                )
                                .overlay {
                                    Circle()
                                        .stroke(
                                            index == currentIndex
                                                ? theme.ink
                                                : theme.inkSecondary,
                                            lineWidth: index == currentIndex ? 3 : 2
                                        )
                                }

                            if index < currentIndex {
                                Image(systemName: "checkmark")
                .dynamicTypeSize(.large)
                                    .font(.system(size: 7, weight: .black))
                                    .foregroundStyle(theme.surface)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct OnboardingJourneyIllustration: View {
    let assetName: String
    let accessibilityLabel: String
    var height: CGFloat = 112

    var body: some View {
        // The approved home illustration already includes Trail Buddy and is
        // decorative; each step's meaning remains in its heading and choices.
        GeometryReader { proxy in
            Image("wf.home.scene")
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: height)
                .clipped()
        }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: TrailSpacing.radius))
            .accessibilityHidden(true)
    }
}

struct OnboardingWelcomePage: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(TrailTheme.self) private var theme
    let page: OnboardingView.Page
    @AccessibilityFocusState private var isHeadingFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let heroHeight = min(280, max(190, proxy.size.height * 0.46))

            ScrollView {
                VStack(spacing: 18) {
                    Spacer(minLength: 4)

                    OnboardingJourneyIllustration(
                        assetName: page.step.illustrationAssetName,
                        accessibilityLabel: page.step.illustrationAccessibilityLabel,
                        height: heroHeight
                    )

                    VStack(spacing: 10) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            Text(LocalizedStringKey(page.eyebrow))
                                .font(.caption.weight(.bold))
                                .tracking(1.5)
                                .foregroundStyle(theme.inkSecondary)
                        }

                        Text(LocalizedStringKey(page.title))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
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
                    }
                    .frame(maxWidth: 340)

                    Spacer(minLength: 12)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                .padding(.horizontal, 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .accessibilityIdentifier("onboarding.page.\(page.step.rawValue)")
        .task(id: page.step) {
            await Task.yield()
            isHeadingFocused = true
        }
    }
}

struct OnboardingChoicePanel<Content: View>: View {
    @Environment(TrailTheme.self) private var theme
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 2) {
            content
        }
        .padding(8)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: theme.cardShadow, radius: 14, y: 5)
    }
}

struct OnboardingChoiceRow: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let subtitle: String
    let symbol: String
    let isSelected: Bool
    let accessibilityID: String
    var accessibilityHint: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                WanderfulSymbol(symbol: symbol)
                    .font(.body.weight(.semibold))
                    .dynamicTypeSize(.large)
                    .foregroundStyle(theme.meadowText)
                    .frame(width: 42, height: 42)
                    .background(
                        isSelected ? theme.surface.opacity(0.88) : theme.mintSelected.opacity(0.32),
                        in: Circle()
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(LocalizedStringKey(title))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(LocalizedStringKey(subtitle))
                        .font(.caption)
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .dynamicTypeSize(.large)
                    .font(.title2)
                    .foregroundStyle(isSelected ? theme.meadowText : theme.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(
                isSelected ? theme.mintSelected.opacity(0.62) : Color.clear,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Selected" : "Not selected")))
        .accessibilityHint(Text(LocalizedStringKey(accessibilityHint)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityID)
    }
}

struct OnboardingExperienceCard: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let symbol: String
    let isSelected: Bool
    let isEnabled: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    WanderfulSymbol(symbol: symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(theme.meadowText)
                    Spacer(minLength: 6)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                .dynamicTypeSize(.large)
                        .font(.wanderfulRowTitle)
                        .foregroundStyle(isSelected ? theme.meadowText : theme.inkSecondary)
                }

                Text(LocalizedStringKey(title))
                    .font(.wanderfulRowTitle)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .background(
                isSelected ? theme.sand : theme.surface,
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isSelected ? theme.warning : theme.separator, style: StrokeStyle(lineWidth: 1, dash: isSelected ? [4, 3] : []))
            }
            .opacity(isEnabled ? 1 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(Text(LocalizedStringKey(title)))
        .accessibilityValue(Text(LocalizedStringKey(isSelected ? "Requested" : "Not requested")))
        .accessibilityHint("Requested preference; Wanderful confirms it only when route data can.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityID)
    }
}

struct OnboardingUnitPicker: View {
    @Environment(TrailTheme.self) private var theme
    @Binding var selection: OnboardingView.Draft.ComfortUnit
    let onChange: (OnboardingView.Draft.ComfortUnit) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(OnboardingView.Draft.ComfortUnit.allCases) { unit in
                Button {
                    selection = unit
                    onChange(unit)
                } label: {
                    Text(LocalizedStringKey(unit.title))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(
                            selection == unit
                                ? theme.meadowText
                                : theme.inkSecondary
                        )
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            selection == unit ? theme.surface : Color.clear,
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == unit ? .isSelected : [])
                .accessibilityIdentifier("onboarding.comfort-unit.\(unit.rawValue)")
            }
        }
        .padding(4)
        .background(theme.field, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Comfort measured by")
    }
}

struct OnboardingUnknownNote: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Label {
            Text("Not knowing is an answer. You can change this later.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "leaf")
                .dynamicTypeSize(.large)
                .foregroundStyle(theme.meadowText)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(theme.inkSecondary)
        .padding(.horizontal, 8)
    }
}

struct OnboardingSoFarCard: View {
    @Environment(TrailTheme.self) private var theme
    let summary: String

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: "sparkles")
                .dynamicTypeSize(.large)
                .font(.headline.weight(.semibold))
                .foregroundStyle(theme.ink)
                .frame(width: 44, height: 44)
                .background(
                    theme.meadowText.opacity(0.18),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .accessibilityHidden(true)

            Text(summary)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.inkSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.field, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityLabel(summary)
        .accessibilityIdentifier("onboarding.so-far")
    }
}

struct OnboardingTrustCard: View {
    @Environment(TrailTheme.self) private var theme

    private let items = [
        ("map.fill", "AI-assisted route. Review the mapped route before starting."),
        ("cloud.sun.fill", "Check weather, local rules, trail conditions and water availability."),
        ("exclamationmark.triangle.fill", "Outdoor conditions can change quickly.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ZStack {
                Circle()
                    .fill(theme.mintSelected.opacity(0.55))
                    .frame(width: 92, height: 92)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                .dynamicTypeSize(.large)
                    .font(.system(size: 40, weight: .semibold))
                    .dynamicTypeSize(.large)
                    .foregroundStyle(theme.meadowText)
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)

            ForEach(items, id: \.1) { item in
                HStack(alignment: .top, spacing: 13) {
                    Image(systemName: item.0)
                .dynamicTypeSize(.large)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(theme.meadowText)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(LocalizedStringKey(item.1))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }

            Divider().overlay(theme.meadowText.opacity(0.10))

            Text("Requested features are preferences, not verified guarantees.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: theme.cardShadow, radius: 14, y: 5)
    }
}

enum OnboardingGermanCopy {
    static func experience(_ value: OnboardingView.Draft.RequestedExperience) -> String {
        switch value {
        case .viewpoints: "Aussicht"
        case .forest: "Wald"
        case .quietNature: "Ruhige Natur"
        case .waterfalls: "Wasserfälle"
        case .peaks: "Gipfel"
        case .lakes: "Seen"
        case .huts: "Hütten"
        case .landmarks: "Sehenswürdigkeiten"
        }
    }

    static func avoidance(_ value: OnboardingView.Draft.SoftAvoidance) -> String {
        switch value {
        case .steepClimbs: "Steile Anstiege"
        case .longRoadSections: "Lange Straßenabschnitte"
        case .repeatedSections: "Wiederholte Abschnitte"
        }
    }
}

struct OnboardingProfileRecap: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.locale) private var locale
    let draft: OnboardingView.Draft
    let onEdit: (OnboardingView.Step) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 13) {
                WanderfulIconImage(draft.activity.map { WanderfulIcon(activity: $0) } ?? .hike, size: 32)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(theme.meadowText)
                    .frame(width: 54, height: 54)
                    .background(theme.mintSelected.opacity(0.70), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("YOUR TRAIL PROFILE")
                        .font(.caption2.weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(theme.inkSecondary)
                    Text(profileTitle)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 0) {
                OnboardingProfileRow(
                    title: "Usual activity",
                    value: recapActivity,
                    symbol: "figure.hiking",
                    action: { onEdit(.activity) }
                )
                Divider().padding(.leading, 48)
                OnboardingProfileRow(
                    title: "Comfortable outing",
                    value: recapComfort,
                    symbol: "ruler",
                    action: { onEdit(.distance) }
                )
                Divider().padding(.leading, 48)
                OnboardingProfileRow(
                    title: "Usual route shape",
                    value: recapShape,
                    symbol: "arrow.triangle.2.circlepath",
                    action: { onEdit(.routeShape) }
                )
                Divider().padding(.leading, 48)
                OnboardingProfileRow(
                    title: "Lean away from",
                    value: recapAvoidances,
                    symbol: "arrow.down.right",
                    action: { onEdit(.effort) }
                )
                Divider().padding(.leading, 48)
                OnboardingProfileRow(
                    title: "Requested experiences",
                    value: recapExperiences,
                    symbol: "sparkles",
                    action: { onEdit(.interests) }
                )
            }
            .background(theme.mintSelected.opacity(0.22), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            Label("Saves locally first. No account needed.", systemImage: "iphone.gen3")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.meadowText)

            Text("Your next route request always wins. Wanderful uses these defaults only when your request leaves a gap.")
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: theme.cardShadow, radius: 14, y: 5)
    }

    private var isGerman: Bool { locale.language.languageCode?.identifier == "de" }
    private var recapActivity: String {
        guard isGerman else { return draft.activityLabel }
        switch draft.activity {
        case .hiking: return "Wandern"
        case .trailRunning: return "Trailrunning"
        case .biking: return "Radfahren"
        case nil: return "Nicht festgelegt"
        }
    }
    private var recapComfort: String {
        guard isGerman else { return draft.comfortLabel }
        guard let range = draft.comfortRange else { return "Nicht festgelegt" }
        return range.unit == .hours ? "\(Int(range.minimum))–\(Int(range.maximum)) Stunden" : range.label
    }
    private var recapShape: String {
        guard isGerman else { return draft.routeShapeLabel }
        guard let shape = draft.routeShape else { return "Nicht festgelegt" }
        return shape == .loop ? "Rundtour" : "Streckentour"
    }
    private var recapAvoidances: String {
        guard isGerman else { return draft.softAvoidancesLabel }
        guard let values = draft.softAvoidances else { return "Nicht festgelegt" }
        return values.isEmpty ? "Nichts ausgewählt" : values.sorted { $0.rawValue < $1.rawValue }.map { OnboardingGermanCopy.avoidance($0) }.joined(separator: ", ")
    }
    private var recapExperiences: String {
        guard isGerman else { return draft.requestedExperiencesLabel }
        guard let values = draft.requestedExperiences else { return "Nicht festgelegt" }
        return values.isEmpty ? "Nichts ausgewählt" : values.sorted { $0.rawValue < $1.rawValue }.map { OnboardingGermanCopy.experience($0) }.joined(separator: ", ")
    }

    private var profileTitle: String {
        if isGerman { return draft.activity == nil ? "Offen für deine Wünsche" : "Ein flexibler Ausgangspunkt für dich" }
        if let activity = draft.activity {
            return "A flexible \(activity.rawValue.lowercased()) starting point"
        }
        return "Open by default, ready for your request"
    }
}

private struct OnboardingProfileRow: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let value: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                WanderfulSymbol(symbol: symbol)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.meadowText)
                    .frame(width: 36, height: 36)
                    .background(theme.surface.opacity(0.78), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.inkSecondary)
                    Text(value)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                .dynamicTypeSize(.large)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

struct TrailMindMark: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        HStack(spacing: 9) {
            WanderfulIconImage(.plan, size: 24)
                .font(.wanderfulRowTitle)
            Text("Wanderful")
                .font(.headline.weight(.bold))
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .combine)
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

/// The online planning step: who does what, said once, with the permission
/// given by the step's primary button.
struct OnboardingOnlinePlanningContent: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let copy: OnlinePlanningConsentCopy
    let isGranted: Bool

    private struct Service: Identifiable {
        let id: String
        let icon: WanderfulIcon
        let name: String
        let role: String
    }

    private var services: [Service] {
        let german = copy.isGerman
        return [
            Service(id: "gemini", icon: .spark, name: "Gemini",
                    role: german ? "versteht deinen Wunsch" : "understands your request"),
            Service(id: "research", icon: .map, name: german ? "Recherche" : "Research",
                    role: german ? "findet passende Orte" : "finds matching places"),
            Service(id: "graphhopper", icon: .loop, name: "GraphHopper",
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
                    VStack(spacing: 5) {
                        WanderfulIconImage(service.icon, size: 22)
                            .frame(width: 36, height: 36)
                            .background(.white, in: Circle())
                            .overlay { Circle().strokeBorder(ComposerPalette.ink, lineWidth: 1.5) }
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
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .composerSticker(cornerRadius: 18)
                    .accessibilityElement(children: .combine)
                }
            }

            Text(copy.sharedData)
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if let url = WanderfulPublicLinks.current.privacyPolicy.url {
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
                Text(copy.isGerman ? "Jederzeit im Profil änderbar." : "You can change this anytime in Profile.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.inkSecondary)
            }
        }
    }
}
