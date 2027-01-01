import MapKit
import SwiftUI

struct RouteComparisonAccessibilitySummary: Equatable {
    let label: String
    let hint: String

    init(route: TrailRoute, comparisonLabel: String?,
         researchPresentation: ResearchRoutePresentation? = nil, language: AppLanguage = .english) {
        let copy = RouteLocalizedCopy(route: route, language: language)
        hint = copy.text("Opens this route’s details.", "Öffnet die Routendetails.")
        var parts = [copy.title] + copy.measuredComparisonLabels
        if let disclosure = copy.variantDisclosure { parts.append(disclosure) }
        if route.researchVariant == nil, let comparison = RouteAlternativeQuality.displayLabel(candidate: comparisonLabel, for: route) {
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
            ResearchRouteComparisonNotice(route: route)
                .foregroundStyle(theme.inkSecondary)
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route.measuredStats.\(route.id.uuidString)")
    }

    private var compactDuration: String { RouteLocalizedCopy(route: route, language: languageController.language).duration }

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
        if route.researchVariant == nil, let label = RouteAlternativeQuality.displayLabel(candidate: candidate, for: route) {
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
    var interactiveMap = false
    var onMapInteraction: (() -> Void)? = nil
    /// Space kept clear at the bottom, e.g. for the detail's drawn ridge.
    var bottomInset: CGFloat = 0
    var sourceButtonAlignment: Alignment = .topTrailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize, showsComparison {
                RouteComparisonBadge(route: route, candidate: comparisonLabel)
                    .padding(16)
            }
            ZStack(alignment: .bottom) {
                // Keep the actual map mounted outside the changing page list. A
                // TabView can otherwise recreate MapKit's camera and selection
                // when the first or a later photo is inserted.
                if !gallery.isEmpty {
                    TabView(selection: Binding(get: { page ?? 0 }, set: { page = $0 })) {
                        ForEach(Array(gallery.enumerated()), id: \.element.id) { index, item in
                            Color.clear
                                .overlay { Image(uiImage: item.image).resizable().scaledToFill() }
                                .clipped()
                                .tag(index)
                        }
                        // The static snapshot belongs to the pager, so swiping
                        // never has to pass through a transparent map overlay.
                        if interactiveMap {
                            Color.clear.tag(gallery.count)
                        } else {
                            RouteMapSnapshotView(route: route).id(route.id).tag(gallery.count)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: height)
                    .contentShape(.rect)
                    .clipped()
                    .accessibilityHidden(!interactiveMap)
                    .accessibilityIdentifier("route.media.pages")
                }
                if interactiveMap {
                    MapPreviewView(route: route, interactionModes: [.zoom], onStopInteraction: onMapInteraction)
                        .id(route.id)
                        // Keep attribution above the detail view's drawn ridge.
                        .safeAreaPadding(.bottom, bottomInset)
                        .frame(height: height)
                        .opacity(isMapVisible ? 1 : 0)
                        .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
                            guard isMapVisible, !gallery.isEmpty, value.translation.width > 50,
                                  abs(value.translation.width) > abs(value.translation.height) else { return }
                            page = gallery.count - 1
                        })
                        .allowsHitTesting(isMapVisible)
                        .accessibilityHidden(!isMapVisible)
                } else if gallery.isEmpty {
                    RouteMapSnapshotView(route: route)
                        .id(route.id)
                        .frame(height: height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if usesBottomBar {
                    if currentPhoto != nil {
                        LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 150 + bottomInset)
                            .allowsHitTesting(false)
                    }
                } else if let currentPhoto, !dynamicTypeSize.isAccessibilitySize {
                    photoCredit(currentPhoto)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.top, 40)
                        .padding(.bottom, (gallery.isEmpty ? 16 : 54) + bottomInset)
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
            .overlay(alignment: .bottom) {
                if usesBottomBar { bottomBar }
            }
            .overlay(alignment: sourceButtonAlignment) {
                if !usesBottomBar, let currentPhoto, let onSource {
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
                    .padding(.bottom, sourceButtonAlignment.vertical == .bottom ? bottomInset - 4 : 0)
                }
            }
            .overlay(alignment: .bottom) {
                if !usesBottomBar, !gallery.isEmpty { pageControl.padding(.bottom, 8 + bottomInset) }
            }
            if let currentPhoto, dynamicTypeSize.isAccessibilitySize {
                photoCredit(currentPhoto)
                    .foregroundStyle(theme.ink)
                    .padding(16)
            }
        }
        .background(theme.surface)
    }

    /// With a drawn edge below (route detail), the caption sits low on the photo,
    /// next to the page dots and source button, so it covers less of the image.
    private var usesBottomBar: Bool { bottomInset > 0 && !dynamicTypeSize.isAccessibilitySize }

    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if let currentPhoto {
                photoCredit(currentPhoto)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .allowsHitTesting(false)
                if !gallery.isEmpty { pageControl.fixedSize() }
                if let onSource {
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
                }
            } else if !gallery.isEmpty {
                // The map keeps its own legal notice in the corners; dots stay centred.
                pageControl.fixedSize().frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, bottomInset + 4)
    }

