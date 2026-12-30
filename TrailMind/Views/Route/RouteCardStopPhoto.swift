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

extension RouteCardGalleryPhoto {
    /// Preserve successful pages, but keep ordinary photos before archive previews.
    static func mergingVisible(_ current: [Self], with incoming: [Self], limit: Int = 6, selectedID: URL? = nil) -> [Self] {
        guard limit > 0 else { return [] }
        var seen: Set<URL> = []
        let unique = (current + incoming).filter { seen.insert($0.id).inserted }
        let ordinary = unique.filter { !$0.photo.isArchivePreview }
        let archives = unique.filter { $0.photo.isArchivePreview }
        guard !ordinary.isEmpty else { return Array(archives.prefix(limit)) }
        // Reserve an archive page when available, but do not let additional
        // archive pages crowd out newly available ordinary photos.
        let archiveSlots = min(archives.count, max(1, limit - ordinary.count), limit - 1)
        var selectedArchives = Array(archives.prefix(archiveSlots))
        if archiveSlots > 0, let selectedID,
           let selected = archives.first(where: { $0.id == selectedID }),
           !selectedArchives.contains(where: { $0.id == selectedID }) {
            selectedArchives[archiveSlots - 1] = selected
        }
        return Array(ordinary.prefix(limit - archiveSlots)) + selectedArchives
    }

    static func remappedPage(_ page: Int?, from current: [Self], to updated: [Self]) -> Int? {
        if let page, current.indices.contains(page),
           let index = updated.firstIndex(where: { $0.id == current[page].id }) { return index }
        // A non-nil zero on an empty gallery means the user interacted with the map.
        if let page, page == current.count { return updated.count }
        return updated.isEmpty ? nil : 0
    }

    static func mergingStops(_ current: [Self], with incoming: [Self], stops: [DynamicResearchStop], limit: Int = 6) -> [Self] {
        var combined = current
        for item in incoming where item.placeName != nil && !combined.contains(where: { $0.id == item.id }) {
            guard combined.count < limit else { break }
            combined.append(item)
        }
        return combined.sorted { left, right in
            let leftIndex = stops.firstIndex { $0.id == left.photo.stopID } ?? stops.count
            let rightIndex = stops.firstIndex { $0.id == right.photo.stopID } ?? stops.count
            return leftIndex < rightIndex
        }
    }
}

enum RouteCardPhotoEligibility {
    static func stops(on route: TrailRoute) -> [DynamicResearchStop] {
        // These are the accepted, sourced stops displayed in the detail list.
        // A place's centre/photo identity is independent of its routed entrance;
        // do not discard an exact Commons photo because of that offset.
        eligible(route.dynamicResearchStops)
    }

