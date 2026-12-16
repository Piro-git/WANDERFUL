import MapKit
import SwiftUI

/// Camera stops for a flyover along a route. Pure geometry from the accepted route line,
/// so the 3D preview never shows anything the route itself does not contain.
nonisolated struct RouteFlyoverPlan: Equatable, Sendable {
    nonisolated struct Stop: Equatable, Sendable {
        let latitude: Double
        let longitude: Double
        /// Unwrapped degrees: consecutive stops never differ by more than 180°,
        /// so interpolating between them turns the short way round.
        let heading: Double
    }

    static let maximumStops = 12
    static let cameraPitch = 62.0

    let stops: [Stop]
    let cameraDistance: Double
    let secondsPerStop: Double

    init(stops: [Stop], cameraDistance: Double, secondsPerStop: Double) {
        self.stops = stops
        self.cameraDistance = cameraDistance
        self.secondsPerStop = secondsPerStop
    }

    /// Returns nil when the line is too short or invalid to fly along.
    init?(path: [GeoPoint]) {
        let points = path.map { LatLon(latitude: $0.latitude, longitude: $0.longitude) }.filter {
            $0.latitude.isFinite && $0.longitude.isFinite && abs($0.latitude) <= 90 && abs($0.longitude) <= 180
        }
        guard points.count >= 2 else { return nil }
        var lengths: [Double] = [0]
        for index in points.indices.dropFirst() {
            lengths.append(lengths[index - 1] + Self.distanceMeters(points[index - 1], points[index]))
        }
        guard let total = lengths.last, total >= 200 else { return nil }

        let count = min(Self.maximumStops, max(4, Int(total / 1_000) + 2))
        let samples = (0..<count).map { step in
            Self.point(along: points, lengths: lengths, at: total * Double(step) / Double(count - 1))
        }
        // Look a little ahead so the camera faces the direction of travel.
        var headings: [Double] = []
        for index in samples.indices {
            let bearing = index == samples.count - 1
                ? Self.bearing(samples[index - 1], samples[index])
                : Self.bearing(samples[index], samples[index + 1])
            if let previous = headings.last {
                var delta = (bearing - previous).truncatingRemainder(dividingBy: 360)
                if delta > 180 { delta -= 360 }
                if delta < -180 { delta += 360 }
                headings.append(previous + delta)
            } else {
                headings.append(bearing)
            }
        }
        stops = zip(samples, headings).map { Stop(latitude: $0.latitude, longitude: $0.longitude, heading: $1) }
        cameraDistance = min(3_000, max(1_500, total / 5))
        secondsPerStop = min(3.0, max(1.6, 26.0 / Double(count)))
    }

    var totalDuration: Double { secondsPerStop * Double(max(stops.count - 1, 1)) + 2.8 }

    private static func distanceMeters(_ a: LatLon, _ b: LatLon) -> Double {
        let rad = Double.pi / 180
        let x = pow(sin((b.latitude - a.latitude) * rad / 2), 2)
            + cos(a.latitude * rad) * cos(b.latitude * rad) * pow(sin((b.longitude - a.longitude) * rad / 2), 2)
        return 6_371_000 * 2 * atan2(sqrt(max(0, x)), sqrt(max(0, 1 - x)))
    }

    private static func bearing(_ a: LatLon, _ b: LatLon) -> Double {
        let rad = Double.pi / 180
        let y = sin((b.longitude - a.longitude) * rad) * cos(b.latitude * rad)
        let x = cos(a.latitude * rad) * sin(b.latitude * rad)
            - sin(a.latitude * rad) * cos(b.latitude * rad) * cos((b.longitude - a.longitude) * rad)
        let degrees = atan2(y, x) / rad
        return degrees < 0 ? degrees + 360 : degrees
    }

    private static func point(along points: [LatLon], lengths: [Double], at target: Double) -> LatLon {
        guard let upper = lengths.firstIndex(where: { $0 >= target }), upper > 0 else { return points[0] }
        let span = lengths[upper] - lengths[upper - 1]
        let fraction = span > 0 ? (target - lengths[upper - 1]) / span : 0
        let a = points[upper - 1], b = points[upper]
        return LatLon(
            latitude: a.latitude + (b.latitude - a.latitude) * fraction,
            longitude: a.longitude + (b.longitude - a.longitude) * fraction
        )
    }

    private struct LatLon {
        let latitude: Double
        let longitude: Double
    }
}

