import MapKit
import SwiftUI

extension Coordinate {
    var mapPoint: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

extension DynamicResearchCoordinate {
    var mapPoint: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

extension MKMapRect {
    /// Everything the routes touch, with some air around it.
    static func around(_ coordinates: [CLLocationCoordinate2D], margin: Double = 0.12) -> MKMapRect? {
        guard !coordinates.isEmpty else { return nil }
        let rect = coordinates.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1), size: .init(width: 0, height: 0))) }
        let side = max(rect.width, rect.height, 900)
        var wide = rect.insetBy(dx: -side * margin, dy: -side * margin)
        // The names stand below their markers, and below them the map names its source.
        if margin > 0 { wide.size.height += side * 0.07 }
        return wide
    }
}

/// A route line with a light edge, readable on every map colour.
struct RouteLine: MapContent {
    let points: [CLLocationCoordinate2D]
    let color: Color
    var width: CGFloat = 5.5
    var edge: Color = .white
    var dash: [CGFloat] = []

    var body: some MapContent {
        MapPolyline(coordinates: points)
            .stroke(edge, style: StrokeStyle(lineWidth: width + 3.5, lineCap: .round, lineJoin: .round))
        MapPolyline(coordinates: points)
            .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }
}

/// Buddy's head on a white disc: the start of the tour.
struct BuddyMapMarker: View {
    var look: BuddyLook?
    var size: CGFloat = 46

    var body: some View {
        BuddyAvatar(look: look, size: size, background: .white)
            .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
            .shadow(color: .black.opacity(0.22), radius: 5, y: 2)
    }
}

/// A stop on the way: its photo when there is one, otherwise its kind.
struct StopMapMarker: View {
    let category: String
    var photo: UIImage?
    var size: CGFloat = 38
    var tint: Color?
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        let ring = tint ?? theme.selection
        ZStack {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: size + 8, height: size + 8)
                    .clipShape(Circle())
                    .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                    .overlay { Circle().inset(by: -1.5).strokeBorder(ring, lineWidth: 2) }
            } else {
                Image(systemName: Self.symbol(category))
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(ring)
                    .frame(width: size, height: size)
                    .background(.white, in: Circle())
                    .overlay { Circle().strokeBorder(ring, lineWidth: 3) }
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
    }

    static func symbol(_ category: String) -> String {
        if let kind = WishKind(rawValue: category) { return RouteLocalizedCopy.symbol(kind) }
        return WaypointKind(rawValue: category)?.symbol ?? "mappin"
    }
}

/// Where one day of a tour ends and the next one starts.
struct NightMapMarker: View {
    var size: CGFloat = 34
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Image(systemName: "moon.stars.fill")
            .font(.system(size: size * 0.44, weight: .bold))
            .foregroundStyle(theme.onToken)
            .frame(width: size, height: size)
            .background(theme.token, in: Circle())
            .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
            .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
    }
}

/// Buddy runs once along the route that was just chosen, with a yellow trail behind.
struct BuddyRun: View {
    let points: [CGPoint]
    let onFinish: () -> Void
    @Environment(TrailTheme.self) private var theme
    @State private var progress: CGFloat = 0

    var body: some View {
        let track = Track(points)
        ZStack {
            track.path
                .trim(from: max(0, progress - 0.14), to: progress)
                .stroke(theme.sun, style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
            BuddyMapMarker(size: 42)
                .modifier(OnTrack(track: track, progress: progress))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeInOut(duration: 3.4), completionCriteria: .logicallyComplete) { progress = 1 } completion: { onFinish() }
        }
    }

    struct Track {
        let points: [CGPoint]
        private let lengths: [CGFloat]

        init(_ points: [CGPoint]) {
            self.points = points
            var total: CGFloat = 0
            var lengths: [CGFloat] = []
            for (index, point) in points.enumerated() {
                if index > 0 { total += hypot(point.x - points[index - 1].x, point.y - points[index - 1].y) }
                lengths.append(total)
            }
            self.lengths = lengths
        }

