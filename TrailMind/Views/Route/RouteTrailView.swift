import SwiftUI
import UIKit

/// "Unterwegs": the home scene's sand path winds through the stops in their real
/// order along the route. The path is a schematic of that order, not a map; each
/// sourced stop opens the real map focused on it.
struct RouteTrailView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let route: TrailRoute
    let stops: [RouteDetailInsights.TrailStop]
    let copy: RouteLocalizedCopy
    let photoService: RouteCardStopPhotoService
    let onOpenStop: (RouteDetailInsights.TrailStop) -> Void
    @State private var photos: [String: RouteCardGalleryPhoto] = [:]
    @State private var photosRoute: TrailRoute?
    @State private var selectedPhoto: RouteCardGalleryPhoto?
    @State private var drawn: CGFloat = 0

    private var isLinear: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            endpoint(isStart: true)
            ForEach(Array(stops.enumerated()), id: \.element.id) { index, stop in
                stopRow(stop, pinLeading: isLinear || index.isMultiple(of: 2))
            }
            endpoint(isStart: false)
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
            pin(symbol: isStart ? "figure.hiking" : "flag.checkered", label: nil, endpoint: true)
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

    private func stopRow(_ stop: RouteDetailInsights.TrailStop, pinLeading: Bool) -> some View {
        let pinColumn = VStack(spacing: 6) {
            pin(symbol: stop.number == nil ? symbol(for: stop) : nil, label: stop.number.map { "\($0)" }, endpoint: false)
            if !isLinear, let km = stop.alongRouteKilometers {
                Text("km " + copy.number((km * 10).rounded() / 10))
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
                card(stop, tilt: isLinear ? 0 : 1.6)
            } else {
                card(stop, tilt: -1.8)
                pinColumn
            }
        }
        .padding(.leading, isLinear || !pinLeading ? 0 : 26)
        .padding(.trailing, isLinear || pinLeading ? 0 : 26)
        .padding(.vertical, 10)
    }

    private func pin(symbol: String?, label: String?, endpoint: Bool) -> some View {
        ZStack {
            Circle().fill(WanderfulSticker.ink).offset(y: 2)
            Circle().fill(endpoint ? WanderfulSticker.sun : WanderfulSticker.forest)
            Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 2)
            if let label {
                Text(label).font(.system(.subheadline, design: .rounded, weight: .heavy)).monospacedDigit()
            } else if let symbol {
                Image(systemName: symbol).font(.footnote.weight(.bold))
            }
        }
        .foregroundStyle(endpoint ? WanderfulSticker.ink : .white)
        .frame(width: 34, height: 34)
        .anchorPreference(key: TrailPinAnchorKey.self, value: .center) { [$0] }
        .accessibilityHidden(true)
    }

    // MARK: Polaroid

    @ViewBuilder
    private func card(_ stop: RouteDetailInsights.TrailStop, tilt: Double) -> some View {
        VStack(spacing: 2) {
            if stop.opensMap {
                Button { onOpenStop(stop) } label: { polaroidContent(stop).contentShape(.rect) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilityLabel(stop))
                    .accessibilityHint(copy.text("Shows this stop on the route map", "Zeigt diesen Stopp auf der Routenkarte"))
                    .accessibilityIdentifier(stop.number.map { "route.stop.open.\($0)" } ?? "route.stop.open")
            } else {
                polaroidContent(stop)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilityLabel(stop))
            }
            if let item = photos[stop.id] {
                Button { selectedPhoto = item } label: {
                    Label(copy.text("Photo source", "Fotoquelle"), systemImage: "info.circle")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .accessibilityLabel(copy.text("Photo source for ", "Fotoquelle für ") + stop.name)
                .accessibilityIdentifier("route.stop.photoSource." + stop.id)
            }
        }
        .frame(maxWidth: isLinear ? .infinity : 200, alignment: .leading)
        .rotationEffect(.degrees(tilt))
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func polaroidContent(_ stop: RouteDetailInsights.TrailStop) -> some View {
        let photo = photos[stop.id]
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: stops.count > 6 ? 68 : 86)
                .overlay {
                    if let photo {
                        Image(uiImage: photo.image).resizable().scaledToFill()
                    } else {
                        placeholder(for: stop)
                    }
                }
                .clipped()
                .overlay(alignment: .bottomLeading) {
                    if let category = categoryLabel(for: stop) {
                        Label(category, systemImage: symbol(for: stop))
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
                Text(stop.name)
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .lineLimit(isLinear ? nil : 2)
                if isLinear, let km = stop.alongRouteKilometers {
                    Text(copy.text("at km ", "bei km ") + copy.number((km * 10).rounded() / 10))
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

    private func placeholder(for stop: RouteDetailInsights.TrailStop) -> some View {
        LinearGradient(colors: [WanderfulSticker.skyLight, WanderfulSticker.mint], startPoint: .top, endPoint: .bottom)
            .overlay {
                Image(systemName: symbol(for: stop))
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(WanderfulSticker.forest.opacity(0.55))
                    .offset(y: -6)
            }
    }

    // MARK: Labels

    private func categoryLabel(for stop: RouteDetailInsights.TrailStop) -> String? {
        guard let category = stop.category else { return nil }
        if let kind = WishKind(rawValue: category) { return copy.wishKind(kind) }
        switch WaypointKind(rawValue: category) {
        case .water: return copy.text("Water", "Wasser")
        case .rest: return copy.text("Rest", "Rast")
        case .stay: return copy.text("Stay", "Unterkunft")
        default: return nil
        }
    }

    private func symbol(for stop: RouteDetailInsights.TrailStop) -> String {
        guard let category = stop.category else { return "mappin.and.ellipse" }
        if let kind = WishKind(rawValue: category) { return RouteLocalizedCopy.symbol(kind) }
        return WaypointKind(rawValue: category)?.symbol ?? "mappin.and.ellipse"
    }

    private func accessibilityLabel(_ stop: RouteDetailInsights.TrailStop) -> String {
        var parts: [String] = []
        if let number = stop.number { parts.append(copy.text("Stop \(number)", "Stopp \(number)")) }
        parts.append(stop.name)
        if let category = categoryLabel(for: stop) { parts.append(category) }
        if let km = stop.alongRouteKilometers {
            parts.append(copy.text("at km ", "bei km ") + copy.number((km * 10).rounded() / 10))
        }
        if let photo = photos[stop.id] {
            if photo.placeName == nil { parts.append(copy.text("photo taken nearby", "Foto aus der Nähe")) }
            parts.append("© \(photo.photo.author), \(photo.photo.licence)")
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Photos

    private func loadPhotos() async {
        if photosRoute != route {
            photos = [:]
            photosRoute = route
        }
        let eligible = RouteCardPhotoEligibility.stops(on: route)
        guard !eligible.isEmpty else { return }
        await photoService.loadGalleryUpdates(stops: eligible, path: route.path,
                                               includesNearby: false, order: .stopOrder) { loaded in
            guard !Task.isCancelled else { return }
            for item in loaded where item.placeName != nil && photos[item.photo.stopID] == nil {
                photos[item.photo.stopID] = item
            }
        }
        // Stops without their own photo may show one taken close by, e.g. a waterfall
        // seen from a viewpoint. Bounded to the first few stops shown.
        for stop in eligible.prefix(8) where photos[stop.id] == nil {
            guard !Task.isCancelled else { return }
            let taken = Set(photos.values.map(\.photo.imageURL))
            if let nearby = await photoService.nearbyPhoto(for: stop, excluding: taken), !Task.isCancelled {
                photos[stop.id] = nearby
            }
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