    static func eligible(_ stops: [DynamicResearchStop]) -> [DynamicResearchStop] {
        stops.filter { stop in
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

/// Shares bounded photo work and caches across route cards and detail views.
actor RouteCardStopPhotoService {
    enum GalleryOrder { case routeCover, stopOrder }
    static let shared = RouteCardStopPhotoService(nearbySearch: usesNearbySearch ? .shared : nil)

    /// UI automation must not depend on live Commons results; the manual live preview opts back in.
    private static var usesNearbySearch: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return !arguments.contains(UITestLaunchArguments.marker) || arguments.contains("--card-photo-live")
        #else
        true
        #endif
    }

    private let resolver: WikimediaCommonsPhotoResolver
    private let nearbySearch: WikimediaCommonsNearbyPhotoSearch?
    private let session: URLSession
    private let allowsOnlinePhotos: @Sendable () -> Bool
    private var busy = false
    private var images: [String: UIImage] = [:]
    private var imageOrder: [String] = []
    private struct ImageRequest {
        let task: Task<UIImage, Error>
        var waiters: Set<UUID>
    }
    private var imageRequests: [String: ImageRequest] = [:]
    private enum ResolvedPhoto {
        case available(CommonsRoutePhoto)
        case absent
    }
    private var resolvedPhotos: [DynamicResearchStop: ResolvedPhoto] = [:]
    private struct ResolutionRequest {
        let task: Task<CommonsRoutePhoto?, Error>
        var waiters: Set<UUID>
    }
    private var resolutionRequests: [DynamicResearchStop: ResolutionRequest] = [:]

    init(
        resolver: WikimediaCommonsPhotoResolver = .shared,
        nearbySearch: WikimediaCommonsNearbyPhotoSearch? = .shared,
        session: URLSession? = nil,
        allowsOnlinePhotos: @escaping @Sendable () -> Bool = { OnlinePlanningConsent.isGranted() }
    ) {
        self.resolver = resolver
        self.allowsOnlinePhotos = allowsOnlinePhotos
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

    private enum GalleryEvent {
        case stop(Int, RouteCardGalleryPhoto?)
        case nearby([CommonsRoutePhoto])
        case nearbyImage(Int, RouteCardGalleryPhoto?)
    }

    /// Compatibility entry point for callers that need the completed gallery.
    func loadGallery(stops: [DynamicResearchStop], path: [GeoPoint], limit: Int = 6, includesNearby: Bool = true,
                     order: GalleryOrder = .routeCover) async -> [RouteCardGalleryPhoto] {
        await loadGalleryUpdates(stops: stops, path: path, limit: limit, includesNearby: includesNearby, order: order) { _ in }
    }

    /// Publishes successful pages as they arrive; the caller owns cancellation and UI state.
    @discardableResult
    func loadGalleryUpdates(stops: [DynamicResearchStop], path: [GeoPoint], limit: Int = 6,
                            includesNearby: Bool = true, order: GalleryOrder = .routeCover,
                            onUpdate: @MainActor @Sendable ([RouteCardGalleryPhoto]) -> Void) async -> [RouteCardGalleryPhoto] {
        guard limit > 0 else { return [] }
        // Backend references are validated before use and scheduled before metadata lookups.
        var candidates: [(Int, DynamicResearchStop, CommonsRoutePhoto?)] = []
        for (index, stop) in stops.enumerated() {
            let stored = await MainActor.run { CommonsRoutePhotoGalleryModel.storedPhoto(for: stop) }
            candidates.append((index, stop, stored))
        }
        candidates.sort { ($0.2 != nil ? 0 : 1, $0.0) < ($1.2 != nil ? 0 : 1, $1.0) }
        var found: [(Int, RouteCardGalleryPhoto)] = []
        var last: [RouteCardGalleryPhoto] = []
        let result = await withTaskGroup(of: GalleryEvent.self) { group in
            var next = 0
            func enqueue() {
                guard next < candidates.count else { return }
                let (index, stop, stored) = candidates[next]
                next += 1
                group.addTask {
                    do {
                        let photo: CommonsRoutePhoto?
                        if let stored { photo = stored } else { photo = try await self.resolvedPhoto(for: stop) }
                        guard let photo else { return .stop(index, nil) }
                        let image = try await self.image(for: photo.imageURL, maximumPixelSize: Self.galleryPixelSize)
                        try Task.checkCancellation()
                        return .stop(index, RouteCardGalleryPhoto(placeName: stop.name, photo: photo, image: image))
                    } catch { return .stop(index, nil) }
                }
            }
            for _ in 0..<min(3, candidates.count) { enqueue() }
            if includesNearby, let nearbySearch {
                group.addTask {
                    do {
                        try await self.acquireSlot()
                        defer { Task { await self.releaseSlot() } }
                        return .nearby(await nearbySearch.photos(along: path, anchors: stops.map(\.coordinate), limit: limit + 2))
                    } catch { return .nearby([]) }
                }
            }
            for await event in group {
                if Task.isCancelled { group.cancelAll(); continue }
                switch event {
                case .stop(let index, let item):
                    if let item { found.append((index, item)) }
                    enqueue()
                case .nearby(let photos):
                    for (index, photo) in photos.enumerated() {
                        group.addTask {
                            do {
                                let image = try await self.image(for: photo.imageURL, maximumPixelSize: Self.galleryPixelSize)
                                try Task.checkCancellation()
                                return .nearbyImage(stops.count + index, RouteCardGalleryPhoto(placeName: nil, photo: photo, image: image))
                            } catch { return .nearbyImage(stops.count + index, nil) }
                        }
                    }
                case .nearbyImage(let index, let item):
                    if let item { found.append((index, item)) }
                }
                let ordered = found.sorted { $0.0 < $1.0 }
                var seen: Set<URL> = []
                let unique = ordered.map(\.1).filter { seen.insert($0.id).inserted }
                if order == .stopOrder {
                    last = Array(unique.prefix(limit))
                } else {
                    let ordinary = unique.filter { !$0.photo.isArchivePreview }
                    let archives = unique.filter { $0.photo.isArchivePreview }
                    // Do not publish an archive as cover while ordinary work remains.
                    if ordinary.isEmpty { last = [] }
                    else {
                        let trailing = Array(archives.prefix(limit - 1))
                        last = Array(ordinary.prefix(limit - trailing.count)) + trailing
                    }
                }
                if !last.isEmpty { await onUpdate(last) }
            }
            if order == .routeCover && last.isEmpty && !Task.isCancelled {
                var seen: Set<URL> = []
                last = Array(found.sorted { $0.0 < $1.0 }.map(\.1).filter { seen.insert($0.id).inserted }.prefix(limit))
                if !last.isEmpty { await onUpdate(last) }
            }
            return last
        }
        return Task.isCancelled ? [] : result
    }

    // One shared budget across cards and detail views. Only unique resolution,
    // image and nearby-search tasks hold slots; shared waiters do not consume them.
    // Cancellation does not queue work forever.
    private var activeSlots = 0
    /// A Commons photo geotagged within a few hundred metres of a stop that has no
    /// photo of its own. It is not linked to the stop, so callers label it "nearby".
    func nearbyPhoto(for stop: DynamicResearchStop, excluding taken: Set<URL>) async -> RouteCardGalleryPhoto? {
        guard let nearbySearch, stop.coordinate.isValid else { return nil }
        do {
            try await acquireSlot()
            defer { releaseSlot() }
            let candidates = await nearbySearch.photos(along: [], anchors: [stop.coordinate], limit: 4)
            guard let photo = candidates.first(where: { !taken.contains($0.imageURL) && !$0.isArchivePreview }) else { return nil }
            let image = try await image(for: photo.imageURL, maximumPixelSize: Self.galleryPixelSize)
            try Task.checkCancellation()
            return RouteCardGalleryPhoto(placeName: nil, photo: photo, image: image)
        } catch { return nil }
    }

    /// A photo taken beside this part of the route, never one of a street address or building.
    func nearbyPhoto(along part: [GeoPoint], excluding taken: Set<URL>) async -> RouteCardGalleryPhoto? {
        guard let nearbySearch, part.count >= 2 else { return nil }
        do {
            try await acquireSlot()
            defer { releaseSlot() }
            let candidates = await nearbySearch.photos(along: part, anchors: [], limit: 6)
            guard let photo = candidates.first(where: {
                !taken.contains($0.imageURL) && !$0.isArchivePreview &&
                    WikimediaCommonsNearbyPhotoSearch.appeal(forTitle: $0.sourceURL.lastPathComponent.replacingOccurrences(of: "_", with: " ")) >= 0
            }) else { return nil }
            let image = try await image(for: photo.imageURL, maximumPixelSize: Self.galleryPixelSize)
            try Task.checkCancellation()
            return RouteCardGalleryPhoto(placeName: nil, photo: photo, image: image)
        } catch { return nil }
    }

    private func acquireSlot() async throws {
        while activeSlots >= 4 {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(30))
        }
        try Task.checkCancellation()
        activeSlots += 1
    }
    private func releaseSlot() { activeSlots -= 1 }

    private static let galleryPixelSize = 1_100

    private func resolvedPhoto(for stop: DynamicResearchStop) async throws -> CommonsRoutePhoto? {
        if let cached = resolvedPhotos[stop] {
            switch cached {
            case .available(let photo): return photo
            case .absent: return nil
            }
        }
        try Task.checkCancellation()
        let waiter = UUID()
        let request: Task<CommonsRoutePhoto?, Error>
        if var existing = resolutionRequests[stop] {
            existing.waiters.insert(waiter)
            resolutionRequests[stop] = existing
            request = existing.task
        } else {
            request = Task {
                try await self.acquireSlot()
                defer { self.releaseSlot() }
                return try await resolver.photo(for: stop)
            }
            resolutionRequests[stop] = ResolutionRequest(task: request, waiters: [waiter])
        }
        return try await withTaskCancellationHandler {
            defer { releaseResolutionWaiter(waiter, stop: stop) }
            let photo = try await request.value
            try Task.checkCancellation()
            resolvedPhotos[stop] = photo.map(ResolvedPhoto.available) ?? .absent
            if resolvedPhotos.count > 48 { resolvedPhotos.removeAll(keepingCapacity: true) }
            return photo
        } onCancel: {
            Task { await self.releaseResolutionWaiter(waiter, stop: stop) }
        }
    }

    private func releaseResolutionWaiter(_ waiter: UUID, stop: DynamicResearchStop) {
        guard var request = resolutionRequests[stop], request.waiters.remove(waiter) != nil else { return }
        if request.waiters.isEmpty {
            resolutionRequests[stop] = nil
            request.task.cancel()
        } else { resolutionRequests[stop] = request }
    }

    private func image(for url: URL, maximumPixelSize: Int = 520) async throws -> UIImage {
        let cacheKey = "\(maximumPixelSize):" + url.absoluteString
        if let cached = images[cacheKey] { return cached }
        try Task.checkCancellation()
        let waiter = UUID()
        let request: Task<UIImage, Error>
        if var existing = imageRequests[cacheKey] {
            existing.waiters.insert(waiter)
            imageRequests[cacheKey] = existing
            request = existing.task
        } else {
            request = Task {
                try await self.acquireSlot()
                defer { self.releaseSlot() }
                return try await self.fetchImage(for: url, maximumPixelSize: maximumPixelSize)
            }
            imageRequests[cacheKey] = ImageRequest(task: request, waiters: [waiter])
        }
        return try await withTaskCancellationHandler {
            defer { releaseImageWaiter(waiter, key: cacheKey) }
            let image = try await request.value
            try Task.checkCancellation()
            return image
        } onCancel: {
            Task { await self.releaseImageWaiter(waiter, key: cacheKey) }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Used only by the gated UI fixture to start its visible card after all
    /// simulated competing galleries have joined the same image request.
    func fixtureImageWaiterCount(for url: URL) -> Int {
        imageRequests["\(Self.galleryPixelSize):" + url.absoluteString]?.waiters.count ?? 0
    }
    #endif

    private func releaseImageWaiter(_ waiter: UUID, key: String) {
        guard var request = imageRequests[key], request.waiters.remove(waiter) != nil else { return }
        if request.waiters.isEmpty {
            imageRequests[key] = nil
            request.task.cancel()
        } else { imageRequests[key] = request }
    }

    private func fetchImage(for url: URL, maximumPixelSize: Int) async throws -> UIImage {
        try Task.checkCancellation()
        guard allowsOnlinePhotos() else { throw CancellationError() }
        let cacheKey = "\(maximumPixelSize):" + url.absoluteString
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
    private let identifierPrefix: String
    @State private var gallery: [RouteCardGalleryPhoto] = []
    @State private var galleryRoute: TrailRoute?
    @State private var galleryPage: Int?
    @State private var selectedSource: RouteCardGalleryPhoto?

    init(suggestion: RouteSuggestion, researchPresentation: ResearchRoutePresentation?,
         photoService: RouteCardStopPhotoService = .shared,
         onOpen: ((RouteSuggestion) -> Void)? = nil, mediaHeight: CGFloat = 250, identifierPrefix: String = "route.open.") {
        self.suggestion = suggestion
        self.researchPresentation = researchPresentation
        self.photoService = photoService
        self.onOpen = onOpen
        self.mediaHeight = mediaHeight
        self.identifierPrefix = identifierPrefix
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
            .accessibilityIdentifier(identifierPrefix + suggestion.route.id.uuidString)
        }
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: theme.cardShadow, radius: 16, y: 6)
        .task(id: suggestion.route) {
            let route = suggestion.route
            if galleryRoute != route {
                gallery = []
                galleryPage = nil
                galleryRoute = route
            }
            await photoService.loadGalleryUpdates(stops: RouteCardPhotoEligibility.stops(on: route), path: route.path) { loaded in
                guard !Task.isCancelled else { return }
                let selectedID = galleryPage.flatMap { gallery.indices.contains($0) ? gallery[$0].id : nil }
                let merged = RouteCardGalleryPhoto.mergingVisible(gallery, with: loaded, selectedID: selectedID)
                galleryPage = RouteCardGalleryPhoto.remappedPage(galleryPage, from: gallery, to: merged)
                gallery = merged
            }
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
