import Foundation
import ImageIO
import SwiftUI
import UIKit

/// A card image is shown only after both its stop identity and its image bytes are valid.
nonisolated struct RouteCardStopPhoto: @unchecked Sendable {
    let stopName: String
    let photo: CommonsRoutePhoto
    let image: UIImage
}

/// One page of a route card gallery. `placeName` is nil for photos that were only
/// found near the route; those are never presented as showing a named stop.
nonisolated struct RouteCardGalleryPhoto: @unchecked Sendable, Identifiable {
    let placeName: String?
    let photo: CommonsRoutePhoto
    let image: UIImage

    var id: URL { photo.sourceURL }
}

enum RouteCardPhotoEligibility {
    static func stops(on route: TrailRoute) -> [DynamicResearchStop] {
        // These are the accepted, sourced stops displayed in the detail list.
        // A place's centre/photo identity is independent of its routed entrance;
        // do not discard an exact Commons photo because of that offset.
        route.dynamicResearchStops.filter { stop in
            (try? BackendDynamicResearchPlanningClient.validateStoredEvidence([stop])) != nil &&
                stop.access?.state != .excluded
        }
    }

    static func isOnRoute(_ coordinate: DynamicResearchCoordinate, path: [GeoPoint]) -> Bool {
        guard coordinate.isValid, path.count >= 2,
              path.allSatisfy({ point in
                  point.latitude.isFinite && point.longitude.isFinite &&
                  abs(point.latitude) <= 90 && abs(point.longitude) <= 180
              }) else { return false }
        return RouteStays.distanceToPath(coordinate, path: path) <= 100
    }
}

