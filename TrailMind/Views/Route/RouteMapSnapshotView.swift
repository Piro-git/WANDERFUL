import MapKit
import SwiftUI
import UIKit

/// Route card map page: the accepted route line drawn on a static Apple Maps snapshot, so
/// villages, roads and forest show where the route really goes. A snapshot keeps lists light
/// (no live map per card) and leaves swipes to the photo pager. While the snapshot renders,
/// or when it fails, the abstract route thumbnail stays in place.
struct RouteMapSnapshotView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    let route: TrailRoute
    /// Small cards show the line only, without numbered stops.
    var isThumbnail = false

    @State private var snapshot: UIImage?

    private var stops: [RouteMapStop] { isThumbnail ? [] : RouteMapStop.stops(on: route) }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let snapshot {
                    Image(uiImage: snapshot)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .transition(.opacity)
                } else {
                    RouteThumbnailView(route: route)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: snapshot != nil)
            .task(id: RouteMapSnapshotRequest.Key(
                routeID: route.id, width: Int(proxy.size.width), height: Int(proxy.size.height),
                isDark: colorScheme == .dark, stops: stops, isHighContrast: contrast == .increased
            )) {
                let geometry = RouteThumbnailService.shared.geometry(for: route)
                guard proxy.size.width >= 40, proxy.size.height >= 40, geometry.mapPoints.count >= 2 else { return }
                let traits = RouteMapSnapshotRequest.traits(isDark: colorScheme == .dark,
                                                            isHighContrast: contrast == .increased)
                let request = RouteMapSnapshotRequest(
                    routeID: route.id,
                    points: geometry.mapPoints.map {
                        CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                    },
                    isLoop: geometry.isLoop,
                    size: proxy.size,
                    scale: displayScale,
                    isDark: colorScheme == .dark,
                    lineColor: UIColor(theme.forest).resolvedColor(with: traits),
                    startColor: UIColor(theme.brandFill).resolvedColor(with: traits),
                    finishColor: UIColor(theme.warning).resolvedColor(with: traits),
                    stopColor: UIColor(theme.mapStop).resolvedColor(with: traits), stops: stops,
                    isHighContrast: contrast == .increased
                )
                let image = await RouteMapSnapshotRenderer.shared.image(for: request)
                if !Task.isCancelled { snapshot = image }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(route.routeType == .loop ? "Loop route on a map" : "Point-to-point route on a map")
        .accessibilityValue(RouteLocalizedCopy(route: route, language: languageController.language).accessibilitySummary)
    }
}

struct RouteMapSnapshotRequest {
    static func traits(isDark: Bool, isHighContrast: Bool) -> UITraitCollection {
        UITraitCollection {
            $0.userInterfaceStyle = isDark ? .dark : .light
            $0.accessibilityContrast = isHighContrast ? .high : .normal
        }
    }

    struct Key: Hashable {
        let routeID: UUID
        let width: Int
        let height: Int
        let isDark: Bool
        var stops: [RouteMapStop] = []
        var isHighContrast = false
    }

    let routeID: UUID
    let points: [CLLocationCoordinate2D]
    let isLoop: Bool
    let size: CGSize
    let scale: CGFloat
    let isDark: Bool
    let lineColor: UIColor
    let startColor: UIColor
    let finishColor: UIColor
    let stopColor: UIColor
    var stops: [RouteMapStop] = []

    var isHighContrast = false

    var key: Key { Key(routeID: routeID, width: Int(size.width), height: Int(size.height), isDark: isDark,
        stops: stops, isHighContrast: isHighContrast) }

    /// Frames the route with a margin and widens the shorter side to the card's aspect ratio,
    /// so the whole line stays visible after the snapshot fills the card.
    var region: MKCoordinateRegion {
        let latitudes = points.map(\.latitude) + stops.map { $0.coordinate.latitude }
        let longitudes = points.map(\.longitude) + stops.map { $0.coordinate.longitude }
        let minLat = latitudes.min() ?? 0, maxLat = latitudes.max() ?? 0
        let minLon = longitudes.min() ?? 0, maxLon = longitudes.max() ?? 0
        var center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2)
        let cosine = max(cos(center.latitude * .pi / 180), 0.01)
        var latitudeDelta = max((maxLat - minLat) * 1.35, 0.008)
        var longitudeDelta = max((maxLon - minLon) * 1.35, 0.008 / cosine)
        // Keep every numbered pin above the pager control, including the southmost stop.
        let reservedBottom = size.height < 140 ? 0 : min(56.0, size.height * 0.3)
        let visibleHeight = max(size.height - reservedBottom, 1)
        let aspect = size.width / visibleHeight
        if longitudeDelta * cosine / latitudeDelta < aspect {
            longitudeDelta = latitudeDelta * aspect / cosine
        } else {
            latitudeDelta = longitudeDelta * cosine / aspect
        }
        let visibleLatitudeDelta = latitudeDelta
        latitudeDelta *= size.height / visibleHeight
        center.latitude = max(-85, min(85, center.latitude - visibleLatitudeDelta * reservedBottom / visibleHeight / 2))
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: min(latitudeDelta, 170), longitudeDelta: min(longitudeDelta, 350))
        )
    }
}