        var path: Path {
            Path { path in
                guard let first = points.first else { return }
                path.move(to: first)
                points.dropFirst().forEach { path.addLine(to: $0) }
            }
        }

        func point(at progress: CGFloat) -> CGPoint {
            guard let last = lengths.last, last > 0 else { return points.first ?? .zero }
            let goal = min(max(progress, 0), 1) * last
            let index = max(1, lengths.firstIndex { $0 >= goal } ?? points.count - 1)
            let step = lengths[index] - lengths[index - 1]
            let part = step > 0 ? (goal - lengths[index - 1]) / step : 0
            let from = points[index - 1], to = points[index]
            return CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part)
        }
    }

    private struct OnTrack: ViewModifier, Animatable {
        let track: Track
        var progress: CGFloat
        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func body(content: Content) -> some View {
            // Small steps while running.
            content.position(track.point(at: progress)).offset(y: -abs(sin(progress * 90)) * 5)
        }
    }
}

/// The silhouette of a route, for switching between shapes.
struct RouteShapeGlyph: View {
    let route: TrailRoute
    let color: Color
    var lineWidth: CGFloat = 3.5

    var body: some View {
        let points = RouteThumbnailService.shared.geometry(for: route).normalizedPoints
        GeometryReader { proxy in
            Path { path in
                for (index, point) in points.enumerated() {
                    index == 0 ? path.move(to: point.cgPoint(in: proxy.size)) : path.addLine(to: point.cgPoint(in: proxy.size))
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// Length, time and climb. With a baseline it also says what changed.
struct RouteNumbers: View {
    let route: TrailRoute
    var baseline: TrailRoute?
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let copy = RouteLocalizedCopy(route: route, language: languageController.language)
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        layout {
            number(copy.distance, copy.text("Length", "Länge"), change: distanceChange(copy))
            number(copy.duration, copy.text("Time", "Gehzeit"), change: timeChange(copy))
            number(copy.climb, copy.text("Climb", "Anstieg"), change: climbChange(copy), arrow: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route.measuredStats.\(route.id.uuidString)")
    }

    private func number(_ value: String, _ label: String, change: String?, arrow: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                Text(value).contentTransition(.numericText())
                if arrow { Image(systemName: "arrow.up").font(.footnote.weight(.heavy)) }
            }
            .font(.wanderfulFigure)
            .foregroundStyle(theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            Text(change ?? label)
                .font(.subheadline.weight(change == nil ? .regular : .semibold))
                .foregroundStyle(change == nil ? theme.inkSecondary : theme.meadowText)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue([value, change].compactMap(\.self).joined(separator: ", "))
    }

    private func signed(_ value: Double, _ text: (Double) -> String) -> String { (value < 0 ? "−" : "+") + text(abs(value)) }

    private func distanceChange(_ copy: RouteLocalizedCopy) -> String? {
        guard let baseline else { return nil }
        let kilometers = route.distanceKilometers - baseline.distanceKilometers
        guard abs(kilometers) >= 0.05 else { return copy.text("same", "gleich") }
        return signed(kilometers) { $0 < 0.95 ? "\(Int(($0 * 100).rounded()) * 10) m" : copy.distance($0) }
    }

    private func timeChange(_ copy: RouteLocalizedCopy) -> String? {
        guard let baseline else { return nil }
        let minutes = Double(route.durationMinutes - baseline.durationMinutes)
        guard minutes != 0 else { return copy.text("same", "gleich") }
        return signed(minutes) { $0 < 60 ? "\(Int($0)) " + copy.text("min", "Min.") : RouteDisplayFormat.duration(seconds: $0 * 60, language: languageController.language) }
    }

    private func climbChange(_ copy: RouteLocalizedCopy) -> String? {
        guard let baseline else { return nil }
        let meters = Double(route.elevationGainMeters - baseline.elevationGainMeters)
        guard meters != 0 else { return copy.text("same", "gleich") }
        return signed(meters) { "\(Int($0)) m" }
    }
}
