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
        let token1102 = await cache.beginRequest(routeID: first.id)
        await cache.store([item], for: first, request: try XCTUnwrap(token1102))
        let token1217 = await cache.beginRequest(routeID: second.id)
        await cache.store([item], for: second, request: try XCTUnwrap(token1217))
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
        let token3092 = await cache.beginRequest(routeID: route.id)
        await cache.store([item], for: route, request: try XCTUnwrap(token3092))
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
        let cache = SavedRoutePhotoCache(directory: cacheDirectory)
        let pendingToken = await cache.beginRequest(routeID: route.id)
        let requestToken = try XCTUnwrap(pendingToken)
        await cache.store([item], for: route, request: requestToken)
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
        let token6458 = await cache.beginRequest(routeID: first.id)
        await cache.store([item], for: first, request: try XCTUnwrap(token6458))
        let token6573 = await cache.beginRequest(routeID: second.id)
        await cache.store([item], for: second, request: try XCTUnwrap(token6573))
        _ = await cache.gallery(for: first)
        let token6734 = await cache.beginRequest(routeID: third.id)
        await cache.store([item], for: third, request: try XCTUnwrap(token6734))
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
        let token8052 = await cache.beginRequest(routeID: route.id)
        await cache.store([nearby, named], for: route, request: try XCTUnwrap(token8052))
        let result = await SavedRoutePhotoCache(directory: directory).gallery(for: route)
        XCTAssertTrue(result.isEmpty)
    }

    func testResolverAndNearbyAndArchiveSurviveFreshCache() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = stop()
        let resolvedStop = DynamicResearchStop(id: original.id, name: original.name, category: original.category,
            wikidataId: original.wikidataId, coordinate: original.coordinate, source: original.source, photo: nil)
        var route = TestRouteFixtures.luneburgLoop
        route.dynamicResearchStops = [resolvedStop]
        let saved = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: original))
        let resolved = CommonsRoutePhoto(stopID: resolvedStop.id, wikidataID: resolvedStop.wikidataId,
            imageURL: saved.imageURL, sourceURL: saved.sourceURL, licence: saved.licence,
            licenceURL: saved.licenceURL, author: saved.author, retrievedAt: Date(), originalMedia: .archivePreview)
        let nearby = CommonsRoutePhoto(stopID: "nearby", wikidataID: nil,
            imageURL: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/b/b2/Nearby.jpg/480px-Nearby.jpg")!,
            sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Nearby.jpg")!, licence: saved.licence,
            licenceURL: saved.licenceURL, author: saved.author, retrievedAt: Date(), originalMedia: .raster)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in }
        let pages = [RouteCardGalleryPhoto(placeName: nil, photo: nearby, image: image),
                     RouteCardGalleryPhoto(placeName: resolvedStop.name, photo: resolved, image: image)]
        let cache = SavedRoutePhotoCache(directory: directory)
        let token = await cache.beginRequest(routeID: route.id)
        await cache.store(pages, for: route, request: try XCTUnwrap(token))
        let reopened = await SavedRoutePhotoCache(directory: directory).gallery(for: route)
        XCTAssertEqual(reopened.count, 2)
        XCTAssertNil(reopened.first?.placeName)
        XCTAssertEqual(reopened.last?.placeName, resolvedStop.name)
        XCTAssertEqual(reopened.last?.photo.originalMedia, .archivePreview)
        XCTAssertEqual(reopened.first?.photo.licenceURL, saved.licenceURL)
        XCTAssertEqual(reopened.last?.photo.author, saved.author)
        var different = TestRouteFixtures.sunsetRidge
        different.dynamicResearchStops = [resolvedStop]
        let other = await SavedRoutePhotoCache(directory: directory).gallery(for: different)
        XCTAssertTrue(other.isEmpty)
    }

    func testLoaderResultsReopenOfflineWithFreshCacheAndService() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var route = TestRouteFixtures.luneburgLoop
        let original = stop(), point = try XCTUnwrap(route.path.first)
        let archiveStop = DynamicResearchStop(id: original.id, name: original.name, category: original.category,
            wikidataId: nil, commonsFile: "Archive.tif", coordinate: .init(latitude: point.latitude, longitude: point.longitude),
            source: original.source, photo: nil)
        route.dynamicResearchStops = [archiveStop]
        SavedPhotoFixtureProtocol.image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { _ in }
        SavedPhotoFixtureProtocol.latitude = point.latitude; SavedPhotoFixtureProtocol.longitude = point.longitude
        SavedPhotoFixtureProtocol.offline = false; SavedPhotoFixtureProtocol.count = 0
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SavedPhotoFixtureProtocol.self]
        let session = URLSession(configuration: config)
        let service = RouteCardStopPhotoService(resolver: WikimediaCommonsPhotoResolver(session: session, allowsOnlinePhotos: { true }),
            nearbySearch: WikimediaCommonsNearbyPhotoSearch(session: session, retryDelays: [], allowsOnlinePhotos: { true }),
            session: session, allowsOnlinePhotos: { true })
        let loaded = await service.loadGallery(stops: RouteCardPhotoEligibility.stops(on: route), path: route.path)
        XCTAssertEqual(loaded.count, 2)
        XCTAssertNil(loaded.first?.placeName)
        XCTAssertEqual(loaded.last?.photo.originalMedia, .archivePreview)
        let cache = SavedRoutePhotoCache(directory: directory)
        let token = await cache.beginRequest(routeID: route.id)
        await cache.store(loaded, for: route, request: try XCTUnwrap(token))
        SavedPhotoFixtureProtocol.offline = true; SavedPhotoFixtureProtocol.count = 0
        let freshSession = URLSession(configuration: config)
        let freshService = RouteCardStopPhotoService(resolver: WikimediaCommonsPhotoResolver(session: freshSession, allowsOnlinePhotos: { true }),
            nearbySearch: WikimediaCommonsNearbyPhotoSearch(session: freshSession, retryDelays: [], allowsOnlinePhotos: { true }),
            session: freshSession, allowsOnlinePhotos: { true })
        let reopened = await SavedRoutePhotoCache(directory: directory).gallery(for: route)
        let displayed = reopened.isEmpty ? await freshService.loadGallery(stops: route.dynamicResearchStops, path: route.path) : reopened
        XCTAssertEqual(displayed.count, 2)
        XCTAssertNil(displayed.first?.placeName)
        XCTAssertEqual(displayed.last?.placeName, archiveStop.name)
        XCTAssertEqual(displayed.last?.photo.originalMedia, .archivePreview)
        XCTAssertEqual(SavedPhotoFixtureProtocol.count, 0)
    }

    func testPrimaryAndVariantUseIndependentRouteEntries() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-variants-offline.json")
        let request = RoutePlanningRequest(routeType: .loop, startQuery: "Offline village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [])
        let planned = try BackendDynamicResearchPlanningClient.validate(Data(contentsOf: fixture), request: request,
            start: Coordinate(latitude: 57.2, longitude: -4.7), end: nil, context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: true)
        var primary = planned.suggestion.route
        var variant = try XCTUnwrap(planned.alternatives.first?.route)
        XCTAssertNotEqual(primary.id, variant.id)
        XCTAssertNotNil(variant.researchVariant)
        let stop = stop()
        primary.dynamicResearchStops = [stop]; variant.dynamicResearchStops = [stop]
        let photo = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: stop))
        let item = RouteCardGalleryPhoto(placeName: stop.name, photo: photo,
            image: UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in })
        let cache = SavedRoutePhotoCache(directory: directory)
        let primaryToken = await cache.beginRequest(routeID: primary.id)
        await cache.store([item], for: primary, request: try XCTUnwrap(primaryToken))
        let variantBefore = await cache.gallery(for: variant)
        XCTAssertTrue(variantBefore.isEmpty)
        let variantToken = await cache.beginRequest(routeID: variant.id)
        await cache.store([item], for: variant, request: try XCTUnwrap(variantToken))
        await cache.remove(routeID: primary.id)
        let surviving = await SavedRoutePhotoCache(directory: directory).gallery(for: variant)
        XCTAssertEqual(surviving.first?.photo.sourceURL, photo.sourceURL)
    }

    func testDeleteResaveAndRemoveAllRejectOldRequest() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var route = TestRouteFixtures.luneburgLoop
        route.dynamicResearchStops = [stop()]
        let stop = route.dynamicResearchStops[0]
        let photo = try XCTUnwrap(CommonsRoutePhotoGalleryModel.storedPhoto(for: stop))
        let item = RouteCardGalleryPhoto(placeName: stop.name, photo: photo,
            image: UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in })
        let cache = SavedRoutePhotoCache(directory: directory)
        let previousValue = await cache.beginRequest(routeID: route.id)
        let previous = try XCTUnwrap(previousValue)
        await cache.remove(routeID: route.id)
        await cache.activate(routeID: route.id)
        await cache.store([item], for: route, request: previous)
        var gallery = await cache.gallery(for: route)
        XCTAssertTrue(gallery.isEmpty)
        let currentValue = await cache.beginRequest(routeID: route.id)
        let current = try XCTUnwrap(currentValue)
        await cache.removeAll(routeIDs: [route.id])
        await cache.activate(routeID: route.id)
        await cache.store([item], for: route, request: current)
        gallery = await SavedRoutePhotoCache(directory: directory).gallery(for: route)
        XCTAssertTrue(gallery.isEmpty)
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

