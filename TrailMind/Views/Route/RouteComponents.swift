import MapKit
import SwiftUI

struct RouteComparisonAccessibilitySummary: Equatable {
    let label: String
    let hint: String

    init(route: TrailRoute, comparisonLabel: String?,
         researchPresentation: ResearchRoutePresentation? = nil, language: AppLanguage = .english) {
        let copy = RouteLocalizedCopy(route: route, language: language)
        hint = copy.text("Opens this route’s details.", "Öffnet die Routendetails.")
        var parts = [copy.title]
        if let comparison = RouteAlternativeQuality.displayLabel(candidate: comparisonLabel, for: route) {
            parts.append(copy.text("Comparison: ", "Vergleich: ") + copy.comparison(comparison))
        }
        parts.append(copy.text("\(copy.activity), \(copy.difficulty) physical effort estimate",
                               "\(copy.activity), geschätzte Anstrengung: \(copy.difficulty)"))
        parts.append(copy.text("\(copy.distance) distance, \(copy.climb) climb, \(copy.duration) time",
                               "\(copy.distance) Strecke, \(copy.climb) Aufstieg, \(copy.duration) Zeit"))
        if let outcome = route.dynamicRouteOutcome {
            if outcome.isPartial {
                parts.append(copy.text("Partial match; some preferences remain unresolved",
                                       "Teilweise passend; einige Wünsche bleiben offen"))
            } else if outcome.hasUnresolvedWishes {
                parts.append(copy.text("Some preferences remain unconfirmed", "Einige Wünsche sind noch nicht bestätigt"))
            }
        }
        if let limitation = researchPresentation?.limitations.first {
            // Research source wording retains its independent locale contract.
            parts.append(copy.text("Important limitation: ", "Wichtige Einschränkung: ") + limitation.title)
        } else {
            let quality = HikingRouteQualityEngine().presentation(for: route)
            if let limitation = quality.limitations.first {
                parts.append(copy.text("Important limitation: ", "Wichtige Einschränkung: ") + copy.evidence(limitation).title)
            } else if let fact = researchPresentation?.cardFacts.first {
                parts.append(copy.text("Verified evidence: ", "Bestätigtes Merkmal: ") + fact.title)
            } else if let fact = quality.verifiedCharacteristics.first {
                parts.append(copy.text("Verified evidence: ", "Bestätigtes Merkmal: ") + copy.evidence(fact).title)
            } else if let fit = quality.primaryFit {
                parts.append(copy.text("Measured fit: ", "Gemessene Passung: ") + copy.evidence(fit).title)
            } else {
                parts.append(copy.text("Important limitation: No additional mapped path evidence is available",
                                       "Wichtige Einschränkung: Keine zusätzlichen kartierten Wegmerkmale verfügbar"))
            }
        }
        label = parts.joined(separator: ". ")
    }
}

/// Saved routes use the same quiet summary as the results, with a static map.
struct RouteCard: View {
    let route: TrailRoute
    var comparisonLabel: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RouteMapSnapshotView(route: route)
                .frame(height: 230)
                .overlay(alignment: .topLeading) {
                    RouteComparisonBadge(route: route, candidate: comparisonLabel).padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            RouteCardSummary(route: route)
                .padding(.top, 16)
        }
    }
}

