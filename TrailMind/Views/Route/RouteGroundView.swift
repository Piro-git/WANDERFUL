import SwiftUI

/// "Wege und Untergrund": what lies underfoot and which kind of way it is, as a
/// strip in walking order and a short list with kilometres and shares.
struct RouteGroundView: View {
    let characteristics: VerifiedRouteCharacteristics
    let copy: RouteLocalizedCopy

    var body: some View {
        if let ground = characteristics.ground {
            VStack(alignment: .leading, spacing: 12) {
                ValleySectionTitle(title: copy.text("Ways and ground", "Wege und Untergrund"))
                VStack(alignment: .leading, spacing: 18) {
                    RouteGroundStripView(title: copy.text("Ground", "Untergrund"), summary: ground, copy: copy) { $0.look(copy) }
                    if let ways = characteristics.ways {
                        Rectangle().fill(WanderfulSticker.ink.opacity(0.15)).frame(height: 1.5).accessibilityHidden(true)
                        RouteGroundStripView(title: copy.text("Ways", "Wege"), summary: ways, copy: copy) { $0.look(copy) }
                    }
                    Text(copy.text("As mapped in OpenStreetMap. Rain, leaves or repairs can change the ground.",
                                   "So in OpenStreetMap eingetragen. Regen, Laub oder Bauarbeiten können den Boden verändern."))
                        .font(.footnote)
                        .foregroundStyle(WanderfulSticker.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .foregroundStyle(WanderfulSticker.ink)
                .wanderfulSticker(WanderfulSticker.cream)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("route.ground")
        }
    }
}

/// Name, colour and symbol of one group. The colour never stands alone.
struct RouteGroundLook {
    let name: String
    let color: Color
    let symbol: String
    var symbolColor: Color = WanderfulSticker.ink
}

private struct RouteGroundStripView<Kind: Hashable & Sendable>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let summary: RouteGroundSummary<Kind>
    let copy: RouteLocalizedCopy
    let look: (Kind) -> RouteGroundLook

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 4) {
                strip
                if summary.isInWalkingOrder {
                    HStack {
                        Text("Start")
                        Spacer()
                        Text(copy.distance)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(WanderfulSticker.inkSecondary)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                ForEach(summary.rows, id: \.kind) { row($0) }
            }
        }
    }

    private var strip: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Canvas { context, size in
            guard summary.totalMeters > 0 else { return }
            var x = 0.0
            for part in summary.parts {
                let width = size.width * part.meters / summary.totalMeters
                // Overlap by a hair so no seam shows between two parts.
                context.fill(Path(CGRect(x: x, y: 0, width: width + 0.5, height: size.height)), with: .color(look(part.kind).color))
                x += width
            }
        }
        .frame(height: 26)
        .background(.white)
        .clipShape(shape)
        .overlay { shape.strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
    }

    private func row(_ part: RouteGroundSummary<Kind>.Part) -> some View {
        let look = look(part.kind)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        let distance = part.meters < 950
            ? "\(Int((part.meters / 10).rounded()) * 10) m"
            : copy.distance((part.meters / 100).rounded() / 10)
        let percent = summary.share(part) < 0.01 ? copy.text("under 1%", "unter 1\u{00A0}%")
            : "\(Int((summary.share(part) * 100).rounded()))" + copy.text("%", "\u{00A0}%")
        return HStack(spacing: 10) {
            Image(systemName: look.symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(look.symbolColor)
                .frame(width: 28, height: 28)
                .background(look.color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
            layout {
                Text(look.name)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(distance)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WanderfulSticker.inkSecondary)
                    Text(percent)
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .frame(minWidth: 48, alignment: .trailing)
                }
                .monospacedDigit()
                .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(look.name): \(distance), \(percent)")
    }
}

private extension RouteSurfaceKind {
    func look(_ copy: RouteLocalizedCopy) -> RouteGroundLook {
        switch self {
        case .natural: .init(name: copy.text("Natural ground", "Naturboden"), color: WanderfulSticker.leaf, symbol: "leaf.fill")
        case .gravel: .init(name: copy.text("Gravel", "Schotter und Kies"), color: WanderfulSticker.sand, symbol: "circle.hexagongrid.fill")
        case .unpaved: .init(name: copy.text("Unpaved, no details", "Unbefestigt, ohne Angabe"), color: WanderfulSticker.mint, symbol: "circle.dotted")
        case .rock: .init(name: copy.text("Rock", "Fels"), color: WanderfulSticker.skyDeep, symbol: "mountain.2.fill")
        case .wood: .init(name: copy.text("Wood", "Holzsteg"), color: WanderfulSticker.trunk, symbol: "rectangle.split.3x1", symbolColor: .white)
        case .paving: .init(name: copy.text("Paving stones", "Pflaster"), color: WanderfulSticker.ember, symbol: "square.grid.2x2.fill")
        case .asphalt: .init(name: copy.text("Asphalt and concrete", "Asphalt und Beton"), color: WanderfulSticker.inkSecondary, symbol: "road.lanes", symbolColor: .white)
        case .unknown: .init(name: copy.text("Not mapped", "Nicht eingetragen"), color: .white, symbol: "questionmark")
        }
    }
}

private extension RouteWayKind {
    func look(_ copy: RouteLocalizedCopy) -> RouteGroundLook {
        switch self {
        case .path: .init(name: copy.text("Path", "Pfad"), color: WanderfulSticker.leaf, symbol: "figure.hiking")
        case .track: .init(name: copy.text("Forest or field track", "Wald- und Feldweg"), color: WanderfulSticker.sand, symbol: "tree.fill")
        case .footway: .init(name: copy.text("Footway", "Fußweg"), color: WanderfulSticker.mint, symbol: "figure.walk")
        case .steps: .init(name: copy.text("Steps", "Treppe"), color: WanderfulSticker.ember, symbol: "stairs")
        case .cycleway: .init(name: copy.text("Cycleway", "Radweg"), color: WanderfulSticker.sun, symbol: "bicycle")
        case .street: .init(name: copy.text("Street", "Straße"), color: WanderfulSticker.inkSecondary, symbol: "road.lanes", symbolColor: .white)
        case .unknown: .init(name: copy.text("Not mapped", "Nicht eingetragen"), color: .white, symbol: "questionmark")
        }
    }
}
