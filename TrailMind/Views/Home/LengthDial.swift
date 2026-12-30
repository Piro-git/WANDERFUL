import SwiftUI

/// A ruler that is pulled past a fixed mark. Works like the system's wheels: it keeps
/// moving, snaps to a value and ticks. The marked numbers can be tapped instead.
struct LengthDial: View {
    let values: [Int]
    @Binding var value: Int
    let isMajor: (Int) -> Bool
    let majorLabel: (Int) -> String
    var tickSpacing: CGFloat = 13

    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: Int?

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .bottom, spacing: 0) {
                    ForEach(values, id: \.self) { tick in
                        mark(tick).frame(width: tickSpacing).id(tick)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $position, anchor: .center)
            .contentMargins(.horizontal, max(0, (proxy.size.width - tickSpacing) / 2), for: .scrollContent)
            .overlay(alignment: .top) {
                Capsule().fill(theme.selection).frame(width: 5, height: 40).allowsHitTesting(false)
            }
        }
        .frame(height: 66)
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                   .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .onAppear { position = value }
        .onChange(of: position) { _, new in if let new, new != value { value = new } }
        .onChange(of: value) { _, new in
            guard new != position else { return }
            withAnimation(reduceMotion ? nil : .snappy) { position = new }
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    @ViewBuilder
    private func mark(_ tick: Int) -> some View {
        let major = isMajor(tick)
        VStack(spacing: 6) {
            Capsule()
                .fill(theme.inkSecondary.opacity(major ? 0.7 : 0.35))
                .frame(width: major ? 3 : 2, height: major ? 28 : 16)
                .frame(height: 40, alignment: .bottom)
            if major {
                Button { withAnimation(reduceMotion ? nil : .snappy) { position = tick } } label: {
                    Text(majorLabel(tick))
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize()
                        .frame(minWidth: 40, minHeight: 20)
                        .contentShape(.rect.inset(by: -10))
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(height: 20)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
