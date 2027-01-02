import MapKit
import SwiftUI

/// The chosen route in green, as large as the free part of the map allows. Another proposal only
/// shows where it goes its own way, with its length; a tap on it chooses it.
struct RouteComparisonMap: View {
    let routes: [TrailRoute]
    @Binding var selectedID: UUID?
    let photos: [String: UIImage]
    /// The days of the chosen route. A moon stands where each one but the last ends.
    var stages: [HikingStage] = []
    /// Height the panel covers. When it changes, the routes are fitted into the free part again.
    var covered: CGFloat = 0

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(BuddyLookStore.self) private var buddyLook: BuddyLookStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely
    @State private var position: MapCameraPosition = .automatic
    @State private var asides: [Aside] = []
    @State private var run: Run?
    @State private var hasSettled = false
    @State private var fits = 0

    private struct Run: Equatable { let route: UUID; let points: [CGPoint] }
    /// The stretches another proposal does not share with the chosen one.
    private struct Aside: Identifiable {
        let id: UUID
        let length: String
        let parts: [[CLLocationCoordinate2D]]
        let label: CLLocationCoordinate2D?
    }

    private var selected: TrailRoute? { routes.first { $0.id == selectedID } ?? routes.first }

    var body: some View {
        MapReader { proxy in
            Map(position: $position, interactionModes: [.pan, .zoom]) {
                ForEach(asides) { aside in
                    ForEach(aside.parts.indices, id: \.self) { RouteLine(points: aside.parts[$0], color: Self.quietLine, width: 3.5, edge: .white.opacity(0.85)) }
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
                ForEach(asides) { aside in
                    if let label = aside.label {
                        Annotation("", coordinate: label, anchor: .center) {
                            Text(aside.length)
                                .font(.system(.footnote, design: .rounded, weight: .bold))
                                .foregroundStyle(Color(red: 0.25, green: 0.33, blue: 0.29))
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(.white, in: Capsule())
                                .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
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
            .overlay {
                if let run {
                    BuddyRun(points: run.points) { self.run = nil }.id(run.route)
                }
            }
        }
        .onAppear { compare(); fit() }
        .onChange(of: selected) { old, new in
            compare()
            withAnimation(reduceMotion ? nil : .smooth) { show(runs: old?.id != new?.id) }
        }
        .onChange(of: covered) {
            // A map the person has moved stays where they put it.
            guard !position.positionedByUser else { return }
            withAnimation(reduceMotion || !hasSettled ? nil : .smooth(duration: 0.4)) { show(runs: !hasSettled || run != nil) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Route map"))
        .accessibilityValue(selected.map { route in
            let copy = RouteLocalizedCopy(route: route, language: languageController.language)
            return copy.headline + ", " + copy.distance
        } ?? "")
        .accessibilityIdentifier("planning.map")
    }

    /// Moves to the chosen route. Buddy runs along it once the map stands still.
    private func show(runs: Bool) {
        run = nil
        hasSettled = !runs
        fit()
    }

    /// MapKit fits again only for a new position, so every fit differs by a hair from the last.
    private func fit() {
        fits += 1
        guard let selected, let rect = MKMapRect.around(line(selected), margin: 0.13 + Double(fits % 2) * 0.0005) else { return }
        position = .rect(rect)
    }

    private func compare() {
        guard let selected, let frame = MKMapRect.around(line(selected), margin: 0) else { return asides = [] }
        asides = routes.filter { $0.id != selected.id }.map { other in
            let parts = RouteGeometry.parts(of: other.path, awayFrom: selected.path, tolerance: 40)
                .filter { RouteGeometry.kilometers(to: $0.count - 1, on: $0) >= 0.2 }.map { $0.map(\.mapPoint) }
            // The label stands where its line can be seen beside the chosen route.
            let seen = parts.map { $0.filter { frame.contains(MKMapPoint($0)) } }.max { $0.count < $1.count } ?? []
            return Aside(id: other.id, length: RouteLocalizedCopy(route: other, language: languageController.language).distance,
                         parts: parts, label: seen.isEmpty ? nil : seen[seen.count / 2])
        }
    }

    private static let quietLine = Color(red: 0.45, green: 0.56, blue: 0.51)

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
        func reach(_ line: [CLLocationCoordinate2D]) -> CGFloat {
            line.lazy.compactMap { proxy.convert($0, to: .local) }.map { hypot($0.x - point.x, $0.y - point.y) }.min() ?? .infinity
        }
        let own = selected.map { reach(line($0)) } ?? .infinity
        let nearest = asides.map { ($0.id, reach($0.parts.flatMap(\.self))) }.min { $0.1 < $1.1 }
        if let nearest, nearest.1 < min(26, own) { selectedID = nearest.0 }
    }
}
