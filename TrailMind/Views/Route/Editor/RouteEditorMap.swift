import MapKit
import SwiftUI

/// The route while it is changed. Orange is new, dotted is what it replaced. Stops can
/// be dragged; holding the map sets a point of one's own.
struct RouteEditorMap: View {
    let model: RouteEditorModel
    let photos: [String: UIImage]
    @Binding var selection: String?
    /// Height the panel covers. When it changes, the route is fitted into the free part again.
    var covered: CGFloat = 0
    let onTouch: () -> Void

    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: MapCameraPosition = .automatic
    @State private var touch = MapTouch()
    /// MapKit fits again only for a new position, so every fit differs by a hair from the last.
    @State private var fits = 0

    static let space = "routeEditorMap"

    var body: some View {
        MapReader { proxy in
            Map(position: $position, interactionModes: [.pan, .zoom]) { content }
                .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
                .onMapCameraChange(frequency: .continuous) { context in touch.follow(context.rect) }
                .gesture(pulling(proxy))
                .onTapGesture { selection = nil; onTouch() }
                .overlay {
                    RouteEditorTouchAreas(model: model, touch: touch, proxy: proxy, markers: markers, offers: offers,
                                          selection: $selection, onTouch: onTouch)
                }
                .coordinateSpace(.named(Self.space))
        }
        .onAppear { position = Self.camera(for: model.route.path) }
        .onChange(of: model.index) { _, _ in showChange() }
        .onChange(of: covered) {
            // A map the person has moved stays where they put it.
            guard !position.positionedByUser else { return }
            fits += 1
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { position = Self.camera(for: model.route.path, margin: 0.12 + Double(fits % 2) * 0.0005) }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: touch.lifted)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Route map"))
        .accessibilityIdentifier("editor.map")
    }

    // MARK: Lines and markers

    @MapContentBuilder private var content: some MapContent {
        let step = model.step
        ForEach(step.replaced) { part in
            RouteLine(points: part.points.map(\.mapPoint), color: theme.changeText.opacity(0.85), width: 3.5, edge: .clear, dash: [0.1, 7.5])
        }
        RouteLine(points: step.route.path.map(\.mapPoint), color: theme.selection)
        ForEach(step.changed) { part in
            RouteLine(points: part.points.map(\.mapPoint), color: theme.change)
        }
        // The handles above the markers speak for them.
        ForEach(offers) { place in
            Annotation(place.name, coordinate: place.coordinate.mapPoint, anchor: .center) {
                OfferMarker(category: place.category, isSelected: selection == place.id).environment(theme).accessibilityHidden(true)
            }
            .annotationTitles(selection == place.id ? .automatic : .hidden)
        }
        ForEach(markers) { point in
            Annotation(point.kind == .stop || point.kind == .night ? point.name ?? "" : "", coordinate: point.coordinate.mapPoint, anchor: .center) {
                marker(point).opacity(touch.held == point.id ? 0.3 : 1).environment(theme).accessibilityHidden(true)
            }
        }
    }

    /// A loop shows one marker for start and finish.
    private var markers: [RouteEditPoint] { model.points.filter { $0.kind != .end || !model.isLoop } }
    private var offers: [DynamicResearchStop] {
        let taken = Set(model.points.map(\.id))
        return model.route.nearbyHighlights.filter { !taken.contains($0.id) }
    }

    private func isNew(_ point: RouteEditPoint) -> Bool { !model.steps[0].points.contains { $0.id == point.id } }

    @ViewBuilder private func marker(_ point: RouteEditPoint) -> some View {
        let isSelected = selection == point.id
        Group {
            switch point.kind {
            case .start: BuddyMapMarker()
            case .stop: StopMapMarker(category: point.category ?? "", photo: photos[point.id], tint: isNew(point) ? theme.change : nil)
            case .via: OwnPointMarker(tint: isNew(point) ? theme.change : theme.selection)
            case .night: NightMapMarker()
            case .end: StopMapMarker(category: WaypointKind.finish.rawValue, tint: theme.selection)
            }
        }
        .scaleEffect(isSelected ? 1.18 : 1)
        .animation(reduceMotion ? nil : .bouncy(duration: 0.3), value: isSelected)
    }

