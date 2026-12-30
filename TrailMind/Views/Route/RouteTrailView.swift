import SwiftUI
import UIKit

/// "Unterwegs": the home scene's sand path winds through the stops and highlights in
/// their real order along the route. The path is a schematic of that order, not a map;
/// each card with a known place opens the real map there.
struct RouteTrailView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let route: TrailRoute
    let stations: [RouteDetailInsights.TrailStation]
    let copy: RouteLocalizedCopy
    let photoService: RouteCardStopPhotoService
    let onOpen: (RouteDetailInsights.TrailStation) -> Void
    @State private var photos: [String: RouteCardGalleryPhoto] = [:]
    @State private var photosRoute: TrailRoute?
    @State private var selectedPhoto: RouteCardGalleryPhoto?
    @State private var drawn: CGFloat = 0

    private var isLinear: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            endpoint(isStart: true)
            ForEach(Array(stations.enumerated()), id: \.element.id) { index, station in
                row(station, pinLeading: isLinear || index.isMultiple(of: 2))
            }
            endpoint(isStart: false)
            if !highlights.isEmpty { sourceNote }
        }
        .backgroundPreferenceValue(TrailPinAnchorKey.self) { anchors in
            GeometryReader { proxy in
                let points = anchors.map { proxy[$0] }
                let trail = TrailPathShape(points: points)
                ZStack {
                    trail.trim(from: 0, to: drawn)
                        .stroke(WanderfulSticker.ink, style: StrokeStyle(lineWidth: 13, lineCap: .round, lineJoin: .round))
                    trail.trim(from: 0, to: drawn)
                        .stroke(WanderfulSticker.sand, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                    trail.trim(from: 0, to: drawn)
                        .stroke(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 10]))
                }
            }
            .accessibilityHidden(true)
        }
        .onAppear { if reduceMotion { drawn = 1 } }
        .onScrollVisibilityChange(threshold: 0.15) { visible in
            guard visible, drawn < 1 else { return }
            if reduceMotion { drawn = 1 } else { withAnimation(.easeInOut(duration: 1.3)) { drawn = 1 } }
        }
        .task(id: route) { await loadPhotos() }
        .sheet(item: $selectedPhoto) { item in
            CommonsPhotoSourceView(photo: item.photo, placeName: item.placeName, isNearRoute: item.placeName == nil)
                .environment(\.dynamicTypeSize, dynamicTypeSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route.trail")
    }

    // MARK: Rows

    private func endpoint(isStart: Bool) -> some View {
        let title: String
        if isStart {
            title = route.location.isEmpty ? "Start" : "Start · " + route.location
        } else {
            title = route.routeType == .loop ? copy.text("Back at the start", "Zurück am Start") : copy.text("Finish", "Ziel")
        }
        let detail = isStart ? "km 0" : "km " + copy.number((route.distanceKilometers * 10).rounded() / 10)
        return HStack(spacing: 12) {
            pin(symbol: isStart ? "figure.hiking" : "flag.checkered", label: nil, fill: WanderfulSticker.sun)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(.subheadline, design: .rounded, weight: .heavy))
                Text(detail).font(.caption.weight(.bold)).opacity(0.8)
            }
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.leading, isLinear ? 4 : 20)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func row(_ station: RouteDetailInsights.TrailStation, pinLeading: Bool) -> some View {
        let pinColumn = VStack(spacing: 6) {
            pin(symbol: number(station) == nil ? symbol(station) : nil, label: number(station).map { "\($0)" }, fill: fill(station))
            if !isLinear, let km = kilometers(station) {
                Text("km " + short(km))
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(WanderfulSticker.ink)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(WanderfulSticker.sand, in: RoundedRectangle(cornerRadius: 6))
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
                    .fixedSize()
            }
        }
        .frame(width: isLinear ? 40 : 64)

        return HStack(spacing: 8) {
            if pinLeading {
                pinColumn
                card(station, tilt: isLinear ? 0 : 1.6, sourceEdge: isLinear ? .leading : .trailing)
            } else {
                card(station, tilt: -1.8, sourceEdge: .leading)
                pinColumn
            }
        }
        .padding(.leading, isLinear || !pinLeading ? 0 : 26)
        .padding(.trailing, isLinear || pinLeading ? 0 : 26)
        .padding(.vertical, 10)
    }

    private func pin(symbol: String?, label: String?, fill: Color) -> some View {
        ZStack {
            Circle().fill(WanderfulSticker.ink).offset(y: 2)
            Circle().fill(fill)
            Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 2)
            if let label {
                Text(label).font(.system(.subheadline, design: .rounded, weight: .heavy)).monospacedDigit()
            } else if let symbol {
                Image(systemName: symbol).font(.footnote.weight(.bold))
            }
        }
        .foregroundStyle(fill == WanderfulSticker.forest ? .white : WanderfulSticker.ink)
        .frame(width: 34, height: 34)
        .anchorPreference(key: TrailPinAnchorKey.self, value: .center) { [$0] }
        .accessibilityHidden(true)
    }

    // MARK: Polaroid

    /// The path crosses below each card, so the photo source stays at the card's outer edge.
    private func card(_ station: RouteDetailInsights.TrailStation, tilt: Double, sourceEdge: Alignment) -> some View {
        VStack(spacing: 2) {
            if opensMap(station) {
                Button { onOpen(station) } label: { polaroidContent(station).contentShape(.rect) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilityLabel(station))
                    .accessibilityHint(copy.text("Shows this on the route map", "Zeigt das auf der Routenkarte"))
                    .accessibilityIdentifier(identifier(station))
            } else {
                polaroidContent(station)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilityLabel(station))
            }
            if let item = photos[station.id] {
                Button { selectedPhoto = item } label: {
                    Label(copy.text("Photo source", "Fotoquelle"), systemImage: "info.circle")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: sourceEdge)
                .accessibilityLabel(copy.text("Photo source for ", "Fotoquelle für ") + title(station))
                .accessibilityIdentifier("route.stop.photoSource." + station.id)
            }
        }
        .frame(maxWidth: isLinear ? .infinity : 200, alignment: .leading)
        .rotationEffect(.degrees(tilt))
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func polaroidContent(_ station: RouteDetailInsights.TrailStation) -> some View {
        let photo = photos[station.id]
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: 86)
                .overlay {
                    if let photo {
                        Image(uiImage: photo.image).resizable().scaledToFill()
                    } else {
                        placeholder(for: station)
                    }
                }
                .clipped()
                .overlay(alignment: .bottomLeading) {
                    if let category = category(station) {
                        Label(category, systemImage: symbol(station))
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(WanderfulSticker.ink)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.white, in: Capsule())
                            .overlay { Capsule().strokeBorder(WanderfulSticker.ink, lineWidth: 1.3) }
                            .padding(7)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(title(station))
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .lineLimit(isLinear ? nil : 2)
                if isLinear, let km = kilometers(station) {
                    Text(copy.text("at km ", "bei km ") + short(km))
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(WanderfulSticker.inkSecondary)
                }
                if let detail = detail(station) {
                    Text(detail)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(WanderfulSticker.inkSecondary)
                }
                if let photo {
                    Text((photo.placeName == nil ? copy.text("Nearby · ", "In der Nähe · ") : "")
                         + "© \(photo.photo.author) · \(photo.photo.licence)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(WanderfulSticker.inkSecondary)
                        .lineLimit(isLinear ? nil : 1)
                }
            }
            .foregroundStyle(WanderfulSticker.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .wanderfulSticker(WanderfulSticker.cream, cornerRadius: 18)
    }

    @ViewBuilder
    private func placeholder(for station: RouteDetailInsights.TrailStation) -> some View {
        if case let .highlight(.stretch(stretch)) = station {
            TrailStretchSketch(kind: stretch.kind)
        } else {
            LinearGradient(colors: [WanderfulSticker.skyLight, WanderfulSticker.mint], startPoint: .top, endPoint: .bottom)
                .overlay {
                    Image(systemName: symbol(station))
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(WanderfulSticker.forest.opacity(0.55))
                        .offset(y: -6)
                }
        }
    }

    // MARK: Labels

    private func title(_ station: RouteDetailInsights.TrailStation) -> String {
        switch station {
        case let .stop(stop): stop.name
        case let .highlight(.place(place, _, _)): place.name
        case let .highlight(.stretch(stretch)):
            stretch.kind == .forest ? copy.text("Through the woods", "Durch den Wald") : copy.text("By the water", "Am Wasser entlang")
        }
    }

    /// How long a part is, and how far a place lies from the way. Stops are on the way.
    private func detail(_ station: RouteDetailInsights.TrailStation) -> String? {
        switch station {
        case .stop: return nil
        case let .highlight(.stretch(stretch)):
            let length = short((stretch.toMeters - stretch.fromMeters) / 1_000)
            return copy.text("\(length) km long", "\(length) km lang")
        case let .highlight(.place(_, _, offset)):
            // The mapped point of a place on the route is rarely exactly on its line.
            guard offset >= 40 else { return nil }
            let meters = Int((offset / 10).rounded()) * 10
            return copy.text("about \(meters) m off the way", "etwa \(meters) m neben dem Weg")
        }
    }

    private func number(_ station: RouteDetailInsights.TrailStation) -> Int? {
        if case let .stop(stop) = station { stop.number } else { nil }
    }

    private func kilometers(_ station: RouteDetailInsights.TrailStation) -> Double? {
        switch station {
        case let .stop(stop): stop.alongRouteKilometers
        case let .highlight(highlight): highlight.kilometers
        }
    }

    private func opensMap(_ station: RouteDetailInsights.TrailStation) -> Bool {
        if case let .stop(stop) = station { stop.opensMap } else { true }
    }

    private func short(_ kilometers: Double) -> String { copy.number((kilometers * 10).rounded() / 10) }

    private func identifier(_ station: RouteDetailInsights.TrailStation) -> String {
        switch station {
        case let .stop(stop): stop.number.map { "route.stop.open.\($0)" } ?? "route.stop.open"
        case let .highlight(highlight): "route.highlight." + highlight.id
        }
    }

    private func categoryCode(_ station: RouteDetailInsights.TrailStation) -> String? {
        switch station {
        case let .stop(stop): stop.category
        case let .highlight(.place(place, _, _)): place.category
        case .highlight(.stretch): nil
        }
    }

    private func category(_ station: RouteDetailInsights.TrailStation) -> String? {
        guard let category = categoryCode(station) else { return nil }
        if let kind = WishKind(rawValue: category) { return copy.wishKind(kind) }
        switch WaypointKind(rawValue: category) {
        case .water: return copy.text("Water", "Wasser")
        case .rest: return copy.text("Rest", "Rast")
        case .stay: return copy.text("Stay", "Unterkunft")
        default: return nil
        }
    }

    private func symbol(_ station: RouteDetailInsights.TrailStation) -> String {
        if case let .highlight(.stretch(stretch)) = station { return stretch.kind == .forest ? "tree.fill" : "water.waves" }
        guard let category = categoryCode(station) else { return "mappin.and.ellipse" }
        if let kind = WishKind(rawValue: category) { return RouteLocalizedCopy.symbol(kind) }
        return WaypointKind(rawValue: category)?.symbol ?? "mappin.and.ellipse"
    }

    /// Stops are green like their map numbers. Everything beside the way has a lighter pin.
    private func fill(_ station: RouteDetailInsights.TrailStation) -> Color {
        switch station {
        case .stop: WanderfulSticker.forest
        case let .highlight(.stretch(stretch)): stretch.kind == .forest ? WanderfulSticker.leaf : WanderfulSticker.mint
        case .highlight(.place): WanderfulSticker.cream
        }
    }

    private func accessibilityLabel(_ station: RouteDetailInsights.TrailStation) -> String {
        var parts: [String] = []
        if let number = number(station) { parts.append(copy.text("Stop \(number)", "Stopp \(number)")) }
        parts.append(title(station))
        if let category = category(station) { parts.append(category) }
        if let km = kilometers(station) { parts.append(copy.text("at km ", "bei km ") + short(km)) }
        if let detail = detail(station) { parts.append(detail) }
        if let photo = photos[station.id] {
            if photo.placeName == nil { parts.append(copy.text("photo taken nearby", "Foto aus der Nähe")) }
            parts.append("© \(photo.photo.author), \(photo.photo.licence)")
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Map data

    private var highlights: [RouteDetailInsights.TrailHighlight] {
        stations.compactMap { if case let .highlight(highlight) = $0 { highlight } else { nil } }
    }

    private var sourceNote: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(copy.text("Highlights from map data. Access and opening hours are not checked.",
                           "Highlights laut Kartendaten. Zugang und Öffnungszeiten sind nicht geprüft."))
                .fixedSize(horizontal: false, vertical: true)
            if let url = URL(string: "https://www.openstreetmap.org/copyright") {
                sourceLink("© OpenStreetMap contributors", url)
            }
            if highlights.contains(where: { if case let .place(place, _, _) = $0 { place.source.isGeoapify } else { false } }),
               let url = URL(string: "https://www.geoapify.com/") {
                sourceLink("Powered by Geoapify", url)
            }
        }
        .font(.footnote)
        .foregroundStyle(WanderfulSticker.inkSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .wanderfulSticker(WanderfulSticker.cream, cornerRadius: 18)
        .padding(.top, 10)
    }

    private func sourceLink(_ title: String, _ url: URL) -> some View {
        Link(destination: url) { Text(title).underline().multilineTextAlignment(.leading) }
            .frame(minHeight: 44)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Photos

    private func loadPhotos() async {
        if photosRoute != route {
            photos = [:]
            photosRoute = route
        }
        let stops = RouteCardPhotoEligibility.stops(on: route)
        let places = RouteCardPhotoEligibility.eligible(highlights.compactMap { if case let .place(place, _, _) = $0 { place } else { nil } })
        if !stops.isEmpty || !places.isEmpty {
            await photoService.loadGalleryUpdates(stops: stops + places, path: route.path, limit: max(6, stops.count + places.count),
                                                   includesNearby: false, order: .stopOrder) { loaded in
                guard !Task.isCancelled else { return }
                for item in loaded where item.placeName != nil && photos[item.photo.stopID] == nil {
                    photos[item.photo.stopID] = item
                }
            }
        }
        // Cards without their own photo may show one taken close by, e.g. a waterfall
        // seen from a viewpoint. Bounded to the first few cards shown.
        for station in stations.prefix(10) where photos[station.id] == nil {
            guard !Task.isCancelled else { return }
            let taken = Set(photos.values.map(\.photo.imageURL))
            let nearby: RouteCardGalleryPhoto? = switch station {
            case let .stop(stop):
                if let source = stops.first(where: { $0.id == stop.id }) { await photoService.nearbyPhoto(for: source, excluding: taken) } else { nil }
            case let .highlight(highlight):
                await photoService.nearbyPhoto(along: RouteDetailInsights.path(beside: highlight, on: route.path), excluding: taken)
            }
            if let nearby, !Task.isCancelled { photos[station.id] = nearby }
        }
    }
}

/// Stands in for a photo of a part in the woods or by the water.
private struct TrailStretchSketch: View {
    let kind: RouteStretch.Kind

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [WanderfulSticker.skyLight, WanderfulSticker.skyDeep], startPoint: .top, endPoint: .bottom)
                Circle().fill(WanderfulSticker.sun)
                    .overlay { Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
                    .frame(width: 18, height: 18)
                    .position(x: size.width * 0.84, y: 18)
                hill(size, top: 0.62, dip: 0.44).fill(kind == .forest ? WanderfulSticker.leaf : WanderfulSticker.valley)
                hill(size, top: 0.62, dip: 0.44).stroke(WanderfulSticker.ink, lineWidth: 1.5)
                if kind == .forest {
                    ForEach([(0.12, 0.62, 44.0), (0.3, 0.55, 54), (0.47, 0.6, 46), (0.64, 0.56, 56), (0.8, 0.64, 42), (0.94, 0.62, 48)], id: \.0) { x, y, height in
                        InkTree().frame(height: height).position(x: size.width * x, y: size.height * y)
                    }
                } else {
                    InkTree().frame(height: 38).position(x: size.width * 0.14, y: size.height * 0.42)
                    InkTree().frame(height: 30).position(x: size.width * 0.26, y: size.height * 0.44)
                    hill(size, top: 0.72, dip: 0.72).fill(WanderfulSticker.mint)
                    hill(size, top: 0.72, dip: 0.72).stroke(WanderfulSticker.ink, lineWidth: 1.5)
                    Path { path in
                        for (x, y) in [(0.16, 0.86), (0.5, 0.82), (0.78, 0.9)] {
                            path.move(to: CGPoint(x: size.width * x, y: size.height * y))
                            path.addQuadCurve(to: CGPoint(x: size.width * x + 12, y: size.height * y), control: CGPoint(x: size.width * x + 6, y: size.height * y - 5))
                            path.addQuadCurve(to: CGPoint(x: size.width * x + 24, y: size.height * y), control: CGPoint(x: size.width * x + 18, y: size.height * y + 5))
                        }
                    }
                    .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func hill(_ size: CGSize, top: CGFloat, dip: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -4, y: size.height * top))
            path.addQuadCurve(to: CGPoint(x: size.width + 4, y: size.height * top), control: CGPoint(x: size.width * 0.5, y: size.height * dip))
            path.addLine(to: CGPoint(x: size.width + 4, y: size.height + 4))
            path.addLine(to: CGPoint(x: -4, y: size.height + 4))
            path.closeSubpath()
        }
    }
}

private struct TrailPinAnchorKey: PreferenceKey {
    static let defaultValue: [Anchor<CGPoint>] = []
    static func reduce(value: inout [Anchor<CGPoint>], nextValue: () -> [Anchor<CGPoint>]) {
        value.append(contentsOf: nextValue())
    }
}

/// A smooth path through the pins, leaving and entering each one vertically.
private struct TrailPathShape: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (previous, next) in zip(points, points.dropFirst()) {
            let bend = (next.y - previous.y) * 0.55
            path.addCurve(to: next,
                          control1: CGPoint(x: previous.x, y: previous.y + bend),
                          control2: CGPoint(x: next.x, y: next.y - bend))
        }
        return path
    }
}
