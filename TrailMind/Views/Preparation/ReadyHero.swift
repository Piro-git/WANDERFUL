import SwiftUI

/// Buddy in the weather of the tour, already dressed for it.
struct ReadyHero: View {
    let line: String
    let landscape: Landscape
    var snows = false
    let look: BuddyLook?
    let pose: BuddyPose
    let cheer: Int
    let buddyHeight: CGFloat
    let top: CGFloat
    /// How far the white card reaches up into the picture.
    let overlap: CGFloat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var taps = 0

    var body: some View {
        VStack(spacing: 12) {
            SpeechBubble {
                Text(line)
                    .font(.wanderfulCardTitle)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            // Leaves room for Buddy and the tour below; the words are large already.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("ready.buddy")
            BuddyView(pose: pose, look: look, motion: .lively, cheer: cheer + taps)
                .frame(height: buddyHeight)
                .contentShape(.rect)
                .onTapGesture { taps += 1 }
        }
        .padding(.horizontal, 28)
        .padding(.top, top)
        .padding(.bottom, overlap - 4)
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { proxy in
                // The page can be pulled down; the sky goes on above it.
                ZStack {
                    LandscapeView(landscape: landscape, ground: proxy.size.height - overlap + 400)
                        .overlay { if landscape == .rain { FallingWeather(snows: snows) } }
                        .id(landscape)
                        .transition(.opacity)
                }
                .frame(height: proxy.size.height + 400)
                .offset(y: -400)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: landscape)
        .animation(.easeInOut(duration: 0.25), value: line)
    }
}

/// Rain or snow in front of the landscape. Stands still with Reduce Motion.
private struct FallingWeather: View {
    let snows: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: reduceMotion || !movesFreely)) { timeline in
            Canvas { context, size in
                let time = reduceMotion || !movesFreely ? 0 : timeline.date.timeIntervalSinceReferenceDate
                snows ? snow(context, size, time) : rain(context, size, time)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // The same 74 by 96 pattern as in the drawing, moving down and a little to the left.
    private func rain(_ context: GraphicsContext, _ size: CGSize, _ time: TimeInterval) {
        let phase = (time / 0.75).truncatingRemainder(dividingBy: 1)
        var drops = Path()
        for column in -1...Int(size.width / 74) + 2 {
            for row in -1...Int(size.height / 96) + 1 {
                let x = Double(column) * 74 - 26 * phase, y = Double(row) * 96 + 96 * phase
                for start in [CGPoint(x: 14, y: 8), CGPoint(x: 52, y: 40), CGPoint(x: 30, y: 70)] {
                    drops.move(to: CGPoint(x: x + start.x, y: y + start.y))
                    drops.addLine(to: CGPoint(x: x + start.x - 5, y: y + start.y + 18))
                }
            }
        }
        context.stroke(drops, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    private func snow(_ context: GraphicsContext, _ size: CGSize, _ time: TimeInterval) {
        let phase = (time / 5).truncatingRemainder(dividingBy: 1)
        for column in -1...Int(size.width / 74) + 1 {
            for row in -1...Int(size.height / 96) + 1 {
                for (index, start) in [CGPoint(x: 14, y: 8), CGPoint(x: 52, y: 40), CGPoint(x: 30, y: 70)].enumerated() {
                    let radius = 2.4 + Double(index) * 0.7
                    let sway = sin((phase + Double(index) / 3) * 2 * .pi) * 5
                    let center = CGPoint(x: Double(column) * 74 + start.x + sway, y: (Double(row) + phase) * 96 + start.y)
                    context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                                 with: .color(.white.opacity(0.85)))
                }
            }
        }
    }
}
