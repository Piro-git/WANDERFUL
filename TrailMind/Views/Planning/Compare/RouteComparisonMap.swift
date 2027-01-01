import MapKit
import SwiftUI

/// All proposed routes on one map. The chosen one is green; a tap on another line chooses it.
struct RouteComparisonMap: View {
    let routes: [TrailRoute]
    @Binding var selectedID: UUID?
    let photos: [String: UIImage]
    /// The days of the chosen route. A moon stands where each one but the last ends.
    var stages: [HikingStage] = []
    /// Height the panel covers. When it changes, the routes are fitted into the free part again.
    var covered: CGFloat = 0

    @Environment(TrailTheme.self) private var theme
    @Environment(BuddyLookStore.self) private var buddyLook: BuddyLookStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely
    @State private var position: MapCameraPosition = .automatic
    @State private var run: Run?
    @State private var hasSettled = false
    @State private var fits = 0

    private struct Run: Equatable { let route: UUID; let points: [CGPoint] }

    private var selected: TrailRoute? { routes.first { $0.id == selectedID } ?? routes.first }

    var body: some View {
        MapReader { proxy in
            Map(position: $position, interactionModes: [.pan, .zoom]) {
                ForEach(routes.filter { $0.id != selected?.id }) { route in
                    RouteLine(points: line(route), color: Self.quietLine, width: 4.5)
                }
                if let selected {
                    let points = line(selected)
                    RouteLine(points: points, color: theme.selection)
                    // MapKit can measure a marker before the map has handed its environment down.
                    // Every marker therefore brings its own, or the app stops there.
                    ForEach(RouteMapStop.stops(on: selected)) { stop in
                        Annotation(stop.name, coordinate: stop.coordinate.mapPoint, anchor: .center) {
                            StopMapMarker(category: category(stop.id, in: selected), photo: photos[stop.id]).environment(theme)
                        }
                    }
                    ForEach(stages.dropLast().filter { selected.path.indices.contains($0.range.upperBound) }) { stage in
                        let end = selected.path[stage.range.upperBound]
                        Annotation(RouteLocalizedCopy.shortPlace(stage.town?.name) ?? "", coordinate: .init(latitude: end.latitude, longitude: end.longitude), anchor: .center) {
                            NightMapMarker(size: 30).environment(theme)
                        }
                    }
                    if selected.routeType != .loop, let end = points.last {
                        Annotation("", coordinate: end, anchor: .center) {
                            StopMapMarker(category: WaypointKind.finish.rawValue, tint: theme.selection).environment(theme)
                        }
                    }
                    if let start = points.first {
                        Annotation("", coordinate: start, anchor: .center) {
                            BuddyMapMarker().opacity(run == nil ? 1 : 0).environment(theme).environment(buddyLook)
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
            .onTapGesture { point in choose(at: point, proxy: proxy) }
            .onMapCameraChange(frequency: .onEnd) { _ in
                guard !hasSettled else { return }
                hasSettled = true
                startRun(proxy)
            }
            .onMapCameraChange(frequency: .continuous) { _ in if hasSettled, run != nil { run = nil } }
            .onChange(of: selectedID) { _, _ in startRun(proxy) }
            .overlay {
                if let run {
                    BuddyRun(points: run.points) { self.run = nil }.id(run.route)
                }
            }
        }
        .onAppear { fit(routes) }
        .onChange(of: routes) { _, routes in withAnimation(reduceMotion ? nil : .smooth) { fit(routes) } }
        .onChange(of: covered) {
            // A map the person has moved stays where they put it.
            guard !position.positionedByUser else { return }
            run = nil
            hasSettled = false
            fit(routes)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Route map"))
        .accessibilityIdentifier("planning.map")
    }

    /// MapKit fits again only for a new position, so every fit differs by a hair from the last.
    private func fit(_ routes: [TrailRoute]) {
        fits += 1
        guard let rect = MKMapRect.around(routes.flatMap(line), margin: 0.12 + Double(fits % 2) * 0.0005) else { return }
        position = .rect(rect)
    }

    private static let quietLine = Color(red: 0.56, green: 0.66, blue: 0.61)

    private func line(_ route: TrailRoute) -> [CLLocationCoordinate2D] {
        RouteThumbnailService.shared.geometry(for: route).mapPoints.map(\.mapPoint)
    }

    private func category(_ id: String, in route: TrailRoute) -> String {
        route.dynamicResearchStops.first { $0.id == id }?.category ?? ""
    }

    private func startRun(_ proxy: MapProxy) {
        run = nil
        guard movesFreely, !reduceMotion, hasSettled, let selected else { return }
        let all = line(selected)
        let stride = max(1, all.count / 160)
        let points = all.enumerated().filter { $0.offset % stride == 0 || $0.offset == all.count - 1 }
            .compactMap { proxy.convert($0.element, to: .local) }
        guard points.count > 8 else { return }
        run = Run(route: selected.id, points: points)
    }

    private func choose(at point: CGPoint, proxy: MapProxy) {
        var best: (id: UUID, distance: CGFloat)?
        for route in routes {
            for coordinate in line(route) {
                guard let place = proxy.convert(coordinate, to: .local) else { continue }
                let distance = hypot(place.x - point.x, place.y - point.y)
                if distance < best?.distance ?? 26 { best = (route.id, distance) }
            }
        }
        if let best, best.id != selected?.id { selectedID = best.id }
    }
}
