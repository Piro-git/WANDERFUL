import UIKit
import XCTest
@testable import TrailMind

@MainActor
final class SavedRoutePhotoCacheTests: XCTestCase {
    func testReopenSharedImageDeletionAndEvidence() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var first = TestRouteFixtures.luneburgLoop
        first.dynamicResearchStops = [stop()]
        var second = TestRouteFixtures.sunsetRidge
        second.dynamicResearchStops = first.dynamicResearchStops
        let stop = try XCTUnwrap(first.dynamicResearchStops.first)
        let photo = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: stop))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { context in
            UIColor.green.setFill(); context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
        let item = RouteCardGalleryPhoto(placeName: stop.name, photo: photo, image: image)
        let cache = SavedRoutePhotoCache(directory: directory)
        await cache.store([item], for: first)
        await cache.store([item], for: second)
        let reopened = SavedRoutePhotoCache(directory: directory)
        let original = await reopened.gallery(for: first)
        XCTAssertEqual(original.first?.placeName, stop.name)
        XCTAssertEqual(original.first?.photo.author, photo.author)
        XCTAssertEqual(original.first?.photo.licenceURL, photo.licenceURL)
        await reopened.remove(routeID: first.id)
        let deleted = await reopened.gallery(for: first)
        let shared = await reopened.gallery(for: second)
        XCTAssertTrue(deleted.isEmpty)
        XCTAssertEqual(shared.first?.photo.sourceURL, photo.sourceURL)
        second.dynamicResearchStops = []
        let changed = await reopened.gallery(for: second)
        XCTAssertTrue(changed.isEmpty)
    }

    func testCorruptAndBudgetFallback() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: directory.appendingPathComponent("previews.json"))
        var route = TestRouteFixtures.luneburgLoop
        route.dynamicResearchStops = [stop()]
        let photo = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: route.dynamicResearchStops[0]))
        let item = RouteCardGalleryPhoto(placeName: route.dynamicResearchStops[0].name, photo: photo,
            image: UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in })
        let cache = SavedRoutePhotoCache(directory: directory, byteLimit: 0, entryLimit: 0)
        let corrupt = await cache.gallery(for: route)
        XCTAssertTrue(corrupt.isEmpty)
        await cache.store([item], for: route)
        let evicted = await SavedRoutePhotoCache(directory: directory).gallery(for: route)
        XCTAssertTrue(evicted.isEmpty)
    }

    private func stop() -> DynamicResearchStop {
        let source = URL(string: "https://www.openstreetmap.org/node/7")!
        return DynamicResearchStop(id: "osm:node:7", name: "Fixture", category: "peak", wikidataId: "Q42",
            coordinate: .init(latitude: 53.2, longitude: 10.4),
            source: .init(provider: "openstreetmap", url: source, license: "ODbL-1.0",
                attribution: "© OpenStreetMap contributors", version: 1, updatedAt: "2026-09-29T00:00:00Z",
                retrievedAt: "2026-09-29T00:00:00Z", snapshotAt: "2026-09-29T00:00:00Z"),
            photo: .init(url: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/Example.jpg/480px-Example.jpg")!,
                sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Example.jpg")!, license: "CC BY 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0/")!, credit: "Fixture author",
                placeSourceURL: URL(string: "https://www.wikidata.org/wiki/Q42")!))
    }
}