struct RouteCardSummary: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    let route: TrailRoute

    var body: some View {
        let copy = RouteLocalizedCopy(route: route, language: languageController.language)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(copy.title)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text([route.location, copy.routeType, copy.activity].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            RouteMeasuredStats(route: route)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// The same three facts on results and detail. Larger text reflows into rows.
struct RouteMeasuredStats: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute

    var body: some View {
        let copy = RouteLocalizedCopy(route: route, language: languageController.language)
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            stat(copy.distance, label: copy.text("Distance", "Strecke"), icon: .pointToPoint)
            stat(compactDuration, label: copy.text("Time", "Zeit"), icon: .clock)
            stat(copy.climb, label: copy.text("Ascent", "Aufstieg"), icon: .ascent)
        }
    }

    private var compactDuration: String {
        guard route.durationHours.isFinite, (0...8_760).contains(route.durationHours) else { return "—" }
        return Duration.seconds(route.durationHours * 3_600).formatted(.time(pattern: .hourMinute)) + " h"
    }

    private func stat(_ value: String, label: String, icon: WanderfulIcon) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                WanderfulIconImage(icon, size: 15, relativeTo: .caption)
                Text(label).font(.caption.weight(.semibold))
            }
            .foregroundStyle(theme.inkSecondary)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }
}

struct RouteComparisonBadge: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    let route: TrailRoute
    var candidate: String? = nil

    var body: some View {
        if let label = RouteAlternativeQuality.displayLabel(candidate: candidate, for: route) {
            let copy = RouteLocalizedCopy(route: route, language: languageController.language)
            Label(copy.comparison(label), systemImage: "checkmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(theme.meadowText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel(copy.text("Route comparison: ", "Routenvergleich: ") + copy.comparison(label))
        }
    }
}

enum RouteCardLayoutPolicy {
    static func usesExpandedLayout(for size: DynamicTypeSize) -> Bool { size.isAccessibilitySize }
}