/// Renders and caches card map snapshots one at a time, so a list of alternatives
/// does not start many map renders at once.
@MainActor
final class RouteMapSnapshotRenderer {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    static let shared = RouteMapSnapshotRenderer()

    private var cache: [RouteMapSnapshotRequest.Key: UIImage] = [:]
    private var order: [RouteMapSnapshotRequest.Key] = []
    private var queue: Task<Void, Never>?
    private let capacity = 24

    func image(for request: RouteMapSnapshotRequest) async -> UIImage? {
        if let cached = cache[request.key] { return cached }
        let previous = queue
        let task = Task { () -> UIImage? in
            await previous?.value
            if let cached = cache[request.key] { return cached }
            guard !Task.isCancelled, let image = await Self.render(request) else { return nil }
            store(image, for: request.key)
            return image
        }
        queue = Task { _ = await task.value }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func store(_ image: UIImage, for key: RouteMapSnapshotRequest.Key) {
        cache[key] = image
        order.append(key)
        while order.count > capacity { cache.removeValue(forKey: order.removeFirst()) }
    }

    private static func render(_ request: RouteMapSnapshotRequest) async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.region = request.region
        options.size = request.size
        options.scale = request.scale
        options.traitCollection = RouteMapSnapshotRequest.traits(isDark: request.isDark,
                                                                isHighContrast: request.isHighContrast)
        let configuration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        configuration.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = configuration

        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let points = request.points.map { snapshot.point(for: $0) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = request.scale
        return UIGraphicsImageRenderer(size: request.size, format: format).image { context in
            snapshot.image.draw(at: .zero)
            let cg = context.cgContext
            let path = UIBezierPath()
            path.move(to: points[0])
            for point in points.dropFirst() { path.addLine(to: point) }
            path.lineCapStyle = .round
            path.lineJoinStyle = .round

            cg.saveGState()
            UIColor.white.withAlphaComponent(0.9).setStroke()
            path.lineWidth = 7
            path.stroke()
            request.lineColor.setStroke()
            path.lineWidth = 4
            path.stroke()
            cg.restoreGState()

            let startPin = CGPoint(x: points[0].x, y: points[0].y + 12)
            let tether = UIBezierPath()
            tether.move(to: points[0]); tether.addLine(to: startPin)
            UIColor.white.setStroke(); tether.lineWidth = 4; tether.stroke()
            request.startColor.setStroke(); tether.lineWidth = 1.5; tether.stroke()
            drawMarker(at: points[0], fill: request.startColor, diameter: 4)
            drawMarker(at: startPin, fill: request.startColor, diameter: 10)
            if !request.isLoop, let finish = points.last {
                drawMarker(at: finish, fill: request.finishColor, diameter: 14)
            }
            for stop in request.stops {
                let point = snapshot.point(for: CLLocationCoordinate2D(latitude: stop.coordinate.latitude, longitude: stop.coordinate.longitude))
                drawMarker(at: point, fill: request.stopColor, diameter: 26)
                let label = "\(stop.number)" as NSString
                let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: UIColor.white]
                let size = label.size(withAttributes: attributes)
                label.draw(at: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), withAttributes: attributes)
            }
        }
    }

    private static func drawMarker(at point: CGPoint, fill: UIColor, diameter: CGFloat) {
        let rect = CGRect(x: point.x - diameter / 2, y: point.y - diameter / 2, width: diameter, height: diameter)
        let circle = UIBezierPath(ovalIn: rect)
        fill.setFill()
        circle.fill()
        UIColor.white.setStroke()
        circle.lineWidth = 2.5
        circle.stroke()
    }
}
