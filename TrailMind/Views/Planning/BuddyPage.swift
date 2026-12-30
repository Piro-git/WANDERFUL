import SwiftUI

/// Buddy says one thing, the panel below has the answer. For questions and for
/// moments when a plan didn't work out.
struct BuddyPage<Words: View, Content: View>: View {
    let pose: BuddyPose
    var landscape: Landscape = .morning
    var closeLabel: LocalizedStringKey = "Cancel"
    var closeIdentifier = PlanningAccessibilityID.cancel
    var onClose: (() -> Void)?
    @ViewBuilder var words: Words
    @ViewBuilder var content: Content

    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var cheer = 0

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    hero(safeTop: proxy.safeAreaInsets.top)
                    VStack(alignment: .leading, spacing: 18) {
                        // Very large text reads better as a heading than in a bubble.
                        if dynamicTypeSize.isAccessibilitySize { words.foregroundStyle(theme.ink) }
                        content
                    }
                        .padding(.horizontal, 20)
                        .padding(.top, 26)
                        .padding(.bottom, 28)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background {
                            UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous)
                                .fill(theme.panel)
                                .padding(.bottom, -1200)
                        }
                }
            }
            .ignoresSafeArea(edges: .top)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { theme.panel.ignoresSafeArea() }
        .overlay(alignment: .topLeading) {
            if let onClose {
                FloatingIconButton(symbol: "xmark", label: closeLabel, identifier: closeIdentifier, action: onClose)
                    .padding(.leading, 16)
                    .padding(.top, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func hero(safeTop: CGFloat) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return VStack(spacing: 2) {
            if !isLarge {
                SpeechBubble { words.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
                    .padding(.horizontal, 28)
            }
            BuddyView(pose: pose, motion: .lively, cheer: cheer)
                .frame(height: isLarge ? 110 : 178)
                .contentShape(.rect)
                .onTapGesture { cheer += 1 }
                .sensoryFeedback(.impact(weight: .light), trigger: cheer)
        }
        .padding(.top, safeTop + 66)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { proxy in
                LandscapeView(landscape: landscape, ground: proxy.size.height - 14)
                    .frame(height: proxy.size.height + 60)
            }
        }
    }
}

/// An answer with a check, for one choice out of a few.
struct AnswerRow: View {
    let title: Text
    var detail: Text?
    let symbol: String
    var isSelected: Bool?
    let action: () -> Void
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(theme.selection)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.system(.body, design: .rounded, weight: .semibold))
                    if let detail { detail.font(.subheadline).foregroundStyle(theme.inkSecondary) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isSelected == nil ? "chevron.right" : isSelected == true ? "checkmark.circle.fill" : "circle")
                    .font(isSelected == nil ? .footnote.weight(.bold) : .title3)
                    .foregroundStyle(isSelected == true ? theme.selection : theme.inkSecondary.opacity(0.7))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 60)
        }
        .buttonStyle(LipTileStyle(isOn: isSelected == true, cornerRadius: 20))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected == true ? .isSelected : [])
    }
}
