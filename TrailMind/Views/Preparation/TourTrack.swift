import SwiftUI

/// The day as a bar with the tour on it. Drag it to another time, and the forecast, Buddy and
/// the packing list follow. The date sheet and VoiceOver's adjust gesture do the same.
struct TourTrack: View {
    let scale: TourTrackScale
    let start: Date
    let wet: [Date]
    let dark: Date?
    let look: BuddyLook?
    let label: String
    let value: String
    let onMove: (Date) -> Void
    let onSettle: (Date) -> Void

    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the tour was when the finger came down.
    @State private var origin: Date?
    /// Where it is now. The gesture may still hold an older `start` when the finger lifts.
    @State private var latest: Date?
    @State private var width: CGFloat = 1

    private static let height: CGFloat = 54
    private static let bar: CGFloat = 46

    private var end: Date { start.addingTimeInterval(scale.duration * 3_600) }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .leading) {
                Capsule().fill(theme.inset)
                night
                rain
                tour
            }
            .frame(height: Self.height)
            .clipShape(.capsule)
            .contentShape(.capsule)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(1, $0) }
            .gesture(HorizontalPan { translation in
                let origin = origin ?? start
                if self.origin == nil { self.origin = origin }
                let moved = scale.start(moving: origin, by: translation / width)
                latest = moved
                onMove(moved)
            } onEnd: {
                if let latest { onSettle(latest) }
                origin = nil
                latest = nil
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                let fraction = tap.location.x / width
                guard fraction < scale.fraction(start) || fraction > scale.fraction(end) else { return }
                onSettle(scale.start(at: fraction))
            })
            .sensoryFeedback(trigger: start) { _, _ in origin == nil ? nil : .selection }
            hours
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            let step = TourTrackScale.stepHours * 2 / (scale.upper - scale.lower)
            onSettle(scale.start(moving: start, by: direction == .increment ? step : -step))
        }
        .accessibilityIdentifier("ready.track")
    }

    private func area(from: Double, to: Double) -> (x: CGFloat, width: CGFloat) { (from * width, max(0, to - from) * width) }

    @ViewBuilder private var night: some View {
        if let dark {
            let area = area(from: scale.fraction(dark), to: 1)
            if area.width > 1 {
                Rectangle()
                    .fill(Color(red: 0.23, green: 0.27, blue: 0.45).opacity(colorScheme == .dark ? 0.6 : 0.24))
                    .overlay(alignment: .trailing) {
                        if area.width > 34 {
                            Image(systemName: "moon.stars.fill").font(.footnote).foregroundStyle(theme.inkSecondary).padding(.trailing, 12)
                        }
                    }
                    .frame(width: area.width)
                    .offset(x: area.x)
            }
        }
    }

    private var rain: some View {
        Canvas { context, size in
            for hour in wet {
                let from = scale.fraction(hour) * size.width, to = scale.fraction(hour.addingTimeInterval(3_600)) * size.width
                guard to - from > 0.5 else { continue }
                context.fill(Path(CGRect(x: from, y: 0, width: to - from + 0.5, height: size.height)), with: .color(theme.rainArea))
            }
            // Short slanted strokes, so rain never depends on the colour alone.
            for hour in wet {
                let from = scale.fraction(hour) * size.width, to = scale.fraction(hour.addingTimeInterval(3_600)) * size.width
                var x = (from / 18).rounded(.up) * 18
                while x < to {
                    for y in stride(from: 6.0, to: size.height, by: 18) {
                        var drop = Path()
                        drop.move(to: CGPoint(x: x + 3, y: y))
                        drop.addLine(to: CGPoint(x: x, y: y + 9))
                        context.stroke(drop, with: .color(theme.rainText.opacity(0.45)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    }
                    x += 18
                }
            }
        }
    }

    private var tour: some View {
        let area = area(from: scale.fraction(start), to: scale.fraction(end))
        let length = max(Self.bar + 6, area.width)
        return Capsule()
            .fill(theme.sun.opacity(0.88))
            .overlay(alignment: .leading) { BuddyAvatar(look: look, size: 40, background: .white).padding(.leading, 3) }
            .overlay(alignment: .trailing) {
                if length > 86 {
                    HStack(spacing: 5) {
                        ForEach(0..<2, id: \.self) { _ in Capsule().fill(theme.onSun).frame(width: 2.5, height: 13) }
                    }
                    .padding(.trailing, 15)
                }
            }
            .frame(width: length, height: Self.bar)
            .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
            .offset(x: min(area.x, width - length))
            .animation(reduceMotion ? nil : .snappy(duration: origin == nil ? 0.32 : 0.12), value: start)
    }

    private var hours: some View {
        ZStack(alignment: .topLeading) {
            ForEach(scale.labels) { label in
                Text("\(label.hour)")
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize()
                    .frame(width: 0)
                    .offset(x: scale.fraction(hours: Double(label.id)) * width)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// A sideways pan that leaves vertical swipes to the page behind it, and comes before the swipe back.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: onChange(pan.translation(in: pan.view).x)
        case .ended, .cancelled, .failed: onEnd()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}
