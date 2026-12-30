import SwiftUI

/// Somebody's Buddy head. Without a look it is the person's own Buddy.
struct OutingHead: Identifiable, Hashable {
    let id: UUID
    var look: BuddyLook?
}

extension Outing {
    /// The person first, then everybody else.
    var heads: [OutingHead] { [OutingHead(id: ownID)] + members.map { OutingHead(id: $0.id, look: $0.look) } }

    func heads(for tour: OutingTour) -> [OutingHead] { heads.filter { tour.votes.contains($0.id) } }
}

/// Who comes along, as overlapping Buddy heads.
struct BuddyHeads: View {
    let heads: [OutingHead]
    var size: CGFloat = 44
    var ring: Color?
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        HStack(spacing: -size * 0.32) {
            ForEach(heads.prefix(4)) { head in
                BuddyAvatar(look: head.look, size: size, background: theme.inset)
                    .padding(2.5)
                    .background(ring ?? theme.panel, in: Circle())
            }
            if heads.count > 4 {
                Text("+\(heads.count - 4)")
                    .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                    .foregroundStyle(theme.onToken)
                    .frame(width: size, height: size)
                    .background(theme.token, in: Circle())
                    .padding(2.5)
                    .background(ring ?? theme.panel, in: Circle())
            }
        }
        .accessibilityHidden(true)
    }
}

/// A small green button inside a card. The area to hit is larger than the pill.
struct OutingPillStyle: ButtonStyle {
    var isOn = false
    @Environment(TrailTheme.self) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(isOn ? .white : theme.onToken)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(isOn ? theme.selection : theme.token, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .animation(.snappy(duration: 0.18), value: isOn)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

/// The surface of a card that opens something. It darkens while pressed.
struct OutingCardSurface: ButtonStyle {
    var cornerRadius: CGFloat = 30
    @Environment(TrailTheme.self) private var theme

    func makeBody(configuration: Configuration) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(configuration.isPressed ? theme.token : theme.panel)
            .contentShape(.rect(cornerRadius: cornerRadius))
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// The tour on its map, small enough for a card.
struct OutingMapThumb: View {
    let route: TrailRoute?
    var size: CGFloat = 92
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Group {
            if let route {
                RouteMapSnapshotView(route: route, isThumbnail: true)
            } else {
                Image(systemName: "map")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(theme.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.inset)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.24, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// One outing in the list: map, date, name and who comes along.
struct OutingRow: View {
    let outing: Outing
    let route: TrailRoute?
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let words = OutingWords(language: languageController.language)
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            OutingMapThumb(route: route)
            VStack(alignment: .leading, spacing: 2) {
                Text(words.dates(of: outing))
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(theme.changeText)
                Text(outing.title)
                    .font(.wanderfulCardTitle)
                    .foregroundStyle(theme.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                HStack(spacing: 8) {
                    if outing.isTogether { BuddyHeads(heads: outing.heads, size: 26) }
                    Text(tours).font(.subheadline).foregroundStyle(theme.inkSecondary)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(theme.inkSecondary)
                    .padding(.trailing, 10)
            }
        }
        .padding(8)
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([outing.title, words.subtitle(of: outing), tours].joined(separator: ", "))
    }

    private var tours: String {
        let german = languageController.language == .german
        return switch outing.tours.count {
        case 0: german ? "Noch keine Tour" : "No tour yet"
        case 1: german ? "1 Tour" : "1 tour"
        default: german ? "\(outing.tours.count) Touren" : "\(outing.tours.count) tours"
        }
    }
}

/// Paper scraps for a tour that just joined an outing. Stays away with Reduce Motion.
struct ConfettiView: View {
    /// Every change throws a new handful.
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely
    @State private var start: Date?

    private static let length: TimeInterval = 2.6
    private static let colors: [Color] = [0xFFD66B, 0xD9673A, 0x8FD3EC, 0x7DBB6A, 0xBB9FD3, 0xFFFFFF].map { (value: UInt32) in
        Color(red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    private struct Scrap {
        let x: Double, delay: Double, drift: Double, spin: Double, size: CGSize, color: Color, speed: Double
    }

    private static let scraps: [Scrap] = {
        // The same handful every time keeps the picture calm and testable.
        var seed: UInt64 = 46
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(1 << 31)
        }
        return (0..<46).map { index in
            Scrap(x: next(), delay: next() * 0.5, drift: (next() - 0.5) * 90, spin: (next() - 0.5) * 14,
                  size: CGSize(width: 7 + next() * 5, height: 10 + next() * 6), color: colors[index % colors.count], speed: 0.8 + next() * 0.4)
        }
    }()

    var body: some View {
        ZStack {
            if let start {
                TimelineView(.animation) { timeline in
                    let time = timeline.date.timeIntervalSince(start)
                    Canvas { context, size in
                        for scrap in Self.scraps {
                            let progress = (time - scrap.delay) / (Self.length - scrap.delay) * scrap.speed
                            guard progress > 0, progress < 1.15 else { continue }
                            var piece = context
                            piece.opacity = min(1, max(0, (1.1 - progress) * 4))
                            piece.translateBy(x: scrap.x * size.width + sin(progress * 5 + scrap.x * 6) * scrap.drift * 0.4,
                                              y: -20 + (size.height * 0.92) * progress * (0.55 + 0.45 * progress))
                            piece.rotate(by: .radians(scrap.spin * progress))
                            piece.scaleBy(x: 1, y: cos(progress * 11 + scrap.drift))
                            piece.fill(Path(roundedRect: CGRect(x: -scrap.size.width / 2, y: -scrap.size.height / 2, width: scrap.size.width, height: scrap.size.height),
                                            cornerRadius: 2), with: .color(scrap.color))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: trigger) {
            guard trigger > 0, !reduceMotion, movesFreely else { return }
            start = .now
            try? await Task.sleep(for: .seconds(Self.length))
            start = nil
        }
    }
}

extension OutingThing {
    /// The drawing of a known thing.
    var item: WanderfulItemImage.Item? { kind.flatMap { WanderfulItemImage.Item(rawValue: $0.rawValue) } }
}

/// Under a full-bleed picture the bar stays clear. Once the page moves up below it, text blurs behind the buttons as usual.
private struct HeroEdge: ViewModifier {
    @State private var isAtTop = true

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y < 120 } action: { _, isAtTop in self.isAtTop = isAtTop }
            .scrollEdgeEffectHidden(isAtTop, for: .top)
    }
}

extension View {
    func clearsHeroEdge() -> some View { modifier(HeroEdge()) }
}