/// Serial work keeps a long list of alternatives from starting parallel metadata
/// requests and image decodes. The gallery's resolver cache is shared with this view.
actor RouteCardStopPhotoService {
    enum GalleryOrder { case routeCover, stopOrder }
    static let shared = RouteCardStopPhotoService(nearbySearch: usesNearbySearch ? .shared : nil)

    /// UI automation must not depend on live Commons results; the manual live preview opts back in.
    private static var usesNearbySearch: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return !arguments.contains("--trailmind-ui-testing") || arguments.contains("--card-photo-live")
        #else
        true
        #endif
    }

    private let resolver: WikimediaCommonsPhotoResolver
    private let nearbySearch: WikimediaCommonsNearbyPhotoSearch?
    private let session: URLSession
    private var busy = false
    private var images: [String: UIImage] = [:]
    private var imageOrder: [String] = []
    private enum ResolvedPhoto {
        case available(CommonsRoutePhoto)
        case absent
    }
    private var resolvedPhotos: [DynamicResearchStop: ResolvedPhoto] = [:]

    init(
        resolver: WikimediaCommonsPhotoResolver = .shared,
        nearbySearch: WikimediaCommonsNearbyPhotoSearch? = .shared,
        session: URLSession? = nil
    ) {
        self.resolver = resolver
        self.nearbySearch = nearbySearch
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 8
            configuration.timeoutIntervalForResource = 12
            self.session = URLSession(configuration: configuration)
        }
    }

    func load(stops: [DynamicResearchStop]) async -> RouteCardStopPhoto? {
        do {
            while busy {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(80))
            }
            busy = true
            defer { busy = false }

            var archiveFallback: RouteCardStopPhoto?
            for stop in stops {
                try Task.checkCancellation()
                let stored = await MainActor.run { CommonsRoutePhotoGalleryModel.storedPhoto(for: stop) }
                let photo: CommonsRoutePhoto?
                if let stored {
                    photo = stored
                } else {
                    photo = try? await resolvedPhoto(for: stop)
                }
                guard let photo else { continue }
                if let image = try? await image(for: photo.imageURL) {
                    let item = RouteCardStopPhoto(stopName: stop.name, photo: photo, image: image)
                    if !photo.isArchivePreview { return item }
                    if archiveFallback == nil { archiveFallback = item }
                }
            }
            return archiveFallback
        } catch {
            // Photos are optional; keep the route map when the network fails or a view disappears.
        }
        return nil
    }

    /// Stop photos first, then photos geotagged near the route, with archive
    /// previews last. The stop strip explicitly retains its original stop order.
    /// Callers pass `RouteCardPhotoEligibility.stops(on:)` and the accepted route path.
    /// Metadata is resolved serially; the selected images then download in parallel.
    func loadGallery(stops: [DynamicResearchStop], path: [GeoPoint], limit: Int = 6, includesNearby: Bool = true,
                     order: GalleryOrder = .routeCover) async -> [RouteCardGalleryPhoto] {
        guard limit > 0 else { return [] }
        var selected: [(placeName: String?, photo: CommonsRoutePhoto)] = []
        var archiveCount = 0
        var coverCount = 0
        do {
            while busy {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(80))
            }
            busy = true
            defer { busy = false }

            for stop in stops {
                if order == .stopOrder ? selected.count >= limit : coverCount >= limit { break }
                try Task.checkCancellation()
                let stored = await MainActor.run { CommonsRoutePhotoGalleryModel.storedPhoto(for: stop) }
                let photo: CommonsRoutePhoto?
                if let stored {
                    photo = stored
                } else {
                    photo = try? await resolvedPhoto(for: stop)
                }
                guard let photo, !selected.contains(where: { $0.photo.sourceURL == photo.sourceURL }) else { continue }
                if photo.isArchivePreview {
                    // Archives must not fill the candidate budget before a later
                    // stop with an ordinary photo can be considered.
                    guard archiveCount < limit else { continue }
                    archiveCount += 1
                } else { coverCount += 1 }
                selected.append((stop.name, photo))
            }

            // A few spares replace images that fail to download or decode.
            let candidateCount = order == .routeCover ? coverCount : selected.count
            if includesNearby, candidateCount < limit + 2, let nearbySearch {
                try Task.checkCancellation()
                let nearby = await nearbySearch.photos(
                    along: path,
                    anchors: stops.map(\.coordinate),
                    limit: limit + 2 - candidateCount
                )
                for photo in nearby where !selected.contains(where: { $0.photo.sourceURL == photo.sourceURL }) {
                    selected.append((nil, photo))
                }
            }
        } catch {
            return []
        }

        let images = await withTaskGroup(of: (Int, UIImage?).self) { group in
            for (index, item) in selected.enumerated() {
                group.addTask {
                    (index, try? await self.image(for: item.photo.imageURL, maximumPixelSize: Self.galleryPixelSize))
                }
            }
            var images: [Int: UIImage] = [:]
            for await (index, image) in group { images[index] = image }
            return images
        }
        guard !Task.isCancelled else { return [] }
        let decoded = selected.indices.compactMap { index in
            images[index].map { RouteCardGalleryPhoto(placeName: selected[index].placeName, photo: selected[index].photo, image: $0) }
        }
        // Partition after decoding, so a surviving archive remains a valid
        // first photo if every ordinary image failed. Stable within each group.
        guard order == .routeCover else { return Array(decoded.prefix(limit)) }
        let ordinary = decoded.filter { !$0.photo.isArchivePreview }
        let archives = decoded.filter { $0.photo.isArchivePreview }
        guard !ordinary.isEmpty else { return Array(archives.prefix(limit)) }
        // Keep selected archives at the end of the page budget rather than
        // letting extra nearby photos crowd them out. Always reserve a cover.
        let trailing = Array(archives.prefix(limit - 1))
        return Array(ordinary.prefix(limit - trailing.count)) + trailing
    }

    private static let galleryPixelSize = 1_100

    private func resolvedPhoto(for stop: DynamicResearchStop) async throws -> CommonsRoutePhoto? {
        if let cached = resolvedPhotos[stop] {
            switch cached {
            case .available(let photo): return photo
            case .absent: return nil
            }
        }
        let photo = try await resolver.photo(for: stop)
        resolvedPhotos[stop] = photo.map(ResolvedPhoto.available) ?? .absent
        if resolvedPhotos.count > 48 { resolvedPhotos.removeAll(keepingCapacity: true) }
        return photo
    }

    private func image(for url: URL, maximumPixelSize: Int = 520) async throws -> UIImage {
        let cacheKey = "\(maximumPixelSize):" + url.absoluteString
        if let cached = images[cacheKey] { return cached }
        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad
        let limits = RouteTransportLimits(
            maximumSuccessBodyBytes: 5_000_000, maximumErrorBodyBytes: 64 * 1_024,
            maximumPaths: 0, maximumCoordinatesPerPath: 0, maximumInstructionsPerPath: 0,
            maximumPathDetailsPerPath: 0, maximumAbsoluteElevationMeters: 0
        )
        let (data, response) = try await BoundedRouteHTTPTransport(
            session: session, limits: limits, rejectsRedirects: true
        ).data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse,
              response.statusCode == 200,
              response.url == url,
              ["image/jpeg", "image/png", "image/webp"].contains(response.mimeType ?? ""),
              !data.isEmpty, data.count <= 5_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize
              ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
        let image = UIImage(cgImage: cgImage)
        images[cacheKey] = image
        imageOrder.append(cacheKey)
        if imageOrder.count > 36 {
            let oldest = imageOrder.removeFirst()
            images.removeValue(forKey: oldest)
        }
        return image
    }
}

