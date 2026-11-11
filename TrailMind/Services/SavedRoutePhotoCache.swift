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
        guard let data = try? Data(contentsOf: file), data.count <= max(byteLimit * 2, 1_000_000),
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

    private func evidenceKey(_ stops: [DynamicResearchStop]) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(stops) else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func gallery(for route: TrailRoute) async -> [RouteCardGalleryPhoto] {
        let stops = await MainActor.run { RouteCardPhotoEligibility.stops(on: route) }
        guard let evidence = evidenceKey(stops) else { return [] }
        var value = read()
        let routeKey = route.id.uuidString
        guard let entry = value.routes[routeKey], entry.evidenceKey == evidence else { return [] }
        var photos: [RouteCardGalleryPhoto] = []
        for reference in entry.references {
            guard let stop = stops.first(where: { $0.id == reference.stopID }),
                  let photo = await MainActor.run(body: { CommonsRoutePhotoGalleryModel.storedPhoto(for: stop) }),
                  reference.imageKey == imageKey(photo),
                  let cached = value.images[reference.imageKey], cached.data.count <= 300_000,
                  digest(cached.data) == cached.digest,
                  let source = CGImageSourceCreateWithData(cached.data as CFData, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 600, height <= 600,
                  let image = UIImage(data: cached.data) else { return [] }
            photos.append(RouteCardGalleryPhoto(placeName: stop.name, photo: photo, image: image))
        }
        guard !removedRouteIDs.contains(route.id),
              var current = read().routes[routeKey], current.evidenceKey == evidence else { return [] }
        current.accessedAt = Date()
        value = read()
        value.routes[routeKey] = current
        write(value)
        return photos
    }

    func store(_ gallery: [RouteCardGalleryPhoto], for route: TrailRoute) async {
        guard !Task.isCancelled, !removedRouteIDs.contains(route.id) else { return }
        let stops = await MainActor.run { RouteCardPhotoEligibility.stops(on: route) }
        guard let evidence = evidenceKey(stops) else { return }
        var newImages: [String: CachedImage] = [:]
        var references: [Reference] = []
        for item in gallery {
            guard !Task.isCancelled, !item.photo.isArchivePreview, let stop = stops.first(where: { $0.id == item.photo.stopID }),
                  let stored = await MainActor.run(body: { CommonsRoutePhotoGalleryModel.storedPhoto(for: stop) }),
                  item.placeName == stop.name, stored.imageURL == item.photo.imageURL,
                  stored.sourceURL == item.photo.sourceURL, stored.licence == item.photo.licence,
                  stored.licenceURL == item.photo.licenceURL, stored.author == item.photo.author,
                  let data = thumbnail(item.image), data.count <= 300_000 else { continue }
            let key = imageKey(stored)
            newImages[key] = CachedImage(data: data, digest: digest(data))
            references.append(Reference(stopID: stop.id, imageKey: key))
        }
        guard !Task.isCancelled, !removedRouteIDs.contains(route.id) else { return }
        // Do not replace a usable offline cache with an empty failed download.
        guard let cover = gallery.first, let first = references.first,
              let coverStop = stops.first(where: { $0.id == first.stopID }),
              cover.placeName == coverStop.name,
              first.imageKey == imageKey(cover.photo), first.stopID == cover.photo.stopID else { return }
        var value = read()
        value.images.merge(newImages) { _, new in new }
        value.routes[route.id.uuidString] = RouteEntry(evidenceKey: evidence, references: references, accessedAt: Date())
        prune(&value)
        write(value)
    }

    func activate(routeID: UUID) { removedRouteIDs.remove(routeID) }

    func remove(routeID: UUID) {
        removedRouteIDs.insert(routeID)
        var value = read()
        value.routes.removeValue(forKey: routeID.uuidString)
        prune(&value)
        write(value)
    }

    func removeAll(routeIDs: [UUID]) {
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
