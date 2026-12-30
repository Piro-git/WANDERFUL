import SwiftUI

/// Fixed sticker colours for the illustrated planning surfaces: cream cards
/// with an ink outline and a hard ink drop, like the home scene's drawings.
enum ComposerPalette {
    static let ink = Color(red: 0x1F / 255, green: 0x2B / 255, blue: 0x25 / 255)
    static let inkSecondary = Color(red: 0x56 / 255, green: 0x64 / 255, blue: 0x5C / 255)
    static let cream = Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xE6 / 255)
    static let sand = Color(red: 0xE9 / 255, green: 0xD3 / 255, blue: 0xA6 / 255)
    static let sun = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0x6B / 255)
    static let forest = Color(red: 0x2F / 255, green: 0x6E / 255, blue: 0x4C / 255)
    /// Solid valley green, so white text keeps its contrast on any page background.
    static let valley = Color(red: 0x2C / 255, green: 0x68 / 255, blue: 0x49 / 255)
}

private struct ComposerStickerModifier: ViewModifier {
    let fill: Color
    let cornerRadius: CGFloat
    let lift: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(ComposerPalette.ink).offset(y: lift)
                    shape.fill(fill)
                }
            }
            .overlay { shape.strokeBorder(ComposerPalette.ink, lineWidth: 2) }
    }
}

extension View {
    func composerSticker(_ fill: Color = ComposerPalette.cream, cornerRadius: CGFloat = 22, lift: CGFloat = 3) -> some View {
        modifier(ComposerStickerModifier(fill: fill, cornerRadius: cornerRadius, lift: lift))
    }
}

/// The primary action for online planning.
struct ComposerBuildButton: View {
    let title: String
    var isEnabled = true
    var isWorking = false
    let action: () -> Void
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isWorking { ProgressView().tint(theme.onSun) }
                Text(title)
            }
        }
        .buttonStyle(.sun)
        .disabled(!isEnabled)
    }
}

/// Numbered "who does what" list shared by every place that explains online planning.
struct OnlinePlanningSteps: View {
    let copy: OnlinePlanningConsentCopy
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(copy.steps.enumerated()), id: \.element.id) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .foregroundStyle(theme.onToken)
                        .frame(width: 24, height: 24)
                        .background(theme.token, in: Circle())
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                        .accessibilityHidden(true)
                    Text("\(Text(step.service).bold()) \(step.detail)")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
                .overlay(alignment: .top) {
                    if index > 0 { Rectangle().fill(theme.separator).frame(height: 1) }
                }
                .accessibilityElement(children: .combine)
            }
            Text(copy.sharedData)
                .font(.caption)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
    }
}

/// Shown once permission is granted: one quiet line that unfolds the details.
struct OnlinePlanningStatusRow: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @State private var isExpanded = false

    var body: some View {
        let copy = OnlinePlanningConsentCopy(language: languageController.language)
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(theme.selection)
                        .frame(width: 26)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(copy.statusTitle).font(.subheadline.weight(.semibold))
                        Text(copy.statusSubtitle).font(.caption).foregroundStyle(theme.inkSecondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(theme.inkSecondary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("planning.onlineStatus")

            if isExpanded {
                OnlinePlanningSteps(copy: copy)
                    .padding(.top, 4)
                HStack {
                    if let url = WanderfulPublicLinks.current.privacyPolicyURL(for: languageController.language) {
                        Link(copy.privacyPolicy, destination: url)
                            .accessibilityIdentifier("planning.privacyPolicy")
                    }
                    Spacer()
                    Button(copy.turnOff) { consentVersion = 0 }
                        .accessibilityHint(copy.turnOffHint)
                        .accessibilityIdentifier("planning.onlineTurnOff")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.meadowText)
                .frame(minHeight: 44)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(theme.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Shown until permission is granted. The build button then reads
/// "Allow & build route", so allowing costs no extra tap.
struct OnlinePlanningConsentCard: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    var body: some View {
        let copy = OnlinePlanningConsentCopy(language: languageController.language)
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(copy.askTitle).font(.headline)
            } icon: {
                Image(systemName: "lock.shield.fill").foregroundStyle(theme.selection)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text(copy.howItWorks)
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.meadowText)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("planning.onlineConsent.details")
            if isExpanded {
                OnlinePlanningSteps(copy: copy)
                if let url = WanderfulPublicLinks.current.privacyPolicyURL(for: languageController.language) {
                    Link(copy.privacyPolicy, destination: url)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.meadowText)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("planning.privacyPolicy")
                }
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.inset, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planning.onlineConsent")
    }
}

struct OnlinePlanningPermissionSheet: View {
    enum Purpose {
        case route, localReports, packing

        func buttonTitle(_ copy: OnlinePlanningConsentCopy) -> String {
            switch self {
            case .route: copy.allowOnlinePlanning
            case .localReports: copy.allowAndRecheck
            case .packing: copy.allowAndSuggest
            }
        }
    }

    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    var publicLinks: WanderfulPublicLinks = .current
    var purpose: Purpose = .route
    var onAllow: () -> Void = {}

    var body: some View {
        let copy = OnlinePlanningConsentCopy(language: languageController.language)
        let privacyPolicyURL = publicLinks.privacyPolicyURL(for: languageController.language)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(copy.permissionScope)
                        .font(.subheadline.weight(.semibold))
                    if purpose == .localReports {
                        Text(copy.recheckDisclosure)
                            .font(.subheadline)
                            .accessibilityIdentifier("planning.permission.reports")
                    } else if purpose == .packing {
                        Text(copy.packingDisclosure)
                            .font(.subheadline)
                            .accessibilityIdentifier("planning.permission.packing")
                    }
                    OnlinePlanningSteps(copy: copy)
                    if let privacyPolicyURL {
                        Link(copy.privacyPolicy, destination: privacyPolicyURL)
                            .frame(minHeight: 44)
                    }
                }
                .padding(TrailSpacing.page)
            }
            .navigationTitle(copy.settingTitle)
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("planning.permissionSheet")
            .safeAreaInset(edge: .bottom) {
                ComposerBuildButton(title: purpose.buttonTitle(copy)) {
                    consentVersion = OnlinePlanningConsent.currentVersion
                    onAllow()
                    dismiss()
                }
                .accessibilityIdentifier("planning.permission.allow")
                .padding(TrailSpacing.page)
                .background(.background)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(copy.notNow) { dismiss() }
                        .accessibilityIdentifier("planning.permission.later")
                }
            }
        }
    }
}

struct OnlinePlanningSubmitDisclosure: View {
    let copy: OnlinePlanningConsentCopy
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        VStack(spacing: 4) {
            Text(copy.askBody)
            Text(copy.permissionScope).fontWeight(.semibold)
        }
        .font(.caption)
        .foregroundStyle(theme.ink)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