    // MARK: A new point

    /// Hold, then let go or keep pulling: a new point between its neighbours.
    private func pulling(_ proxy: MapProxy) -> MapHold {
        MapHold(space: Self.space) { phase, start, location in
            switch phase {
            case .began:
                guard touch.held == nil, !model.isWorking else { return }
                selection = nil
                onTouch()
                touch.location = location
                touch.lift(MapTouch.newPoint, from: proxy.place(at: start))
            case .moved:
                if touch.held == MapTouch.newPoint { touch.location = location }
            case .ended, .cancelled:
                guard touch.held == MapTouch.newPoint else { return }
                let origin = touch.origin
                touch.drop()
                // Without pulling, the point goes where the finger was.
                let stayed = hypot(location.x - start.x, location.y - start.y) < 10
                guard phase == .ended, let goal = proxy.place(at: stayed ? location : MapTouch.tip(of: location)) else { return }
                model.add(at: goal, grabbed: stayed ? nil : origin)
            }
        }
    }

    // MARK: Camera

    private static func camera(for path: [GeoPoint], margin: Double = 0.12) -> MapCameraPosition {
        MKMapRect.around(path.map(\.mapPoint), margin: margin).map(MapCameraPosition.rect) ?? .automatic
    }

    /// Follows a change only when part of it would be out of sight.
    private func showChange() {
        let parts = model.step.changed.flatMap(\.points)
        if let change = MKMapRect.around(parts.map(\.mapPoint), margin: 0), let visible = touch.visible, visible.contains(change) { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) { position = Self.camera(for: model.route.path) }
    }
}

/// A finger resting on the map. SwiftUI's own long press does not say where it is,
/// so the new point could only show up once the finger moved.
private struct MapHold: UIGestureRecognizerRepresentable {
    enum Phase { case began, moved, ended, cancelled }
    let space: String
    let onChange: (Phase, _ start: CGPoint, _ location: CGPoint) -> Void

    final class Coordinator { var start: CGPoint = .zero }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0.35
        hold.allowableMovement = 14
        return hold
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let location = context.converter.location(in: .named(space))
        switch recognizer.state {
        case .began:
            context.coordinator.start = location
            onChange(.began, location, location)
        case .changed: onChange(.moved, context.coordinator.start, location)
        case .ended: onChange(.ended, context.coordinator.start, location)
        case .cancelled, .failed: onChange(.cancelled, context.coordinator.start, location)
        default: break
        }
    }
}

/// What the finger holds and what the map shows. Kept apart from the map, so moving
/// either does not draw every line again.
@Observable
private final class MapTouch {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    static let newPoint = "new"
    /// A finger hides what it holds. The marker floats above it, and its own middle counts.
    static func tip(of location: CGPoint) -> CGPoint { CGPoint(x: location.x, y: location.y - 38) }

    /// The point that is being moved, or `newPoint`.
    private(set) var held: String?
    /// Where on the map a new point was pulled from.
    private(set) var origin: DynamicResearchCoordinate?
    var location: CGPoint = .zero
    private(set) var lifted = 0
    private(set) var visible: MKMapRect?

    func follow(_ rect: MKMapRect) { visible = rect }
    func lift(_ id: String, from origin: DynamicResearchCoordinate? = nil) {
        held = id
        self.origin = origin
        lifted += 1
    }
    func drop() { held = nil; origin = nil }
}

/// The map's own space is the one the fingers are measured in. MapKit has to be asked for it as
/// `.local`: with the name of the space it takes the safe area off twice, and every handle
/// and every new point lies as far off as the bar is high.
private extension MapProxy {
    func place(at point: CGPoint) -> DynamicResearchCoordinate? {
        convert(point, from: .local).map { .init(latitude: $0.latitude, longitude: $0.longitude) }
    }
    func spot(of place: DynamicResearchCoordinate) -> CGPoint? { convert(place.mapPoint, to: .local) }
}

/// Invisible handles above the markers. Map annotations cannot be dragged themselves.
private struct RouteEditorTouchAreas: View {
    let model: RouteEditorModel
    let touch: MapTouch
    let proxy: MapProxy
    let markers: [RouteEditPoint]
    let offers: [DynamicResearchStop]
    @Binding var selection: String?
    let onTouch: () -> Void

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController

    private var words: RouteEditorWords { RouteEditorWords(language: languageController.language) }

    var body: some View {
        // Reading what is visible lays the handles out again whenever the map moves.
        let visible = touch.visible
        ZStack {
            if visible != nil {
                ForEach(offers) { place in
                    if let spot = proxy.spot(of: place.coordinate) { handle(for: place).position(spot) }
                }
                ForEach(markers) { point in
                    if let spot = proxy.spot(of: point.coordinate) { handle(for: point).position(spot) }
                }
            }
            if let held = touch.held { floating(held) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(!model.isWorking)
    }

    private func handle(for place: DynamicResearchStop) -> some View {
        area(size: 44)
            .onTapGesture { choose(place.id) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(place.name)
            .accessibilityValue(words.text("close to the way", "nah am Weg"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { choose(place.id) }
            .accessibilityIdentifier("editor.offer.\(place.id)")
    }

    private func handle(for point: RouteEditPoint) -> some View {
        area(size: 52)
            .gesture(dragging(point))
            .onTapGesture { choose(point.id) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(words.pointName(point))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { choose(point.id) }
            .accessibilityIdentifier("editor.point.\(point.id)")
    }

    private func area(size: CGFloat) -> some View { Color.clear.frame(width: size, height: size).contentShape(.circle) }

    private func choose(_ id: String) {
        onTouch()
        selection = selection == id ? nil : id
    }

    private func dragging(_ point: RouteEditPoint) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(RouteEditorMap.space))
            .onChanged { value in
                if touch.held == nil {
                    selection = nil
                    onTouch()
                    touch.lift(point.id)
                }
                touch.location = value.location
            }
            .onEnded { value in
                touch.drop()
                guard let goal = proxy.place(at: MapTouch.tip(of: value.location)) else { return }
                model.move(point.id, to: goal)
            }
    }

    /// The marker above the finger, tied to its neighbours on the way.
    @ViewBuilder private func floating(_ held: String) -> some View {
        let tip = MapTouch.tip(of: touch.location)
        let ends = neighbours(of: held).compactMap { proxy.spot(of: $0) }
        Path { path in
            for end in ends { path.move(to: end); path.addLine(to: tip) }
        }
        .stroke(theme.change, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [1, 9]))
        .allowsHitTesting(false)
        Group {
            switch model.points.first(where: { $0.id == held })?.kind {
            case .start: BuddyMapMarker(size: 54)
            case .night: NightMapMarker(size: 44)
            default: OwnPointMarker(tint: theme.change, size: 38)
            }
        }
        .position(tip)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func neighbours(of held: String) -> [DynamicResearchCoordinate] {
        let points = model.points
        if held == MapTouch.newPoint {
            guard let origin = touch.origin else { return [] }
            let line = RouteEditDraft.index(of: origin, on: model.route.path)
            let next = points.indices.dropFirst().first { points[$0].lineIndex >= line } ?? points.count - 1
            return [points[next - 1].coordinate, points[next].coordinate]
        }
        guard let index = points.firstIndex(where: { $0.id == held }) else { return [] }
        if points[index].kind == .start, model.isLoop { return [points[1].coordinate, points[points.count - 2].coordinate] }
        return [index - 1, index + 1].filter(points.indices.contains).map { points[$0].coordinate }
    }
}

/// A point of one's own: a small ring, easy to tell from a stop with a name.
struct OwnPointMarker: View {
    let tint: Color
    var size: CGFloat = 24

    var body: some View {
        Circle().fill(.white)
            .overlay { Circle().strokeBorder(tint, lineWidth: size * 0.24) }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
    }
}

/// A place close to the way that can become a stop.
private struct OfferMarker: View {
    let category: String
    let isSelected: Bool
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Image(systemName: StopMapMarker.symbol(category))
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(theme.selection)
            .frame(width: 26, height: 26)
            .background(.white, in: Circle())
            .overlay(alignment: .topTrailing) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white, theme.selection)
                    .offset(x: 4, y: -4)
            }
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
            .scaleEffect(isSelected ? 1.3 : 1)
    }
}