private nonisolated final class SavedPhotoFixtureProtocol: URLProtocol {
    nonisolated(unsafe) static var image = Data()
    nonisolated(unsafe) static var latitude = 0.0
    nonisolated(unsafe) static var longitude = 0.0
    nonisolated(unsafe) static var offline = false
    nonisolated(unsafe) static var count = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.count += 1
        guard !Self.offline, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return
        }
        let body: Data
        let mime: String
        if url.host == "commons.wikimedia.org" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let named = items.contains { $0.name == "titles" }
            let name = named ? "Archive.tif" : "Nearby.jpg"
            let info: [String: Any] = ["mime": named ? "image/tiff" : "image/jpeg",
                "thumbmime": named ? "image/png" : "image/jpeg", "width": 2400, "height": 1600,
                "thumburl": "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/\(name)/1280px-\(name).png",
                "descriptionurl": "https://commons.wikimedia.org/wiki/File:\(name)",
                "extmetadata": ["LicenseShortName": ["value": "CC BY 4.0"],
                    "LicenseUrl": ["value": "https://creativecommons.org/licenses/by/4.0/"],
                    "Artist": ["value": "Synthetic fixture author"]]]
            var page: [String: Any] = ["title": "File:" + name, "imageinfo": [info]]
            if !named { page["coordinates"] = [["lat": Self.latitude, "lon": Self.longitude, "primary": true, "globe": "earth"]] }
            let pages: Any = named ? ["7": page] : [page]
            body = try! JSONSerialization.data(withJSONObject: ["query": ["pages": pages]])
            mime = "application/json"
        } else { body = Self.image; mime = "image/png" }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": mime])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
