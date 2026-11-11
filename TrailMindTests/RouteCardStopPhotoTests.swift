import XCTest
import UIKit
@testable import TrailMind

@MainActor
final class RouteCardStopPhotoTests: XCTestCase {
    override func setUp() {
        RouteCardImageURLProtocol.responseData = Data()
        RouteCardImageURLProtocol.requestCount = 0
        RouteCardImageURLProtocol.headers = ["Content-Type": "image/png"]
        RouteCardImageURLProtocol.status = 200
        RouteCardImageURLProtocol.failure = nil
        RouteCardImageURLProtocol.handler = nil
    }

    func testOversizedAndWrongTypeResponsesKeepMapFallback() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RouteCardImageURLProtocol.self]
        for headers in [
            ["Content-Type": "image/png", "Content-Length": "5000001"],
            ["Content-Type": "text/html"]
        ] {
            RouteCardImageURLProtocol.headers = headers
            RouteCardImageURLProtocol.responseData = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { _ in }
            let service = RouteCardStopPhotoService(session: URLSession(configuration: config))
            let result = await service.load(stops: [stop(id: "osm:node:7", latitude: 53.2, longitude: 10.4)])
            XCTAssertNil(result)
        }
    }

    func testOfflineAndHTTPFailureKeepMapFallbackAndAreRetried() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RouteCardImageURLProtocol.self]
        let service = RouteCardStopPhotoService(session: URLSession(configuration: config))
        let stops = [stop(id: "osm:node:7", latitude: 53.2, longitude: 10.4)]
        RouteCardImageURLProtocol.failure = URLError(.notConnectedToInternet)
        let offline = await service.load(stops: stops)
        XCTAssertNil(offline)
        RouteCardImageURLProtocol.failure = nil
        RouteCardImageURLProtocol.status = 503
        let serverFailure = await service.load(stops: stops)
        XCTAssertNil(serverFailure)
        RouteCardImageURLProtocol.status = 200
        RouteCardImageURLProtocol.responseData = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { _ in }
        let retry = await service.load(stops: stops)
        XCTAssertNotNil(retry)
        XCTAssertEqual(RouteCardImageURLProtocol.requestCount, 3)
    }

    func testAcceptedListedStopPhotoIdentityDoesNotDependOnCentreProximity() throws {
        var route = TestRouteFixtures.luneburgLoop
        let point = try XCTUnwrap(route.path.first)
        let accepted = stop(id: "osm:node:7", latitude: point.latitude, longitude: point.longitude)
        let distant = stop(id: "osm:node:8", latitude: -33.86, longitude: 151.21)
        let badPhoto = DynamicResearchStop.Photo(
            url: accepted.photo!.url, sourceURL: accepted.photo!.sourceURL,
            license: accepted.photo!.license, licenseURL: accepted.photo!.licenseURL,
            credit: "", placeSourceURL: accepted.photo!.placeSourceURL
        )
        let corrupt = stop(id: "osm:node:9", latitude: point.latitude, longitude: point.longitude, photo: badPhoto)
        route.dynamicResearchStops = [distant, corrupt, accepted]

        XCTAssertEqual(RouteCardPhotoEligibility.stops(on: route).map(\.id), [distant.id, accepted.id])
        route.dynamicResearchStops = []
        XCTAssertTrue(RouteCardPhotoEligibility.stops(on: route).isEmpty)
    }

    func testMapStopsUseSourcedCoordinatesAndPreserveListNumbersAcrossMissingCoordinates() {
        var route = TestRouteFixtures.luneburgLoop
        let first = stop(id: "osm:node:7", latitude: 53.2, longitude: 10.4)
        let missing = stop(id: "osm:node:8", latitude: .nan, longitude: .nan)
        let third = stop(id: "osm:node:9", latitude: 53.3, longitude: 10.5)
        route.dynamicResearchStops = [first, missing, third]
        let markers = RouteMapStop.stops(on: route)
        XCTAssertEqual(markers.map(\.number), [1, 3])
        XCTAssertEqual(markers.map(\.coordinate), [first.coordinate, third.coordinate])
        XCTAssertEqual(RouteCardPhotoEligibility.stops(on: route).map(\.id), [first.id, third.id])
    }

    func testVerifiedListedPhotoBeyondOldProximityGateIsLoadedAndNamed() async throws {
        var route = TestRouteFixtures.luneburgLoop
        let point = try XCTUnwrap(route.path.first)
        let northOfRoute = try XCTUnwrap(route.path.map(\.latitude).max()) + 0.002
        let accepted = stop(id: "osm:node:7", latitude: northOfRoute, longitude: point.longitude)
        XCTAssertFalse(RouteCardPhotoEligibility.isOnRoute(accepted.coordinate, path: route.path))
        route.dynamicResearchStops = [accepted]
        RouteCardImageURLProtocol.responseData = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { _ in }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RouteCardImageURLProtocol.self]
        let service = RouteCardStopPhotoService(nearbySearch: nil, session: URLSession(configuration: config))
        let gallery = await service.loadGallery(stops: RouteCardPhotoEligibility.stops(on: route), path: route.path, includesNearby: false)
        XCTAssertEqual(gallery.map(\.placeName), [accepted.name])
        XCTAssertEqual(gallery.first?.photo.sourceURL, accepted.photo?.sourceURL)
        XCTAssertEqual(gallery.first?.photo.author, accepted.photo?.credit)
    }

    func testStopWithoutIdentityReferenceOrPhotoDoesNotInventAnImage() async {
        let original = stop(id: "osm:node:7", latitude: 53.2, longitude: 10.4)
        let noPhoto = DynamicResearchStop(id: original.id, name: original.name, category: original.category,
            wikidataId: nil, coordinate: original.coordinate, source: original.source, photo: nil)
        let service = RouteCardStopPhotoService(nearbySearch: nil)
        let gallery = await service.loadGallery(stops: [noPhoto], path: [], includesNearby: false)
        XCTAssertTrue(gallery.isEmpty)
    }

    func testSnapshotKeyChangesWhenStopEvidenceChanges() {
        let id = UUID()
        let marker = RouteMapStop(id: "osm:node:7", number: 1, name: "Fixture", coordinate: .init(latitude: 53.2, longitude: 10.4))
        let before = RouteMapSnapshotRequest.Key(routeID: id, width: 400, height: 250, isDark: false)
        let after = RouteMapSnapshotRequest.Key(routeID: id, width: 400, height: 250, isDark: false, stops: [marker])
        XCTAssertNotEqual(before, after)
    }

    func testSparseSegmentMidpointIsAcceptedButAnOffRouteStopIsNot() {
        let path = [GeoPoint(latitude: 0, longitude: 0), GeoPoint(latitude: 0, longitude: 0.02)]
        XCTAssertTrue(RouteCardPhotoEligibility.isOnRoute(
            .init(latitude: 0, longitude: 0.01), path: path
        ))
        XCTAssertFalse(RouteCardPhotoEligibility.isOnRoute(
            .init(latitude: 0.002, longitude: 0.01), path: path
        ))
    }

    func testSparseSegmentAcrossDateLineAndAtHighLatitude() {
        let dateLine = [GeoPoint(latitude: 0, longitude: 179.99), GeoPoint(latitude: 0, longitude: -179.99)]
        XCTAssertTrue(RouteCardPhotoEligibility.isOnRoute(
            .init(latitude: 0, longitude: 180), path: dateLine
        ))
        XCTAssertFalse(RouteCardPhotoEligibility.isOnRoute(
            .init(latitude: 0.002, longitude: 180), path: dateLine
        ))

        let highLatitude = [GeoPoint(latitude: 80, longitude: 0), GeoPoint(latitude: 80, longitude: 0.02)]
        XCTAssertTrue(RouteCardPhotoEligibility.isOnRoute(
            .init(latitude: 80, longitude: 0.01), path: highLatitude
        ))
        XCTAssertFalse(RouteCardPhotoEligibility.isOnRoute(
            .init(latitude: 80.002, longitude: 0.01), path: highLatitude
        ))
    }

    func testOneValidatedThumbnailIsDecodedAndCachedAcrossCards() async throws {
        let protocolClass = RouteCardImageURLProtocol.self
        protocolClass.responseData = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { context in
            UIColor.systemGreen.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        protocolClass.requestCount = 0
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [protocolClass]
        let service = RouteCardStopPhotoService(session: URLSession(configuration: config))
        let first = stop(id: "osm:node:7", latitude: 53.2, longitude: 10.4)
        let second = stop(id: "osm:node:8", latitude: 53.2, longitude: 10.4)

        let firstImage = await service.load(stops: [first])
        let secondImage = await service.load(stops: [second])
        XCTAssertEqual(firstImage?.stopName, first.name)
        XCTAssertEqual(secondImage?.stopName, second.name)
        XCTAssertEqual(protocolClass.requestCount, 1)
    }

    func testInvalidImageBytesLeaveMapFallback() async {
        RouteCardImageURLProtocol.responseData = Data("invalid image".utf8)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RouteCardImageURLProtocol.self]
        let service = RouteCardStopPhotoService(session: URLSession(configuration: config))

        let result = await service.load(stops: [stop(id: "osm:node:7", latitude: 53.2, longitude: 10.4)])
        XCTAssertNil(result)
    }

    func testArchivePreviewsFollowRasterPhotosStablyButStripKeepsStopOrder() async throws {
        let (service, stops) = galleryFixture([
            ("ArchiveA.tif", "image/tiff"), ("PhotoB.jpg", "image/jpeg"),
            ("ArchiveC.svg", "image/svg+xml"), ("PhotoD.webp", "image/webp")
        ])
        let gallery = await service.loadGallery(stops: stops, path: [], includesNearby: false)
        XCTAssertEqual(gallery.map(\.placeName), ["PhotoB.jpg", "PhotoD.webp", "ArchiveA.tif", "ArchiveC.svg"])
        XCTAssertEqual(gallery.map(\.photo.isArchivePreview), [false, false, true, true])
        let strip = await service.loadGallery(stops: stops, path: [], includesNearby: false, order: .stopOrder)
        XCTAssertEqual(strip.map(\.placeName), stops.map(\.name))
        let cover = await service.load(stops: stops)
        XCTAssertEqual(cover?.stopName, "PhotoB.jpg")
    }

    func testArchiveDoesNotFillCoverLimitBeforeLaterRasterStop() async {
        let (service, stops) = galleryFixture([("Archive.tif", "image/tiff"), ("Photo.jpg", "image/jpeg")])
        let gallery = await service.loadGallery(stops: stops, path: [], limit: 1, includesNearby: false)
        XCTAssertEqual(gallery.map(\.placeName), ["Photo.jpg"])
    }

    func testArchiveRemainsTheLastPageWhenOrdinaryCandidatesFillTheLimit() async {
        let (service, stops) = galleryFixture([
            ("Archive.tif", "image/tiff"), ("PhotoB.jpg", "image/jpeg"), ("PhotoD.jpg", "image/jpeg")
        ])
        let gallery = await service.loadGallery(stops: stops, path: [], limit: 2, includesNearby: false)
        XCTAssertEqual(gallery.map(\.placeName), ["PhotoB.jpg", "Archive.tif"])
    }

    func testArchiveOnlyAndFailedRasterStillProvideAnImage() async {
        let (service, stops) = galleryFixture([("Archive.pdf", "application/pdf"), ("Photo.jpg", "image/jpeg")],
                                             corruptImages: ["Photo.jpg"])
        let gallery = await service.loadGallery(stops: stops, path: [], includesNearby: false)
        XCTAssertEqual(gallery.map(\.placeName), ["Archive.pdf"])
        let cover = await service.load(stops: stops)
        XCTAssertEqual(cover?.stopName, "Archive.pdf")
        let onlyArchive = await service.loadGallery(stops: [stops[0]], path: [], includesNearby: false)
        XCTAssertEqual(onlyArchive.map(\.placeName), ["Archive.pdf"])
    }

    func testNearbyRasterLeadsAnArchiveWithoutClaimingTheStopName() async {
        let (service, stops) = galleryFixture([("Archive.tif", "image/tiff")], includesNearby: true)
        let gallery = await service.loadGallery(stops: stops, path: [], limit: 2)
        XCTAssertEqual(gallery.count, 2)
        XCTAssertNil(gallery.first?.placeName)
        XCTAssertEqual(gallery.first?.photo.originalMedia, .raster)
        XCTAssertEqual(gallery.last?.placeName, "Archive.tif")
    }

    /// Synthetic exact Commons metadata and decoded image bytes, never a live search.
    private func galleryFixture(_ media: [(String, String)], corruptImages: Set<String> = [],
                                includesNearby: Bool = false) -> (RouteCardStopPhotoService, [DynamicResearchStop]) {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).pngData { _ in }
        RouteCardImageURLProtocol.handler = { request in
            guard request.url?.host == "commons.wikimedia.org" else {
                return corruptImages.contains(where: { request.url!.pathComponents.contains($0) }) ? Data("invalid".utf8) : image
            }
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
            let file = query.first { $0.name == "titles" }?.value?.replacingOccurrences(of: "File:", with: "")
            let name = file ?? "Nearby.jpg"
            let mime = media.first { $0.0 == name }?.1 ?? "image/jpeg"
            let info: [String: Any] = [
                "mime": mime, "thumbmime": "image/png", "width": 2400, "height": 1600,
                "thumburl": "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/\(name)/1280px-\(name).png",
                "descriptionurl": "https://commons.wikimedia.org/wiki/File:\(name)",
                "extmetadata": ["LicenseShortName": ["value": "CC BY 4.0"],
                    "LicenseUrl": ["value": "https://creativecommons.org/licenses/by/4.0/"],
                    "Artist": ["value": "Synthetic fixture author"]]
            ]
            var page: [String: Any] = ["title": "File:" + name, "imageinfo": [info]]
            // Nearby only accepts JPEG/WebP previews; no archive policy change there.
            if file == nil {
                var nearbyInfo = info; nearbyInfo["thumbmime"] = "image/jpeg"
                page["imageinfo"] = [nearbyInfo]
                page["coordinates"] = [["lat": 53.2, "lon": 10.4, "primary": true, "globe": "earth"]]
            }
            let pages: Any = file == nil ? [page] : ["7": page]
            return try! JSONSerialization.data(withJSONObject: ["query": ["pages": pages]])
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RouteCardImageURLProtocol.self]
        let session = URLSession(configuration: config)
        let service = RouteCardStopPhotoService(resolver: WikimediaCommonsPhotoResolver(session: session),
            nearbySearch: includesNearby ? WikimediaCommonsNearbyPhotoSearch(session: session, retryDelays: []) : nil,
            session: session)
        let stops = media.enumerated().map { index, item in
            let base = stop(id: "osm:node:\(index + 7)", latitude: 53.2, longitude: 10.4)
            return DynamicResearchStop(id: base.id, name: item.0, category: "viewpoint", wikidataId: nil,
                commonsFile: item.0, coordinate: base.coordinate, source: base.source, photo: nil)
        }
        return (service, stops)
    }

    private func stop(id: String, latitude: Double, longitude: Double, photo: DynamicResearchStop.Photo? = nil) -> DynamicResearchStop {
        let sourceURL = URL(string: "https://www.openstreetmap.org/" + id.dropFirst(4).replacingOccurrences(of: ":", with: "/"))!
        return DynamicResearchStop(
            id: id, name: "Synthetic accepted stop", category: "peak", wikidataId: "Q42",
            coordinate: .init(latitude: latitude, longitude: longitude),
            source: .init(provider: "openstreetmap", url: sourceURL, license: "ODbL-1.0",
                attribution: "© OpenStreetMap contributors", version: 1,
                updatedAt: "2026-09-29T00:00:00Z", retrievedAt: "2026-09-29T00:00:00Z",
                snapshotAt: "2026-09-29T00:00:00Z"),
            photo: photo ?? .init(
                url: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/Example.jpg/480px-Example.jpg")!,
                sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Example.jpg")!,
                license: "CC BY 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0/")!,
                credit: "Synthetic fixture author",
                placeSourceURL: URL(string: "https://www.wikidata.org/wiki/Q42")!
            )
        )
    }
}

private final class RouteCardImageURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responseData = Data()
    nonisolated(unsafe) static var requestCount = 0
    nonisolated(unsafe) static var headers = ["Content-Type": "image/png"]
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var failure: URLError?
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> Data)?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requestCount += 1
        if let failure = Self.failure { client?.urlProtocol(self, didFailWithError: failure); return }
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil,
            headerFields: Self.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.handler?(request) ?? Self.responseData)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
