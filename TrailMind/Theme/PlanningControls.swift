import SwiftUI

// Shared controls of the planning screens. They work like system controls; the
// yellow main button and the tiles have a lower lip and give way when pressed.

/// A capsule with a visible lower edge that sinks while pressed.
struct LipButtonStyle: ButtonStyle {
    enum Kind { case main, quiet }
    var kind: Kind = .main
    var fillsWidth = true

    @Environment(TrailTheme.self) private var theme
    @Environment(\.isEnabled) private var isEnabled

    static let lip: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        let sinks = configuration.isPressed ? Self.lip - 1 : 0
        configuration.label
            .font(.wanderfulAction)
            .foregroundStyle(kind == .main ? theme.onSun : theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 56)
            .background {
                ZStack {
                    Capsule().fill(kind == .main ? theme.sun : theme.panel)
                    if kind == .quiet { Capsule().strokeBorder(theme.tileLine, lineWidth: 1.5) }
                }
            }
            .offset(y: sinks)
            .background { Capsule().fill(kind == .main ? theme.sunLip : theme.tileLine).offset(y: Self.lip) }
            .padding(.bottom, Self.lip)
            .contentShape(.capsule)
            .compositingGroup()
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

extension ButtonStyle where Self == LipButtonStyle {
    /// The one main action of a screen.
    static var sun: LipButtonStyle { LipButtonStyle(kind: .main) }
    static var quietLip: LipButtonStyle { LipButtonStyle(kind: .quiet) }
}

/// A tile that can be on or off, with the same lower edge.
struct LipTileStyle: ButtonStyle {
    var isOn = false
    var cornerRadius: CGFloat = 22

    @Environment(TrailTheme.self) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let line = isOn ? theme.tokenLine : theme.tileLine
        configuration.label
            .foregroundStyle(isOn ? theme.onToken : theme.ink)
            .background {
                shape.fill(isOn ? theme.token : theme.panel)
                shape.strokeBorder(line, lineWidth: 2)
            }
            .offset(y: configuration.isPressed ? 3 : 0)
            .background { shape.fill(line).offset(y: 4) }
            .padding(.bottom, 4)
            .contentShape(shape)
            .compositingGroup()
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
            .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// A press that only shrinks a little, for cards and chips.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A round tick that fills with green.
struct RoundCheck: View {
    let isOn: Bool
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 30

    var body: some View {
        ZStack {
            Circle().strokeBorder(theme.inkSecondary.opacity(0.45), lineWidth: 2)
            Circle().fill(theme.selection).scaleEffect(isOn ? 1 : 0.4).opacity(isOn ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(.white).opacity(isOn ? 1 : 0)
        }
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : .bouncy(duration: 0.3), value: isOn)
        .accessibilityHidden(true)
    }
}

/// The green round microphone button.
struct MicrophoneButton: View {
    let label: LocalizedStringKey
    var size: CGFloat = 56
    let action: () -> Void
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: "mic.fill")
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(theme.selection, in: Circle())
        }
        .buttonStyle(PressableStyle(scale: 0.92))
        .accessibilityLabel(label)
    }
}

/// A floating round control on Liquid Glass, for maps and landscapes.
struct FloatingIconButton: View {
    let symbol: String
    let label: LocalizedStringKey
    var identifier: String?
    let action: () -> Void
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(theme.ink)
                .frame(width: 48, height: 48)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier ?? "")
    }
}

/// Buddy talking: a white bubble with a small tail towards the figure.
struct SpeechBubble<Content: View>: View {
    /// Where the tail points, from 0 (leading) to 1 (trailing).
    var tail: CGFloat = 0.5
    var pointsUp = false
    @ViewBuilder var content: Content
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        content
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 15)
            .background {
                BubbleShape(tail: tail, pointsUp: pointsUp)
                    .fill(theme.panel)
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
            }
    }
}

struct BubbleShape: Shape {
    var tail: CGFloat = 0.5
    var pointsUp = false

    func path(in rect: CGRect) -> Path {
        let radius = min(28, rect.height / 2)
        let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        let x = min(max(rect.minX + rect.width * tail, rect.minX + radius + 14), rect.maxX - radius - 14)
        var tip = Path()
        tip.move(to: CGPoint(x: x - 14, y: -2))
        tip.addCurve(to: CGPoint(x: x, y: 14), control1: CGPoint(x: x - 6, y: 0), control2: CGPoint(x: x - 4, y: 14))
        tip.addCurve(to: CGPoint(x: x + 14, y: -2), control1: CGPoint(x: x + 4, y: 14), control2: CGPoint(x: x + 6, y: 0))
        tip.closeSubpath()
        let place = pointsUp
            ? CGAffineTransform(translationX: 0, y: rect.minY).scaledBy(x: 1, y: -1)
            : CGAffineTransform(translationX: 0, y: rect.maxY)
        return path.union(tip.applying(place))
    }
}