/// Full-screen satellite view of the route over real terrain, with an optional flyover.
struct RouteTerrainPreviewView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let route: TrailRoute

    @State private var position: MapCameraPosition
    @State private var isFlying = false
    @State private var flyoverTask: Task<Void, Never>?

    private let coordinates: [CLLocationCoordinate2D]
    private let flyover: RouteFlyoverPlan?
    private let isLoop: Bool
    private let overview: MapCameraPosition

    init(route: TrailRoute) {
        self.route = route
        let geometry = RouteThumbnailService.shared.geometry(for: route)
        coordinates = geometry.mapPoints.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        flyover = RouteFlyoverPlan(path: geometry.mapPoints)
        isLoop = geometry.isLoop
        // One-time seed: the camera then belongs to the user and the flyover.
        overview = Self.overviewPosition(for: geometry.bounds)
        _position = State(initialValue: overview)
    }

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                MapPolyline(coordinates: coordinates)
                    .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: coordinates)
                    .stroke(theme.brandFillBright, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                if let start = coordinates.first {
                    Marker("Start", systemImage: "figure.hiking", coordinate: start)
                        .tint(theme.brandFill)
                }
                if let end = coordinates.last, !isLoop {
                    Marker(AppLanguage(interfaceLocale: locale) == .german ? "Ziel" : "Finish", systemImage: "flag.checkered", coordinate: end)
                        .tint(theme.warning)
                }
            }
            .mapStyle(.imagery(elevation: .realistic))
            .mapControls {
                MapCompass()
                MapPitchToggle()
                MapScaleView()
            }
            .safeAreaInset(edge: .bottom) { controls }
            .navigationTitle("3D preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("route.terrain.done")
                }
            }
            .onDisappear { flyoverTask?.cancel() }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            if flyover != nil, !reduceMotion {
                Button {
                    startFlyover()
                } label: {
                    Label(isFlying ? LocalizedStringKey("Flying along the route…") : LocalizedStringKey("Fly along the route"),
                          systemImage: isFlying ? "airplane" : "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.brandFill)
                .disabled(isFlying)
                .accessibilityIdentifier("route.terrain.flyover")
            }
            Text("Satellite imagery and terrain from Apple Maps. Imagery may be out of date and does not show current trail conditions.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.regularMaterial)
    }

    /// Steps the camera from stop to stop, then settles back on the overview.
    /// Any earlier flight is cancelled, and leaving the screen ends it.
    private func startFlyover() {
        guard let flyover, !isFlying else { return }
        isFlying = true
        flyoverTask?.cancel()
        flyoverTask = Task {
            defer { isFlying = false }
            for (index, stop) in flyover.stops.enumerated() {
                let duration = index == 0 ? 1.2 : flyover.secondsPerStop
                withAnimation(.easeInOut(duration: duration)) {
                    position = .camera(MapCamera(
                        centerCoordinate: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude),
                        distance: flyover.cameraDistance, heading: stop.heading, pitch: RouteFlyoverPlan.cameraPitch
                    ))
                }
                do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            }
            withAnimation(.easeInOut(duration: 1.6)) { position = overview }
        }
    }

    /// Frames the whole route from a pitched camera.
    private static func overviewPosition(for bounds: RouteCoordinateBounds?) -> MapCameraPosition {
        let region = DefaultMapService.region(for: bounds)
        guard let bounds else {
            return .camera(MapCamera(centerCoordinate: region.center, distance: 8_000, heading: 0, pitch: 50))
        }
        let latitudeMeters = (bounds.maximumLatitude - bounds.minimumLatitude) * 111_000
        let longitudeMeters = (bounds.maximumLongitude - bounds.minimumLongitude) * 111_000
            * cos(region.center.latitude * .pi / 180)
        let extent = max(latitudeMeters, longitudeMeters, 600)
        return .camera(MapCamera(centerCoordinate: region.center, distance: extent * 5 + 800, heading: 0, pitch: 50))
    }
}
