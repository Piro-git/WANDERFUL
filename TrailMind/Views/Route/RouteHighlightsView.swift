import SwiftUI

/// "Highlights am Weg": the long parts in the woods and by the water, and mapped
/// places beside the route, in walking order. Every row opens the map on that spot.
struct RouteHighlightsView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let highlights: [RouteDetailInsights.TrailHighlight]
    let copy: RouteLocalizedCopy
    let onOpen: (RouteDetailInsights.TrailHighlight) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ValleySectionTitle(title: copy.text("Highlights along the way", "Highlights am Weg"))
            VStack(spacing: 0) {
                ForEach(highlights) { highlight in
                    Button { onOpen(highlight) } label: { row(highlight) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(copy.text("Show on map", "Auf Karte anzeigen"))
                        .accessibilityIdentifier("route.highlight.\(highlight.id)")
                    Rectangle().fill(WanderfulSticker.ink.opacity(0.12)).frame(height: 1).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(copy.text("From map data. Access and opening hours are not checked.",
                                   "Laut Kartendaten. Zugang und Öffnungszeiten sind nicht geprüft."))
                        .fixedSize(horizontal: false, vertical: true)
                    sources
                }
                .font(.footnote)
                .foregroundStyle(WanderfulSticker.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 4)
            }
            .padding(.top, 4)
            .foregroundStyle(WanderfulSticker.ink)
            .wanderfulSticker(WanderfulSticker.cream)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route.highlights")
    }

    @ViewBuilder
    private var sources: some View {
        if let url = URL(string: "https://www.openstreetmap.org/copyright") {
            sourceLink("© OpenStreetMap contributors", url)
        }
        if usesGeoapify, let url = URL(string: "https://www.geoapify.com/") {
            sourceLink("Powered by Geoapify", url)
        }
    }

    private func sourceLink(_ title: String, _ url: URL) -> some View {
        Link(destination: url) { Text(title).underline().multilineTextAlignment(.leading) }
            .frame(minHeight: 44)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var usesGeoapify: Bool {
        highlights.contains { if case let .place(place, _, _) = $0 { place.source.isGeoapify } else { false } }
    }

    private func row(_ highlight: RouteDetailInsights.TrailHighlight) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Image(systemName: symbol(highlight))
                // The badge keeps its size; the text beside it carries the meaning.
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(WanderfulSticker.ink)
                .frame(width: 38, height: 38)
                .background(fill(highlight), in: Circle())
                .overlay { Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title(highlight)).font(.system(.body, design: .rounded, weight: .heavy))
                Text(detail(highlight)).font(.subheadline.weight(.semibold)).foregroundStyle(WanderfulSticker.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            if !large {
                Spacer(minLength: 8)
                Image(systemName: "map").font(.subheadline.weight(.semibold)).foregroundStyle(WanderfulSticker.inkSecondary).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    // MARK: Text

    private func title(_ highlight: RouteDetailInsights.TrailHighlight) -> String {
        switch highlight {
        case let .stretch(stretch):
            stretch.kind == .forest ? copy.text("Through the woods", "Durch den Wald")
                : copy.text("By the water", "Am Wasser entlang")
        case let .place(place, _, _): place.name
        }
    }

    private func detail(_ highlight: RouteDetailInsights.TrailHighlight) -> String {
        switch highlight {
        case let .stretch(stretch):
            let from = kilometers(stretch.fromMeters / 1_000), to = kilometers(stretch.toMeters / 1_000)
            let length = kilometers((stretch.toMeters - stretch.fromMeters) / 1_000)
            return copy.text("km \(from) to \(to) · \(length) km long", "km \(from) bis \(to) · \(length) km lang")
        case let .place(place, along, offset):
            var parts = [String]()
            if let kind = WishKind(rawValue: place.category) { parts.append(copy.wishKind(kind)) }
            parts.append("km " + kilometers(along))
            // The mapped point of a place on the route is rarely exactly on its line.
            if offset >= 40 {
                let meters = Int((offset / 10).rounded()) * 10
                parts.append(copy.text("about \(meters) m off the way", "etwa \(meters) m neben dem Weg"))
            }
            return parts.joined(separator: " · ")
        }
    }

    private func kilometers(_ value: Double) -> String { copy.number((value * 10).rounded() / 10) }

    private func symbol(_ highlight: RouteDetailInsights.TrailHighlight) -> String {
        switch highlight {
        case let .stretch(stretch): stretch.kind == .forest ? "tree.fill" : "water.waves"
        case let .place(place, _, _): WishKind(rawValue: place.category).map(RouteLocalizedCopy.symbol) ?? "mappin"
        }
    }

    private func fill(_ highlight: RouteDetailInsights.TrailHighlight) -> Color {
        switch highlight {
        case let .stretch(stretch): stretch.kind == .forest ? WanderfulSticker.leaf : WanderfulSticker.mint
        case .place: WanderfulSticker.sun
        }
    }
}