/// The landscapes behind Buddy. Each has its own evening version in dark mode.
enum Landscape: String {
    case morning, gold, rain
    fileprivate var asset: String { "wf.scene.\(rawValue)" }
}

/// A landscape scaled to the screen's width. `ground` is where Buddy's feet
/// belong, measured from the top; the meadow continues below it.
struct LandscapeView: View {
    let landscape: Landscape
    let ground: CGFloat
    var clouds = true

    private static let size = CGSize(width: 402, height: 874)
    private static let groundLine: CGFloat = 500

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let scale = width / Self.size.width
            let top = ground - Self.groundLine * scale
            ZStack(alignment: .top) {
                // Whatever the picture does not reach keeps its edge colours.
                VStack(spacing: 0) {
                    Color(skyTop).frame(height: max(0, top + 2))
                    Color(meadowBottom)
                }
                Image(landscape.asset)
                    .resizable()
                    .frame(width: width, height: Self.size.height * scale)
                    .offset(y: top)
                if clouds { DriftingClouds(ground: ground, scale: scale) }
            }
            .frame(width: width, height: proxy.size.height, alignment: .top)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    private var skyTop: UIColor {
        switch (landscape, colorScheme) {
        case (.morning, .dark): .init(red: 0.059, green: 0.165, blue: 0.235, alpha: 1)
        case (.morning, _): .init(red: 0.624, green: 0.863, blue: 0.953, alpha: 1)
        case (.gold, .dark): .init(red: 0.208, green: 0.161, blue: 0.290, alpha: 1)
        case (.gold, _): .init(red: 1, green: 0.773, blue: 0.561, alpha: 1)
        case (.rain, .dark): .init(red: 0.106, green: 0.176, blue: 0.220, alpha: 1)
        case (.rain, _): .init(red: 0.525, green: 0.663, blue: 0.729, alpha: 1)
        }
    }
    private var meadowBottom: UIColor {
        switch (landscape, colorScheme) {
        case (.morning, .dark): .init(red: 0.051, green: 0.165, blue: 0.118, alpha: 1)
        case (.morning, _): .init(red: 0.173, green: 0.451, blue: 0.314, alpha: 1)
        case (.gold, .dark): .init(red: 0.059, green: 0.176, blue: 0.125, alpha: 1)
        case (.gold, _): .init(red: 0.184, green: 0.451, blue: 0.314, alpha: 1)
        case (.rain, .dark): .init(red: 0.055, green: 0.153, blue: 0.110, alpha: 1)
        case (.rain, _): .init(red: 0.145, green: 0.373, blue: 0.278, alpha: 1)
        }
    }
}

private struct DriftingClouds: View {
    let ground: CGFloat
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely
    @State private var drifts = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            cloud(x: 262, y: 316, size: 1.05, opacity: 0.9, travel: 26)
            cloud(x: 118, y: 436, size: 0.62, opacity: 0.7, travel: -18)
            cloud(x: -30, y: 330, size: 0.8, opacity: 0.6, travel: 34)
        }
        .onAppear {
            guard !reduceMotion, movesFreely else { return }
            withAnimation(.easeInOut(duration: 24).repeatForever(autoreverses: true)) { drifts = true }
        }
    }

    private func cloud(x: CGFloat, y: CGFloat, size: CGFloat, opacity: Double, travel: CGFloat) -> some View {
        Image("wf.cloud")
            .resizable()
            .frame(width: 92 * size * scale, height: 46 * size * scale)
            .opacity(opacity)
            .offset(x: x * scale + (drifts ? travel : 0), y: ground - y * scale)
    }
}

/// A drawing from the planning set: wishes and things to pack.
struct WanderfulItemImage: View {
    nonisolated enum Item: String, CaseIterable, Sendable {
        case wood, water, view, quiet, coat, bottle, boot, aid, pot, power, sun, food, light, tent, map
        case repair, fire, shirt, sock, sleep, helmet, pack, star, foil, bag, mat, hut, cloud, sign, chat
    }
    let item: Item
    @ScaledMetric private var size: CGFloat

    init(_ item: Item, size: CGFloat = 42) {
        self.item = item
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        Image("wf.item.\(item.rawValue)")
            .resizable()
            .scaledToFit()
            .frame(width: min(size, 72), height: min(size, 72))
            .accessibilityHidden(true)
    }
}