    private var isMapVisible: Bool {
        gallery.isEmpty || page == gallery.count
    }

    private var currentPhoto: RouteCardGalleryPhoto? {
        let index = page ?? 0
        return gallery.indices.contains(index) ? gallery[index] : nil
    }

    private func photoCredit(_ item: RouteCardGalleryPhoto) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.placeName ?? (isGerman ? "Nahe der Route" : "Near the route")).font(.subheadline.weight(.bold))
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
    @Environment(AppLanguageController.self) private var languageController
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
        .accessibilityValue(RouteLocalizedCopy(route: route, language: languageController.language).accessibilitySummary)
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

/// The list, map and snapshots share the backend-validated visit order. Missing
/// or invalid evidence never gets a guessed route-projected coordinate.
struct RouteMapStop: Identifiable, Hashable {
    let id: String
    let number: Int
    let name: String
    let coordinate: DynamicResearchCoordinate

    static func stops(on route: TrailRoute) -> [Self] {
        route.dynamicResearchStops.enumerated().compactMap { index, stop in
            guard stop.coordinate.isValid, stop.hasValidSource(at: .now, requireFresh: false),
                  stop.access?.state != .excluded else { return nil }
            return Self(id: stop.id, number: index + 1, name: stop.name, coordinate: stop.coordinate)
        }
    }
}