struct RouteSuggestionCardRow: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let suggestion: RouteSuggestion
    let researchPresentation: ResearchRoutePresentation?
    private let photoService: RouteCardStopPhotoService
    private let mediaHeight: CGFloat
    /// When set, the card asks the caller to open the route (through the paywall gate)
    /// instead of pushing the detail view itself.
    private let onOpen: ((RouteSuggestion) -> Void)?
    @State private var gallery: [RouteCardGalleryPhoto] = []
    @State private var galleryPage: Int?
    @State private var selectedSource: RouteCardGalleryPhoto?

    init(suggestion: RouteSuggestion, researchPresentation: ResearchRoutePresentation?,
         photoService: RouteCardStopPhotoService = .shared,
         onOpen: ((RouteSuggestion) -> Void)? = nil, mediaHeight: CGFloat = 250) {
        self.suggestion = suggestion
        self.researchPresentation = researchPresentation
        self.photoService = photoService
        self.onOpen = onOpen
        self.mediaHeight = mediaHeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RouteCardPhotoPager(
                route: suggestion.route, gallery: gallery, page: $galleryPage,
                comparisonLabel: suggestion.explanation,
                sourceIdentifier: "route.card.photoSource.\(suggestion.route.id.uuidString)",
                onSource: { selectedSource = $0 }, height: mediaHeight
            )
            Group {
                if let onOpen {
                    Button { onOpen(suggestion) } label: { card }
                } else {
                    NavigationLink {
                        RouteDetailView(route: suggestion.route, researchPresentation: researchPresentation,
                                        photoService: photoService)
                    } label: { card }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("route.open.\(suggestion.route.id.uuidString)")
        }
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: theme.cardShadow, radius: 16, y: 6)
        .task(id: suggestion.route) {
            gallery = []
            galleryPage = nil
            let route = suggestion.route
            let loaded = await photoService.loadGallery(
                stops: RouteCardPhotoEligibility.stops(on: route),
                path: route.path
            )
            if !Task.isCancelled { gallery = loaded; galleryPage = loaded.isEmpty ? nil : 0 }
        }
        .sheet(item: $selectedSource) { item in
            CommonsPhotoSourceView(photo: item.photo, placeName: item.placeName, isNearRoute: item.placeName == nil)
                .environment(\.dynamicTypeSize, dynamicTypeSize)
        }
    }

    private var card: some View {
        RouteCardSummary(route: suggestion.route)
            .padding(18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityHint(isGerman ? "Öffnet die Routendetails." : "Opens this route’s details.")
    }

    /// Includes the first named stop photo in the route-opening accessibility summary.
    private var firstStopPhoto: RouteCardStopPhoto? {
        gallery.lazy.compactMap { item in
            item.placeName.map { RouteCardStopPhoto(stopName: $0, photo: item.photo, image: item.image) }
        }.first
    }

    private var accessibilitySummary: String {
        let base = RouteComparisonAccessibilitySummary(
            route: suggestion.route,
            comparisonLabel: suggestion.explanation,
            researchPresentation: researchPresentation,
            language: languageController.language
        ).label
        var parts = [base]
        if let stop = firstStopPhoto {
            parts.append((isGerman ? "Foto eines Routenstopps: " : "Photo of a route stop: ") + stop.stopName)
        }
        if !dynamicTypeSize.isAccessibilitySize, gallery.count > 1 {
            parts.append(isGerman ? "\(gallery.count) Fotos zum Durchblättern" : "\(gallery.count) photos to browse")
        }
        return parts.joined(separator: ". ")
    }

    private var isGerman: Bool { languageController.language == .german }
}
