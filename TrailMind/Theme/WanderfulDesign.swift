import SwiftUI

/// Wanderful's own icon set: ink outlines with one flat fill from the scene
/// palette. Every icon has a filled variant for selected or decorative use and
/// a template outline for inactive states that follows the foreground style.
enum WanderfulIcon: String, CaseIterable, Sendable {
    case plan
    case saved
    case profile
    case hike
    case run
    case bike
    case loop
    case pointToPoint
    case clock
    case ascent
    case map
    case mic
    case shield
    case spark
    case calendar

    init(activity: ActivityType) {
        switch activity {
        case .hiking: self = .hike
        case .trailRunning: self = .run
        case .biking: self = .bike
        }
    }

    fileprivate var filledAssetName: String { "wf.icon.\(rawValue)" }
    fileprivate var outlineAssetName: String { "wf.icon.\(rawValue).outline" }
}

struct WanderfulIconImage: View {
    enum Style {
        case filled
        case outline
    }

    let icon: WanderfulIcon
    let style: Style
    @ScaledMetric private var size: CGFloat

    init(_ icon: WanderfulIcon, size: CGFloat = 24, style: Style = .filled, relativeTo textStyle: Font.TextStyle = .body) {
        self.icon = icon
        self.style = style
        _size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
    }

    var body: some View {
        Image(style == .filled ? icon.filledAssetName : icon.outlineAssetName)
            .resizable()
            .renderingMode(style == .filled ? .original : .template)
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// An icon on a cream disc, used where icons sit on the dark valley green so
/// the ink outline stays readable.
struct WanderfulIconDisc: View {
    @Environment(TrailTheme.self) private var theme
    let icon: WanderfulIcon
    var diameter: CGFloat = 34
    var iconSize: CGFloat = 20

    var body: some View {
        WanderfulIconImage(icon, size: iconSize)
            .frame(width: diameter, height: diameter)
            .background(theme.cream, in: Circle())
    }
}

/// Trail Buddy, the Wanderful guide. Decorative: it never carries information
/// that isn't also given in text.
struct WanderfulMascot: View {
    var body: some View {
        Image("wf.mascot")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

/// A rounded card with a small speech tail on top, so a card reads as the
/// mascot talking.
struct SpeechCardShape: Shape {
    var cornerRadius: CGFloat = 26
    /// Horizontal offset of the tail from the card's center.
    var tailOffset: CGFloat = 0
    var tailSize: CGFloat = 9

    func path(in rect: CGRect) -> Path {
        let radius = min(cornerRadius, rect.height / 2, rect.width / 2)
        let tailX = min(max(rect.midX + tailOffset, rect.minX + radius + tailSize), rect.maxX - radius - tailSize)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: tailX - tailSize, y: rect.minY))
        path.addLine(to: CGPoint(x: tailX, y: rect.minY - tailSize))
        path.addLine(to: CGPoint(x: tailX + tailSize, y: rect.minY))
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
            tangent2End: CGPoint(x: rect.maxX, y: rect.maxY),
            radius: radius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX, y: rect.maxY),
            radius: radius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX, y: rect.minY),
            radius: radius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.minY),
            tangent2End: CGPoint(x: rect.maxX, y: rect.minY),
            radius: radius
        )
        path.closeSubpath()
        return path
    }
}

/// Grouped rows on the valley green: a soft translucent panel without a hard outline.
struct ValleyGroupModifier: ViewModifier {
    @Environment(TrailTheme.self) private var theme

    func body(content: Content) -> some View {
        content
            .background(theme.onValleyGlass, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(.white.opacity(0.16), lineWidth: 1)
            }
    }
}

extension View {
    func valleyGroup() -> some View {
        modifier(ValleyGroupModifier())
    }
}

#if DEBUG
#Preview("Icon set") {
    let columns = Array(repeating: GridItem(.flexible()), count: 5)
    return LazyVGrid(columns: columns, spacing: 18) {
        ForEach(WanderfulIcon.allCases, id: \.self) { icon in
            VStack(spacing: 6) {
                WanderfulIconImage(icon, size: 28)
                WanderfulIconImage(icon, size: 28, style: .outline)
                    .foregroundStyle(.secondary)
                Text(icon.rawValue).font(.caption2)
            }
        }
    }
    .padding()
    .environment(TrailTheme())
}
#endif

/// Quiet, adaptive content cards for route facts and preparation.
struct WanderfulCardModifier: ViewModifier {
    @Environment(TrailTheme.self) private var theme
    func body(content: Content) -> some View {
        content.padding(20)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: theme.cardShadow, radius: 14, y: 5)
    }
}

extension View {
    func wanderfulCard() -> some View { modifier(WanderfulCardModifier()) }
}

/// Existing forms keep native pickers, toggles, sections and navigation while
/// sharing the same page, type and content colours as the route screens.
struct WanderfulFormModifier: ViewModifier {
    @Environment(TrailTheme.self) private var theme
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(theme.mint)
            .fontDesign(.rounded)
            .foregroundStyle(theme.ink)
            .tint(theme.meadowText)
            .environment(\.defaultMinListRowHeight, 52)
            .listSectionSpacing(20)
    }
}

extension View {
    func wanderfulForm() -> some View { modifier(WanderfulFormModifier()) }
}

/// Reuse the custom icon whenever one exists; retain SF Symbols for other
/// meanings, including weather and legal/provider attribution.
struct WanderfulSymbol: View {
    let symbol: String
    var size: CGFloat = 24
    private var icon: WanderfulIcon? {
        switch symbol {
        case "figure.hiking", "figure.walk", "shoeprints.fill": .hike
        case "figure.run": .run
        case "bicycle", "figure.outdoor.cycle": .bike
        case "arrow.triangle.2.circlepath", "arrow.trianglehead.2.clockwise.rotate.90": .loop
        case "ruler", "ruler.fill", "point.bottomleft.forward.to.point.topright.scurvepath": .pointToPoint
        case "clock", "clock.fill": .clock
        case "map", "map.fill": .map
        case "bookmark", "bookmark.fill": .saved
        case "person", "person.fill", "person.crop.circle": .profile
        case "sparkles": .spark
        case "calendar": .calendar
        case "mountain.2", "mountain.2.fill": .ascent
        case "shield.lefthalf.filled.badge.checkmark": .shield
        default: nil
        }
    }
    var body: some View {
        if let icon { WanderfulIconImage(icon, size: size).dynamicTypeSize(.large) }
        else { Image(systemName: symbol).dynamicTypeSize(.large).accessibilityHidden(true) }
    }
}
