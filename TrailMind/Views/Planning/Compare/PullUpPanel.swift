import SwiftUI

/// How much of a panel over the map is in view.
enum PanelLevel: Int, CaseIterable {
    /// One line at the bottom. The map has the screen.
    case small
    /// The first part and the buttons.
    case middle
    /// Everything.
    case open

    /// Where the panel comes to rest after a pull. `heights` belong to small, middle and open;
    /// `travel` is how far the finger was going, upwards below zero.
    static func landing(from level: PanelLevel, heights: [CGFloat], travel: CGFloat) -> PanelLevel {
        guard heights.count == allCases.count else { return level }
        let goal = heights[level.rawValue] - travel
        let nearest = allCases.min { abs(heights[$0.rawValue] - goal) < abs(heights[$1.rawValue] - goal) } ?? level
        // A short flick counts as one step.
        guard nearest == level, abs(travel) > 60,
              let next = PanelLevel(rawValue: level.rawValue + (travel < 0 ? 1 : -1)), heights[next.rawValue] != heights[level.rawValue] else { return nearest }
        return next
    }
}

/// The white panel over a map. Pulling it down leaves one line and the whole map, pulling
/// it up shows the rest. In between its first part and its buttons are in view.
struct PullUpPanel<Compact: View, Summary: View, More: View, Actions: View>: View {
    @Binding var level: PanelLevel
    let openHeight: CGFloat
    /// Without a second part the panel only knows its line and its first part.
    var hasMore = true
    let toggleLabel: (_ level: PanelLevel) -> String
    var toggleIdentifier = "panel.toggle"
    var scrollIdentifier = "panel.scroll"
    /// The height the map behind has to leave free. An open panel covers the map anyway.
    var onRest: (CGFloat) -> Void = { _ in }
    @ViewBuilder var compact: Compact
    @ViewBuilder var summary: Summary
    @ViewBuilder var more: More
    @ViewBuilder var actions: Actions

    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var compactHeight: CGFloat = 0
    @State private var summaryHeight: CGFloat = 0
    @State private var frameHeight: CGFloat = 0
    @State private var pull: CGFloat = 0
    @State private var isAtTop = true
    @State private var scroll = ScrollPosition(edge: .top)

    private static var grabberHeight: CGFloat { 24 }

    /// The first part, as far as it fits.
    private var closed: CGFloat { min(summaryHeight, max(0, openHeight - frameHeight)) }
    private var heights: [CGFloat] {
        let middle = frameHeight + closed
        return [min(middle, Self.grabberHeight + compactHeight), middle, hasMore ? max(middle, openHeight) : middle]
    }
    private var height: CGFloat { min(heights[2], max(heights[0], heights[level.rawValue] - pull)) }
    /// 0 when only the line is in view, 1 from the first part on.
    private var share: CGFloat {
        let (small, middle) = (heights[0], heights[1])
        return middle > small ? min(1, max(0, (height - small) / (middle - small))) : 1
    }
    private var showsMore: Bool { hasMore && (level == .open || pull < 0) }
    private var canScroll: Bool { level == .open || (level == .middle && !hasMore && summaryHeight > closed + 1) }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Color.clear.frame(height: Self.grabberHeight)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        summary
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { summaryHeight = $0 }
                        if showsMore { more }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollPosition($scroll)
                .scrollDisabled(!canScroll)
                .scrollIndicators(canScroll ? .automatic : .hidden)
                .scrollBounceBehavior(.basedOnSize)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y <= 1 } action: { _, top in isAtTop = top }
                .frame(height: max(closed, height - frameHeight))
                .accessibilityIdentifier(scrollIdentifier)
                actions
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { frameHeight = $0 + Self.grabberHeight }
            }
            .fixedSize(horizontal: false, vertical: true)
            .opacity(min(1, max(0, (share - 0.1) / 0.4)))
            .allowsHitTesting(level != .small)
            .accessibilityHidden(level == .small)
            // Only measured here, so the panel knows how small it can get.
            compact
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { compactHeight = $0 }
                .hidden()
            if level == .small || share < 0.25 {
                compact
                    .padding(.top, Self.grabberHeight)
                    .opacity(max(0, 1 - share / 0.25))
                    .transition(.opacity)
            }
            grabber
        }
        .frame(height: height, alignment: .top)
        .background {
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .fill(theme.panel)
                .shadow(color: .black.opacity(0.16), radius: 20, y: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
        .gesture(pulling)
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: level)
        .onChange(of: level) { _, level in if level != .open { scroll.scrollTo(edge: .top) } }
        .onChange(of: heights[level == .small ? 0 : 1], initial: true) { _, height in onRest(height) }
    }

    private var grabber: some View {
        Button(action: toggle) {
            Capsule().fill(theme.tileLine)
                .frame(width: 38, height: 5)
                .frame(maxWidth: .infinity, minHeight: Self.grabberHeight)
                // Reaches 44 points into the panel, so the grabber is easy to hit.
                .contentShape(Rectangle().offset(y: 10).inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(toggleLabel(level))
        .accessibilityIdentifier(toggleIdentifier)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(to: PanelLevel(rawValue: level.rawValue + 1))
            case .decrement: move(to: PanelLevel(rawValue: level.rawValue - 1))
            @unknown default: break
            }
        }
    }

    private func toggle() {
        switch level {
        case .small, .open: move(to: .middle)
        case .middle: move(to: hasMore ? .open : .small)
        }
    }

    private func move(to goal: PanelLevel?) {
        guard let goal, hasMore || goal != .open else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { level = goal }
    }

    private var pulling: PanelPull {
        PanelPull { down in
            // Inside a page that scrolls, only its top edge pulls the panel down.
            canScroll ? down && isAtTop : true
        } onChange: { pull = $0 } onEnd: { travel in
            let goal = PanelLevel.landing(from: level, heights: heights, travel: travel)
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) {
                if hasMore || goal != .open { level = goal }
                pull = 0
            }
        }
    }
}

/// A pull up or down on the panel. As soon as it begins, a button under the finger lets go and a
/// page underneath stays where it is. SwiftUI's own drag would press the button at the end, because
/// the button travels with the finger.
private struct PanelPull: UIGestureRecognizerRepresentable {
    let follows: (_ down: Bool) -> Bool
    let onChange: (CGFloat) -> Void
    /// How far the finger was going, with its momentum. Zero when the pull was broken off.
    let onEnd: (_ travel: CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var follows: (Bool) -> Bool = { _ in true }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            // The speed can still be zero at the first touch that counts as moving.
            let way = pan.translation(in: pan.view?.window), move = way == .zero ? pan.velocity(in: pan.view?.window) : way
            return abs(move.y) > abs(move.x) && follows(move.y > 0)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        context.coordinator.follows = follows
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) { context.coordinator.follows = follows }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let window = recognizer.view?.window
        switch recognizer.state {
        case .began: recognizer.setTranslation(.zero, in: window)
        case .changed: onChange(recognizer.translation(in: window).y)
        case .ended: onEnd(recognizer.translation(in: window).y + recognizer.velocity(in: window).y * 0.2)
        case .cancelled, .failed: onEnd(0)
        default: break
        }
    }
}

/// What is left of a panel that was pulled down: the name and the numbers. A tap brings it back.
struct PanelLine: View {
    let title: String
    let detail: String
    let identifier: String
    let onTap: () -> Void
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(theme.ink)
                    Text(detail).font(.subheadline).monospacedDigit().foregroundStyle(theme.inkSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up").font(.footnote.weight(.bold)).foregroundStyle(theme.inkSecondary)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