struct MapPreviewView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    let route: TrailRoute
    var focusedStopID: String? = nil
    var focusedStage: HikingStage? = nil
    /// A part of the path to bring forward, without calling it a stage.
    var focusedPart: ClosedRange<Int>? = nil
    var offersTrailLayer = false
    @State private var showsTrails = true
    var interactionModes: MapInteractionModes = [.pan, .zoom]
    var onStopInteraction: (() -> Void)? = nil
    @State private var position: MapCameraPosition = .automatic
    @State private var selectedStopID: String?
    @State private var mapSelectionID: String?
    /// Every day of a longer hike but the last, shown where it ends.
    @State private var nights: [HikingStage] = []

    private var stops: [RouteMapStop] { RouteMapStop.stops(on: route) }
    private var focusedHighlight: DynamicResearchStop? {
        route.nearbyHighlights.first { $0.id == focusedStopID }
    }
    private var isGerman: Bool { languageController.language == .german }
    private var emphasizedPart: ClosedRange<Int>? {
        (focusedStage?.range ?? focusedPart).flatMap { route.path.indices.contains($0.upperBound) ? $0 : nil }
    }

    var body: some View {
        let geometry = RouteThumbnailService.shared.geometry(for: route)
        let coordinates = geometry.mapPoints.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        if coordinates.count >= 2 {
            Map(position: $position, interactionModes: interactionModes, selection: $mapSelectionID) {
                if offersTrailLayer && showsTrails {
                    ForEach(route.mappedTrailLines) { line in
                        MapPolyline(coordinates: line.points.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) })
                            .stroke(Color.brown, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [4, 4]))
                    }
                }
                MapPolyline(coordinates: coordinates)
                    .stroke(theme.forest.opacity(emphasizedPart == nil ? 1 : 0.3), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                if let part = emphasizedPart {
                    MapPolyline(coordinates: route.path[part].map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) })
                        .stroke(theme.forest, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                }
                if let stage = focusedStage {
                    let points = route.path[stage.range].map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                    if stage.range.lowerBound > 0, let first = points.first {
                        Marker(isGerman ? "Etappenstart" : "Stage start", systemImage: "figure.hiking", coordinate: first).tint(theme.brandFill)
                    }
                    if stage.range.upperBound < route.path.count - 1, let last = points.last {
                        Marker(isGerman ? "Etappenziel" : "Stage end", systemImage: "flag", coordinate: last).tint(theme.warning)
                    }
                }
                if let start = coordinates.first {
                    Marker(geometry.isLoop ? (isGerman ? "Start/Ziel" : "Start/Finish") : "Start",
                           systemImage: "figure.hiking", coordinate: start).tint(theme.brandFill)
                }
                if !geometry.isLoop, let end = coordinates.last {
                    Marker(isGerman ? "Ziel" : "Finish", systemImage: "flag.checkered", coordinate: end).tint(theme.warning)
                }
                if focusedStage == nil {
                    ForEach(nights.filter { route.path.indices.contains($0.range.upperBound) }) { stage in
                        let end = route.path[stage.range.upperBound]
                        Annotation(RouteLocalizedCopy.shortPlace(stage.town?.name) ?? "", coordinate: .init(latitude: end.latitude, longitude: end.longitude), anchor: .center) {
                            NightMapMarker(size: 30).environment(theme)
                        }
                    }
                }
                if let highlight = focusedHighlight {
                    Marker(highlight.name, systemImage: "mappin.and.ellipse",
                           coordinate: .init(latitude: highlight.coordinate.latitude, longitude: highlight.coordinate.longitude))
                        .tint(theme.warning).tag(highlight.id)
                }
                ForEach(stops) { stop in
                    Annotation("\(stop.number). \(stop.name)",
                               coordinate: CLLocationCoordinate2D(latitude: stop.coordinate.latitude, longitude: stop.coordinate.longitude),
                               anchor: .center) {
                            Button {
                                selectedStopID = stop.id
                                onStopInteraction?()
                            } label: {
                                Text(stop.number.formatted(.number.locale(languageController.language.locale)))
                                    // A map glyph stays compact; the selected name scales above the map.
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundStyle(theme.onBrandPrimary)
                                    .frame(width: 44, height: 44)
                                    .background(theme.brandFill, in: Circle())
                                    .overlay { Circle().strokeBorder(theme.onBrandPrimary, lineWidth: selectedStopID == stop.id ? 4 : 2) }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel((isGerman ? "Stopp " : "Stop ") + "\(stop.number), \(stop.name)")
                            .accessibilityAddTraits(selectedStopID == stop.id ? [.isSelected] : [])
                            .accessibilityIdentifier("route.stop.marker.\(stop.number)")
                    }.annotationTitles(.hidden).tag(stop.id)
                }
                ForEach(route.waypoints.filter { $0.kind == .viewpoint || $0.kind == .stay }) { waypoint in
                    Marker(waypoint.name, systemImage: waypoint.kind.symbol,
                           coordinate: CLLocationCoordinate2D(latitude: waypoint.coordinate.latitude, longitude: waypoint.coordinate.longitude))
                        .tint(theme.brandFillBright)
                }
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
            .safeAreaInset(edge: .top, spacing: 0) {
                if offersTrailLayer && !route.mappedTrailLines.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(isGerman ? "Pfade und Wege" : "Paths and tracks", isOn: $showsTrails)
                            .font(.subheadline.weight(.semibold))
                            .accessibilityIdentifier("route.map.trails")
                        if showsTrails {
                            Text(isGerman ? "Gestrichelt · Auswahl ohne Zugangsprüfung" : "Dashed · partial coverage, access unverified")
                            if let url = URL(string: "https://www.openstreetmap.org/copyright") {
                                Link("© OpenStreetMap contributors", destination: url)
                            }
                        }
                    }
                    .font(.caption)
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding(12)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if let stop = stops.first(where: { $0.id == selectedStopID }) {
                    Text("\(stop.number). \(stop.name)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 18))
                        .padding(12)
                        .accessibilityIdentifier("route.stop.selected")
                }
            }
            .onChange(of: mapSelectionID) { _, stopID in
                if let stopID {
                    selectedStopID = stopID
                    onStopInteraction?()
                }
            }
            .task(id: route.stagesID) { nights = HikingStage.of(route).dropLast() }
            .task(id: focusedStopID) {
                selectedStopID = focusedStopID
                mapSelectionID = focusedStopID
                if let part = emphasizedPart {
                    let bounds = RouteThumbnailService.coordinateBounds(for: Array(route.path[part]))
                    position = .region(DefaultMapService.region(for: bounds))
                } else if let highlight = focusedHighlight {
                    position = .region(MKCoordinateRegion(center: .init(latitude: highlight.coordinate.latitude, longitude: highlight.coordinate.longitude),
                        span: .init(latitudeDelta: 0.006, longitudeDelta: 0.006)))
                } else if let stop = stops.first(where: { $0.id == focusedStopID }) {
                    position = .region(MKCoordinateRegion(center: .init(latitude: stop.coordinate.latitude, longitude: stop.coordinate.longitude),
                        span: .init(latitudeDelta: 0.012, longitudeDelta: 0.012)))
                } else {
                    let locations = geometry.mapPoints + stops.map {
                        Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                    }
                    position = .region(DefaultMapService.region(for: RouteThumbnailService.coordinateBounds(for: locations)))
                }
            }
        } else {
            ContentUnavailableView(isGerman ? "Keine Routenvorschau verfügbar" : "Route preview unavailable", systemImage: "map")
        }
    }
}

