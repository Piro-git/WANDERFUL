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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                WanderfulIconImage(.spark, size: 22, relativeTo: .headline)
                    .environment(\.colorScheme, .light)
                Text(title)
            }
            .font(.system(.headline, design: .rounded, weight: .heavy))
            .foregroundStyle(ComposerPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 12)
            .composerSticker(isEnabled ? ComposerPalette.sun : ComposerPalette.sand, cornerRadius: 19, lift: 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

/// Numbered "who does what" list shared by every place that explains online planning.
struct OnlinePlanningSteps: View {
    let copy: OnlinePlanningConsentCopy
    var onCream = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(copy.steps.enumerated()), id: \.element.id) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .foregroundStyle(ComposerPalette.ink)
                        .frame(width: 24, height: 24)
                        .background(ComposerPalette.sand, in: Circle())
                        .overlay { Circle().strokeBorder(ComposerPalette.ink, lineWidth: 1.5) }
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                        .accessibilityHidden(true)
                    Text("\(Text(step.service).bold()) \(step.detail)")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
                .overlay(alignment: .top) {
                    if index > 0 {
                        Rectangle().fill(onCream ? ComposerPalette.ink.opacity(0.12) : .white.opacity(0.14)).frame(height: 1)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text(copy.sharedData)
                .font(.caption)
                .opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
    }
}

/// Shown once permission is granted: one quiet line that unfolds the details.
struct OnlinePlanningStatusRow: View {
    @Environment(AppLanguageController.self) private var languageController
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @State private var isExpanded = false

    var body: some View {
        let copy = OnlinePlanningConsentCopy(language: languageController.language)
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    WanderfulIconDisc(icon: .shield, diameter: 30, iconSize: 19)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(copy.statusTitle).font(.system(.subheadline, design: .rounded, weight: .heavy))
                        Text(copy.statusSubtitle).font(.caption.weight(.semibold)).opacity(0.8)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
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
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .foregroundStyle(ComposerPalette.sun)
                .padding(.top, 6)
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .background(ComposerPalette.valley, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 1)
        }
    }
}

/// Shown until permission is granted. The build button then reads
/// "Allow & build route", so allowing costs no extra tap.
struct OnlinePlanningConsentCard: View {
    @Environment(AppLanguageController.self) private var languageController
    @State private var isExpanded = false

    var body: some View {
        let copy = OnlinePlanningConsentCopy(language: languageController.language)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                WanderfulIconImage(.shield, size: 24, relativeTo: .headline)
                    .environment(\.colorScheme, .light)
                Text(copy.askTitle).font(.system(.subheadline, design: .rounded, weight: .heavy))
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text(copy.howItWorks)
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .foregroundStyle(ComposerPalette.forest)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("planning.onlineConsent.details")
            if isExpanded {
                OnlinePlanningSteps(copy: copy, onCream: true)
                if let url = WanderfulPublicLinks.current.privacyPolicyURL(for: languageController.language) {
                    Link(copy.privacyPolicy, destination: url)
                        .font(.system(.footnote, design: .rounded, weight: .heavy))
                        .foregroundStyle(ComposerPalette.forest)
                        .padding(.top, 4)
                        .accessibilityIdentifier("planning.privacyPolicy")
                }
            }
        }
        .foregroundStyle(ComposerPalette.ink)
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .composerSticker()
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

    var body: some View {
        VStack(spacing: 4) {
            Text(copy.askBody)
            Text(copy.permissionScope).fontWeight(.semibold)
        }
        .font(.caption)
        .foregroundStyle(.primary)
        .multilineTextAlignment(.center)
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
