import CryptoKit
import Foundation
import ImageIO
import UIKit

/// Disposable thumbnails only. The saved route remains the authority for stop
/// identity and attribution; the cache never supplies either on its own.
actor SavedRoutePhotoCache {
    static let shared = SavedRoutePhotoCache()
    private struct Reference: Codable {
        let stopID: String
        let imageKey: String
        let nearby: Bool
        let wikidataID: String?
        let imageURL: URL
        let sourceURL: URL
        let licence: String
        let licenceURL: URL
        let author: String
        let retrievedAt: Date
        let media: String

        init(item: RouteCardGalleryPhoto, imageKey: String) {
            let photo = item.photo
            stopID = photo.stopID; self.imageKey = imageKey; nearby = item.placeName == nil
            wikidataID = photo.wikidataID; imageURL = photo.imageURL; sourceURL = photo.sourceURL
            licence = photo.licence; licenceURL = photo.licenceURL; author = photo.author
            retrievedAt = photo.retrievedAt
            switch photo.originalMedia {
            case .raster: media = "raster"
            case .archivePreview: media = "archive"
            case .unspecified: media = "unspecified"
            }
        }
    }
    private struct RouteEntry: Codable {
        let evidenceKey: String
        var references: [Reference]
        var accessedAt: Date
    }
    private struct CachedImage: Codable {
        let data: Data
        let digest: String
    }
    private struct Index: Codable {
        var routes: [String: RouteEntry] = [:]
        var images: [String: CachedImage] = [:]
    }
    private let directory: URL
    private let byteLimit: Int
    private let entryLimit: Int
    private var index: Index?
    private var generations: [UUID: UUID] = [:]
    private var removedRouteIDs: Set<UUID> = []

    init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("SavedRoutePhotoPreviews", isDirectory: true),
         byteLimit: Int = 8_000_000, entryLimit: Int = 60) {
        self.directory = directory
        self.byteLimit = max(0, byteLimit)
        self.entryLimit = max(0, entryLimit)
    }

    private var file: URL { directory.appendingPathComponent("previews.json") }

    private func read() -> Index {
        if let index { return index }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let size = attributes[.size] as? NSNumber, size.int64Value <= Int64(max(byteLimit * 2, 1_000_000)),
              let data = try? Data(contentsOf: file), data.count <= max(byteLimit * 2, 1_000_000),
              let decoded = try? JSONDecoder().decode(Index.self, from: data) else {
            index = Index()
            return Index()
        }
        index = decoded
        return decoded
    }

    private func write(_ value: Index) {
        index = value
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var url = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            try JSONEncoder().encode(value).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // Preview storage is optional and must never make a saved route unreadable.
        }
    }

    private func evidenceKey(_ stops: [DynamicResearchStop], route: TrailRoute) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let stopData = try? encoder.encode(stops),
              let pathData = try? encoder.encode(route.path.map { [$0.latitude, $0.longitude] }) else { return nil }
        return digest(stopData + pathData)
    }

    /// A request token is invalidated on deletion and again on re-saving the same UUID.
    func beginRequest(routeID: UUID) -> UUID? {
        guard !removedRouteIDs.contains(routeID) else { return nil }
        if let generation = generations[routeID] { return generation }
        let generation = UUID()
        generations[routeID] = generation
        return generation
    }

    private func photo(_ ref: Reference, stops: [DynamicResearchStop], route: TrailRoute) -> (placeName: String?, photo: CommonsRoutePhoto)? {
        let resolver = WikimediaCommonsPhotoResolver.self
        let file = String(ref.sourceURL.lastPathComponent.dropFirst(5))
        guard resolver.isCommonsFileURL(ref.sourceURL), ref.sourceURL.lastPathComponent.hasPrefix("File:"),
              resolver.isSafeFileName(file),
              resolver.isTrustedMediaURL(ref.imageURL), resolver.mediaURL(ref.imageURL, matches: file),
              !ref.author.isEmpty, ref.author.count <= 500, resolver.cleanCredit(ref.author) == ref.author,
              (ref.nearby ? WikimediaCommonsNearbyPhotoSearch.acceptedLicences[ref.licence] : resolver.acceptedLicences[ref.licence]) == ref.licenceURL.absoluteString ||
                (!ref.nearby && resolver.publicDomainLicences.contains(ref.licence) && ref.licenceURL == ref.sourceURL)
        else { return nil }
        let original: CommonsRoutePhoto.OriginalMedia
        switch ref.media {
        case "raster": original = .raster
        case "archive" where !ref.nearby: original = .archivePreview
        case "unspecified" where !ref.nearby: original = .unspecified
        default: return nil
        }
        let name: String?
        if ref.nearby {
            guard ref.stopID == "nearby", ref.wikidataID == nil, route.path.count >= 2,
                  route.path.allSatisfy({ $0.latitude.isFinite && $0.longitude.isFinite && abs($0.latitude) <= 90 && abs($0.longitude) <= 180 }) else { return nil }
            name = nil
        } else {
            guard let stop = stops.first(where: { $0.id == ref.stopID }) else { return nil }
            let wikiMatches = stop.wikidataId?.range(of: "^Q[1-9][0-9]*$", options: .regularExpression) != nil && stop.wikidataId == ref.wikidataID
            let fileMatches = stop.commonsFile.map { $0.replacingOccurrences(of: "_", with: " ") == file.replacingOccurrences(of: "_", with: " ") } ?? false
            let savedMatches = stop.photo.map { $0.url == ref.imageURL && $0.sourceURL == ref.sourceURL &&
                $0.license == ref.licence && $0.licenseURL == ref.licenceURL && $0.credit == ref.author } ?? false
            guard stop.photo != nil ? (savedMatches && ref.wikidataID == stop.wikidataId) :
                (wikiMatches || (ref.wikidataID == nil && fileMatches)) else { return nil }
            name = stop.name
        }
        let photo = CommonsRoutePhoto(stopID: ref.stopID, wikidataID: ref.wikidataID, imageURL: ref.imageURL,
            sourceURL: ref.sourceURL, licence: ref.licence, licenceURL: ref.licenceURL, author: ref.author,
            retrievedAt: ref.retrievedAt, originalMedia: original)
        guard imageKey(photo) == ref.imageKey else { return nil }
        return (placeName: name, photo: photo)
    }

    func gallery(for route: TrailRoute, request: UUID? = nil) async -> [RouteCardGalleryPhoto] {
        let stops = await MainActor.run { RouteCardPhotoEligibility.stops(on: route) }
        guard let evidence = evidenceKey(stops, route: route) else { return [] }
        var value = read()
        let routeKey = route.id.uuidString
        guard let entry = value.routes[routeKey], entry.evidenceKey == evidence else { return [] }
        var photos: [RouteCardGalleryPhoto] = []
        for reference in entry.references {
            guard let verified = photo(reference, stops: stops, route: route),
                  let cached = value.images[reference.imageKey], cached.data.count <= 300_000,
                  digest(cached.data) == cached.digest,
                  let source = CGImageSourceCreateWithData(cached.data as CFData, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 600, height <= 600,
                  let image = UIImage(data: cached.data) else { return [] }
            photos.append(RouteCardGalleryPhoto(placeName: verified.placeName, photo: verified.photo, image: image))
        }
        guard !Task.isCancelled, !removedRouteIDs.contains(route.id),
              request == nil || generations[route.id] == request,
              Set(photos.map(\.id)).count == photos.count,
              !(photos.first?.photo.isArchivePreview == true && photos.contains(where: { !$0.photo.isArchivePreview })),
              var current = read().routes[routeKey], current.evidenceKey == evidence else { return [] }
        current.accessedAt = Date()
        value = read()
        value.routes[routeKey] = current
        write(value)
        return photos
    }

    func store(_ gallery: [RouteCardGalleryPhoto], for route: TrailRoute, request: UUID) async {
        guard !Task.isCancelled, !removedRouteIDs.contains(route.id), generations[route.id] == request else { return }
        let stops = await MainActor.run { RouteCardPhotoEligibility.stops(on: route) }
        guard let evidence = evidenceKey(stops, route: route) else { return }
        var newImages: [String: CachedImage] = [:]
        var references: [Reference] = []
        for item in gallery {
            guard !Task.isCancelled, let data = thumbnail(item.image), data.count <= 300_000 else { return }
            let key = imageKey(item.photo)
            let reference = Reference(item: item, imageKey: key)
            guard let verified = photo(reference, stops: stops, route: route), verified.placeName == item.placeName else { return }
            newImages[key] = CachedImage(data: data, digest: digest(data))
            references.append(reference)
        }
        guard !Task.isCancelled, !removedRouteIDs.contains(route.id), generations[route.id] == request,
              !references.isEmpty, Set(gallery.map(\.id)).count == gallery.count else { return }
        // Preserve ordering: archive previews may only follow ordinary photos unless all are archives.
        if let first = references.first, first.media == "archive", references.contains(where: { $0.media != "archive" }) { return }
        var value = read()
        value.images.merge(newImages) { _, new in new }
        value.routes[route.id.uuidString] = RouteEntry(evidenceKey: evidence, references: references, accessedAt: Date())
        prune(&value)
        write(value)
    }

    func activate(routeID: UUID) {
        generations[routeID] = UUID()
        removedRouteIDs.remove(routeID)
    }

    func remove(routeID: UUID) {
        generations[routeID] = UUID()
        removedRouteIDs.insert(routeID)
        var value = read()
        value.routes.removeValue(forKey: routeID.uuidString)
        prune(&value)
        write(value)
    }

    func removeAll(routeIDs: [UUID]) {
        for id in routeIDs { generations[id] = UUID() }
        removedRouteIDs.formUnion(routeIDs)
        index = Index()
        try? FileManager.default.removeItem(at: directory)
    }

    private func prune(_ value: inout Index) {
        func removeUnused() {
            let used = Set(value.routes.values.flatMap { $0.references.map(\.imageKey) })
            value.images = value.images.filter { used.contains($0.key) }
        }
        removeUnused()
        while value.routes.count > entryLimit || value.images.count > entryLimit ||
                ((try? JSONEncoder().encode(value).count) ?? Int.max) > byteLimit {
            guard let oldest = value.routes.min(by: { $0.value.accessedAt < $1.value.accessedAt })?.key else { break }
            value.routes.removeValue(forKey: oldest)
            removeUnused()
        }
    }

    private func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func imageKey(_ photo: CommonsRoutePhoto) -> String {
        let text = [photo.imageURL.absoluteString, photo.sourceURL.absoluteString, photo.licence,
                    photo.licenceURL.absoluteString, photo.author].joined(separator: "\n")
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func thumbnail(_ image: UIImage) -> Data? {
        guard let data = image.jpegData(compressionQuality: 0.8),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let resized = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 600
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: resized).jpegData(compressionQuality: 0.72)
    }
}