struct ElevationProfileView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(TrailTheme.self) private var theme
    let route: TrailRoute
    private var copy: RouteLocalizedCopy { RouteLocalizedCopy(route: route, language: languageController.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: "Elevation")
                Spacer()
                Text("↑ \(copy.climb)" + (route.elevationLossMeters.map { " · ↓ \($0.formatted(.number.locale(languageController.language.locale))) m" } ?? ""))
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
                Text(copy.distance)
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
        return "\(copy.number(minimum.rounded())) to \(copy.number(maximum.rounded())) meters over \(copy.distance); total climb \(copy.climb)"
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
    @Environment(AppLanguageController.self) private var languageController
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
                            Text(RouteDisplayFormat.distance(kilometers: waypoint.distanceKilometers, language: languageController.language))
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
                Text(LocalizedStringKey(note.title))
                    .font(.subheadline.weight(.bold))
                Text(LocalizedStringKey(note.message))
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

/// Text reflows at large type and remains separate from any quality badge.
struct ResearchRouteComparisonNotice: View {
    @Environment(AppLanguageController.self) private var languageController
    let route: TrailRoute
    var body: some View {
        let copy = RouteLocalizedCopy(route: route, language: languageController.language)
        if copy.variantDisclosure != nil || !copy.measuredComparisonLabels.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if !copy.measuredComparisonLabels.isEmpty {
                    // Keep the measured amount and its unit together as the card wraps.
                    let comparison = copy.measuredComparisonLabels.joined(separator: " · ")
                        .replacingOccurrences(of: " m ", with: "\u{00A0}m ")
                        .replacingOccurrences(of: " km", with: "\u{00A0}km")
                    Text(comparison).font(.subheadline.weight(.semibold))
                }
                if let disclosure = copy.variantDisclosure { Text(disclosure).font(.footnote) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("route.variant.disclosure")
        }
    }
}
