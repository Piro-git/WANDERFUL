import SwiftUI

/// The white panel over a map. Its first part and its buttons are always in view;
/// pulling it up shows the rest.
struct PullUpPanel<Summary: View, More: View, Actions: View>: View {
    @Binding var isOpen: Bool
    let openHeight: CGFloat
    let toggleLabel: (_ isOpen: Bool) -> String
    var toggleIdentifier = "panel.toggle"
    var scrollIdentifier = "panel.scroll"
    @ViewBuilder var summary: Summary
    @ViewBuilder var more: More
    @ViewBuilder var actions: Actions

    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var summaryHeight: CGFloat = 0
    @State private var frameHeight: CGFloat = 0
    @State private var pull: CGFloat = 0
    @State private var isAtTop = true
    @State private var scroll = ScrollPosition(edge: .top)

    private static var grabberHeight: CGFloat { 24 }

    private var closed: CGFloat { min(summaryHeight, max(0, openHeight - frameHeight)) }
    private var open: CGFloat { max(closed, openHeight - frameHeight) }
    private var height: CGFloat { min(open, max(closed, (isOpen ? open : closed) - pull)) }
    private var showsMore: Bool { isOpen || pull < 0 }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                Capsule().fill(theme.tileLine)
                    .frame(width: 38, height: 5)
                    .frame(maxWidth: .infinity, minHeight: Self.grabberHeight)
                    // Reaches 44 points into the panel, so the grabber is easy to hit.
                    .contentShape(Rectangle().offset(y: 10).inset(by: -10))
            }
            .buttonStyle(.plain)
            .zIndex(1)
            .accessibilityLabel(toggleLabel(isOpen))
            .accessibilityIdentifier(toggleIdentifier)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    summary
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { summaryHeight = $0 }
                    if showsMore { more }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollPosition($scroll)
            .scrollDisabled(!isOpen)
            .scrollIndicators(isOpen ? .automatic : .hidden)
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y <= 1 } action: { _, top in isAtTop = top }
            .frame(height: height)
            .accessibilityIdentifier(scrollIdentifier)
            actions
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { frameHeight = $0 + Self.grabberHeight }
        }
        .background {
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .fill(theme.panel)
                .shadow(color: .black.opacity(0.16), radius: 20, y: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
        .simultaneousGesture(pulling)
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: isOpen)
        .onChange(of: isOpen) { _, isOpen in if !isOpen { scroll.scrollTo(edge: .top) } }
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { isOpen.toggle() }
    }

    private var pulling: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                if isOpen {
                    // Inside the open panel the page scrolls; only its top edge pulls it down.
                    if isAtTop, value.translation.height > 0 { pull = value.translation.height }
                } else {
                    pull = min(0, value.translation.height)
                }
            }
            .onEnded { value in
                let goal = value.predictedEndTranslation.height
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) {
                    if isOpen, pull > 0, goal > 90 { isOpen = false }
                    if !isOpen, pull < 0, goal < -60 { isOpen = true }
                    pull = 0
                }
            }
    }
}