/// Verified Commons images first, Apple Maps last. Source and paging are separate
/// controls from opening the route, including with VoiceOver and large text.
struct RouteCardPhotoPager: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let route: TrailRoute
    let gallery: [RouteCardGalleryPhoto]
    @Binding var page: Int?
    var comparisonLabel: String? = nil
    var sourceIdentifier: String = "route.card.photoSource"
    var onSource: ((RouteCardGalleryPhoto) -> Void)? = nil
    var height: CGFloat = 250
    var showsComparison = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize, showsComparison {
                RouteComparisonBadge(route: route, candidate: comparisonLabel)
                    .padding(16)
            }
            ZStack(alignment: .bottom) {
                if gallery.isEmpty {
                    RouteMapSnapshotView(route: route)
                        .frame(height: height)
                        .accessibilityHidden(true)
                } else {
                TabView(selection: Binding(get: { page ?? 0 }, set: { page = $0 })) {
                    ForEach(Array(gallery.enumerated()), id: \.element.id) { index, item in
                        Color.clear
                            .overlay { Image(uiImage: item.image).resizable().scaledToFill() }
                            .clipped()
                            .tag(index)
                    }
                    RouteMapSnapshotView(route: route)
                        .tag(gallery.count)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .id(gallery.map(\.id))
                .frame(height: height)
                .contentShape(.rect)
                .clipped()
                .accessibilityHidden(true)
                .accessibilityIdentifier("route.media.pages")
                }

                if let currentPhoto, !dynamicTypeSize.isAccessibilitySize {
                    photoCredit(currentPhoto)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.top, 40)
                        .padding(.bottom, gallery.isEmpty ? 16 : 54)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                        .allowsHitTesting(false)
                }
            }
            .frame(height: height)
            .contentShape(.rect)
            .clipped()
            .overlay(alignment: .topLeading) {
                if showsComparison, !dynamicTypeSize.isAccessibilitySize {
                    RouteComparisonBadge(route: route, candidate: comparisonLabel)
                        .padding(12)
                        .padding(.trailing, 60)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let currentPhoto, let onSource {
                    Button { onSource(currentPhoto) } label: {
                        Image(systemName: "info")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(theme.ink)
                            .frame(width: 44, height: 44)
                            .background(theme.surface, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(sourceLabel(currentPhoto))
                    .accessibilityIdentifier(sourceIdentifier)
                    .padding(12)
                }
            }
            .overlay(alignment: .bottom) {
                if !gallery.isEmpty { pageControl.padding(.bottom, 8) }
            }
            .overlay(alignment: .bottomTrailing) {
                if currentPhoto == nil, let legalURL = URL(string: "https://www.apple.com/legal/internet-services/maps/") {
                    Link("© Apple Maps", destination: legalURL)
                        .font(.caption2)
                        .foregroundStyle(theme.ink)
                        .padding(6)
                        .background(theme.surface, in: Capsule())
                        .padding(10)
                }
            }
            if let currentPhoto, dynamicTypeSize.isAccessibilitySize {
                photoCredit(currentPhoto)
                    .foregroundStyle(theme.ink)
                    .padding(16)
            }
        }
        .background(theme.surface)
    }

    private var currentPhoto: RouteCardGalleryPhoto? {
        let index = page ?? 0
        return gallery.indices.contains(index) ? gallery[index] : nil
    }

    private func photoCredit(_ item: RouteCardGalleryPhoto) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(caption(item)).font(.subheadline.weight(.bold))
            Text("© \(item.photo.author) · \(item.photo.licence)")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var pageControl: some View {
        HStack(spacing: 7) {
            ForEach(0...gallery.count, id: \.self) { index in
                if index == gallery.count {
                    Image(systemName: "map").font(.system(size: 12, weight: .bold))
                        .opacity(index == (page ?? 0) ? 1 : 0.5)
                } else {
                    Circle().frame(width: 6, height: 6)
                        .opacity(index == (page ?? 0) ? 1 : 0.5)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(.black.opacity(0.75), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isGerman ? "Routenfotos und Karte" : "Route photos and map")
        .accessibilityValue((currentPhoto.map(caption) ?? (isGerman ? "Routenkarte" : "Route map")) + ", \((page ?? 0) + 1)/\(gallery.count + 1)")
        .accessibilityAdjustableAction { direction in
            let current = page ?? 0
            switch direction {
            case .increment: page = min(current + 1, gallery.count)
            case .decrement: page = max(current - 1, 0)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("route.media.pageControl")
        .animation(reduceMotion ? nil : .snappy, value: page)
    }

    private var isGerman: Bool { languageController.language == .german }

    private func caption(_ item: RouteCardGalleryPhoto) -> String {
        item.placeName.map { (isGerman ? "Foto eines Routenstopps: " : "Photo of a route stop: ") + $0 }
            ?? (isGerman ? "Foto aus der Nähe der Route" : "Photo near the route")
    }

    private func sourceLabel(_ item: RouteCardGalleryPhoto) -> String {
        "\(caption(item)). © \(item.photo.author). \(item.photo.licence). " + (isGerman ? "Fotoquelle öffnen" : "Open photo source")
    }
}

struct RouteThumbnailView: View {
    @Environment(TrailTheme.self) private var theme
    let route: TrailRoute

    var body: some View {
        let geometry = RouteThumbnailService.shared.geometry(for: route)

        ZStack {
            thumbnailBackground

            ContourLines()
                .stroke(theme.forest.opacity(0.075), lineWidth: 1)

            if geometry.hasRenderableRoute {
                GeometryReader { proxy in
                    ZStack {
                        thumbnailPath(points: geometry.normalizedPoints, in: proxy.size)
                            .stroke(
                                theme.forest.opacity(0.16),
                                style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round)
                            )
                            .blur(radius: 0.5)

                        thumbnailPath(points: geometry.normalizedPoints, in: proxy.size)
                            .stroke(
                                theme.forest,
                                style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
                            )

                        markers(points: geometry.normalizedPoints, isLoop: geometry.isLoop, in: proxy.size)
                    }
                }
                .padding(18)
            } else {
                RouteThumbnailPlaceholder()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(route.routeType == .loop ? "Loop route preview" : "Point-to-point route preview")
        .accessibilityValue("\(route.distanceLabel), \(route.durationLabel), \(route.elevationLabel) climb")
    }

    private var thumbnailBackground: some View {
        LinearGradient(
            colors: [
                theme.sand.opacity(0.78),
                theme.mossSoft.opacity(0.58),
                theme.warmWhite.opacity(0.85)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func thumbnailPath(points: [NormalizedRoutePoint], in size: CGSize) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first.cgPoint(in: size))
        for point in points.dropFirst() {
            path.addLine(to: point.cgPoint(in: size))
        }
        return path
    }

    @ViewBuilder
    private func markers(points: [NormalizedRoutePoint], isLoop: Bool, in size: CGSize) -> some View {
        if let start = points.first {
            let startPoint = start.cgPoint(in: size)
            ZStack {
                Circle()
                    .fill(theme.sand)
                    .stroke(theme.forest, lineWidth: 3)
                    .frame(width: isLoop ? 18 : 14, height: isLoop ? 18 : 14)
                if isLoop {
                    Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(theme.forest)
                }
            }
            .position(startPoint)
        }

        if !isLoop, let end = points.last {
            Circle()
                .fill(theme.brandFill)
                .frame(width: 14, height: 14)
                .overlay {
                    Circle()
                        .stroke(theme.onBrandPrimary.opacity(0.85), lineWidth: 2)
                }
                .position(end.cgPoint(in: size))
        }
    }
}

private struct RouteThumbnailPlaceholder: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Path { path in
                path.move(to: CGPoint(x: size.width * 0.14, y: size.height * 0.68))
                path.addCurve(
                    to: CGPoint(x: size.width * 0.86, y: size.height * 0.36),
                    control1: CGPoint(x: size.width * 0.34, y: size.height * 0.22),
                    control2: CGPoint(x: size.width * 0.58, y: size.height * 0.86)
                )
            }
            .stroke(theme.forest.opacity(0.7), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        .padding(18)
        .overlay {
            Label("Preview pending", systemImage: "map")
                .font(.caption.weight(.bold))
                .foregroundStyle(theme.forest.opacity(0.8))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(theme.surface.opacity(0.78), in: Capsule())
        }
    }
}

struct MiniRouteGlyph: View {
    @Environment(TrailTheme.self) private var theme
    let route: TrailRoute

    var body: some View {
        RouteThumbnailView(route: route)
    }
}

struct MapPreviewView: View {
    @Environment(TrailTheme.self) private var theme
    let route: TrailRoute

    @ViewBuilder
    var body: some View {
        let displayGeometry = RouteThumbnailService.shared.geometry(for: route)
        let coordinates = displayGeometry.mapPoints.map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        }

        if coordinates.count >= 2 {
            Map(
                initialPosition: .region(DefaultMapService.region(for: displayGeometry.bounds)),
                interactionModes: [.pan, .zoom]
            ) {
                MapPolyline(coordinates: coordinates)
                    .stroke(theme.forest, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))

                if let start = coordinates.first {
                    Marker("Start", systemImage: "figure.hiking", coordinate: start)
                        .tint(theme.brandFill)
                }

                if let end = coordinates.last {
                    Marker("Finish", systemImage: "flag.checkered", coordinate: end)
                        .tint(theme.warning)
                }

                ForEach(route.waypoints.filter { $0.kind == .viewpoint || $0.kind == .stay }) { waypoint in
                    Annotation(waypoint.name, coordinate: coordinate(for: waypoint), anchor: .bottom) {
                        Image(systemName: waypoint.kind.symbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(theme.onBrandPrimary)
                            .padding(8)
                            .background(theme.brandFillBright, in: Circle())
                            .shadow(radius: 5, y: 3)
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
            .overlay(alignment: .topTrailing) {
                Text("PREVIEW")
                    .font(.caption2.weight(.bold))
                    .tracking(1)
                    .foregroundStyle(theme.forest)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.regularMaterial, in: Capsule())
                    .padding(14)
            }
        } else {
            ZStack {
                LinearGradient(
                    colors: [theme.sand.opacity(0.76), theme.mossSoft.opacity(0.58)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ContourLines()
                    .stroke(theme.forest.opacity(0.1), lineWidth: 1)
                Label("Route preview unavailable", systemImage: "map")
                    .font(.headline)
                    .foregroundStyle(theme.forest)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.regularMaterial, in: Capsule())
            }
        }
    }

    private func coordinate(for waypoint: Waypoint) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: waypoint.coordinate.latitude, longitude: waypoint.coordinate.longitude)
    }
}

struct ElevationProfileView: View {
    @Environment(TrailTheme.self) private var theme
    let route: TrailRoute

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: "Elevation")
                Spacer()
                Text("↑ \(route.elevationLabel)" + (route.elevationLossMeters.map { " · ↓ \($0.formatted()) m" } ?? ""))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.forest)
            }

            ChartShape(values: route.elevationProfile)
                .fill(
                    LinearGradient(
                        colors: [theme.moss.opacity(0.58), theme.moss.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    ChartLine(values: route.elevationProfile)
                        .stroke(theme.forestBright, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                .frame(height: 120)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Elevation profile")
                .accessibilityValue(elevationAccessibilityValue)

            HStack {
                Text("Start")
                Spacer()
                Text(route.distanceLabel)
            }
            .font(.caption)
            .foregroundStyle(theme.secondaryText)
        }
        .wanderfulCard()
    }

    private var elevationAccessibilityValue: String {
        guard
            let minimum = route.elevationProfile.min(),
            let maximum = route.elevationProfile.max()
        else {
            return "No elevation samples available"
        }
        return "\(Int(minimum.rounded()).formatted()) to \(Int(maximum.rounded()).formatted()) meters over \(route.distanceLabel); total climb \(route.elevationLabel)"
    }
}

private struct ChartShape: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        let line = ChartLine(values: values).path(in: rect)
        var path = line
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct ChartLine: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1, let minimum = values.min(), let maximum = values.max() else { return path }
        let range = max(maximum - minimum, 1)

        for (index, value) in values.enumerated() {
            let point = CGPoint(
                x: rect.minX + CGFloat(index) / CGFloat(values.count - 1) * rect.width,
                y: rect.maxY - CGFloat((value - minimum) / range) * rect.height
            )
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        return path
    }
}

struct WaypointTimelineView: View {
    @Environment(TrailTheme.self) private var theme
    let waypoints: [Waypoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(waypoints.enumerated()), id: \.element.id) { index, waypoint in
                HStack(alignment: .top, spacing: 15) {
                    VStack(spacing: 0) {
                        ZStack {
                            Circle()
                                .fill(waypoint.kind == .start || waypoint.kind == .finish ? theme.brandFill : theme.mossSoft)
                                .frame(width: 34, height: 34)
                            Image(systemName: waypoint.kind.symbol)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(
                                    waypoint.kind == .start || waypoint.kind == .finish
                                        ? theme.onBrandPrimary
                                        : theme.forest
                                )
                        }
                        if index < waypoints.count - 1 {
                            Rectangle()
                                .fill(theme.mossSoft)
                                .frame(width: 2, height: 46)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(waypoint.name)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(waypoint.distanceKilometers.formatted(.number.precision(.fractionLength(waypoint.distanceKilometers.rounded() == waypoint.distanceKilometers ? 0 : 1))) + " km")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.secondaryText)
                        }
                        Text(waypoint.detail)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.top, 4)
                }
            }
        }
        .trailCard()
    }
}

struct SafetyNoteCard: View {
    @Environment(TrailTheme.self) private var theme
    let note: SafetyNote

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: note.severity == .caution ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                .foregroundStyle(note.severity == .caution ? theme.warning : theme.moss)
            VStack(alignment: .leading, spacing: 5) {
                Text(note.title)
                    .font(.subheadline.weight(.bold))
                Text(note.message)
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            (note.severity == .caution ? theme.sand : theme.mossSoft).opacity(0.48),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }
}
