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

    func testSavedRouteAndPreviewSurviveNewStoreAndCache() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let request = RoutePlanningRequest(routeType: .loop, startQuery: "Offline village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [.viewpoint])
        let route = try BackendDynamicResearchPlanningClient.validate(
            JSONSerialization.data(withJSONObject: WikidataPlanningFixture.envelope(photo: true)),
            request: request, start: Coordinate(latitude: 57.2, longitude: -4.7), end: nil,
            context: .unspecified, now: WikidataPlanningFixture.now).suggestion.route
        let stop = try XCTUnwrap(route.dynamicResearchStops.first)
        let photo = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: stop))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in }
        let item = RouteCardGalleryPhoto(placeName: stop.name, photo: photo, image: image)
        let storeDirectory = root.appendingPathComponent("routes")
        let cacheDirectory = root.appendingPathComponent("previews")
        _ = try await LocalSavedRouteStore(directoryURL: storeDirectory).save(route, at: WikidataPlanningFixture.now)
        await SavedRoutePhotoCache(directory: cacheDirectory).store([item], for: route)
        let saved = try await LocalSavedRouteStore(directoryURL: storeDirectory).load()
        let reopened = try XCTUnwrap(saved.snapshots.first?.route)
        let gallery = await SavedRoutePhotoCache(directory: cacheDirectory).gallery(for: reopened)
        XCTAssertEqual(gallery.first?.placeName, stop.name)
        XCTAssertEqual(gallery.first?.photo.sourceURL, photo.sourceURL)
        XCTAssertEqual(gallery.first?.photo.licence, photo.licence)
        XCTAssertEqual(gallery.first?.photo.author, photo.author)
    }

    func testLRUEvictionKeepsRecentlyViewedRouteAndSharedImage() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var first = TestRouteFixtures.luneburgLoop
        var second = TestRouteFixtures.sunsetRidge
        var third = MockRoutes.harzWeekend
        let stop = stop()
        first.dynamicResearchStops = [stop]; second.dynamicResearchStops = [stop]; third.dynamicResearchStops = [stop]
        let photo = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: stop))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in }
        let item = RouteCardGalleryPhoto(placeName: stop.name, photo: photo, image: image)
        let cache = SavedRoutePhotoCache(directory: directory, entryLimit: 2)
        await cache.store([item], for: first)
        await cache.store([item], for: second)
        _ = await cache.gallery(for: first)
        await cache.store([item], for: third)
        let reopened = SavedRoutePhotoCache(directory: directory, entryLimit: 2)
        let firstGallery = await reopened.gallery(for: first)
        let secondGallery = await reopened.gallery(for: second)
        let thirdGallery = await reopened.gallery(for: third)
        XCTAssertEqual(firstGallery.count, 1)
        XCTAssertTrue(secondGallery.isEmpty)
        XCTAssertEqual(thirdGallery.count, 1)
    }

    func testNearbyCoverCannotBeReplacedByLaterStopInCache() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var route = TestRouteFixtures.luneburgLoop
        let stop = stop(); route.dynamicResearchStops = [stop]
        let photo = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: stop))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in }
        let nearby = RouteCardGalleryPhoto(placeName: nil, photo: photo, image: image)
        let named = RouteCardGalleryPhoto(placeName: stop.name, photo: photo, image: image)
        let cache = SavedRoutePhotoCache(directory: directory)
        await cache.store([nearby, named], for: route)
        let result = await SavedRoutePhotoCache(directory: directory).gallery(for: route)
        XCTAssertTrue(result.isEmpty)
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
