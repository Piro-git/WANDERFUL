import XCTest
import os
@testable import TrailMind

@MainActor
final class WikimediaCommonsNearbyPhotoSearchTests: XCTestCase {
    private typealias Search = WikimediaCommonsNearbyPhotoSearch

    override func tearDown() { NearbyCommonsURLProtocol.handler = nil; NearbyCommonsURLProtocol.requestCount = 0; super.tearDown() }

    // About 4 km due east along one latitude.
    private let path = [10.60, 10.61, 10.62, 10.63, 10.64, 10.65, 10.66].map { GeoPoint(latitude: 51.8, longitude: $0) }
    private var probe: Search.Probe { .init(coordinate: .init(latitude: 51.8, longitude: 10.63), radiusMeters: 600) }

    func testProbesStartAtAnchorsKeepTheirSpacingAndRoundCoordinates() {
        let anchors = [
            DynamicResearchCoordinate(latitude: 51.80012, longitude: 10.61234),
            DynamicResearchCoordinate(latitude: 51.80013, longitude: 10.61301), // ~50 m from the first
            DynamicResearchCoordinate(latitude: .nan, longitude: 10.6)
        ]
        let probes = Search.probes(path: path, anchors: anchors)
        XCTAssertEqual(probes.count, Search.minimumProbes, "A 4 km route keeps four probes.")
        XCTAssertEqual(probes[0].coordinate, .init(latitude: 51.8, longitude: 10.612))
        XCTAssertEqual(probes[1].coordinate.latitude, 51.8)
        XCTAssertEqual(probes[1].coordinate.longitude, 10.63, accuracy: 0.011, "The route midpoint follows the anchors.")
        for (index, probe) in probes.enumerated() {
            for other in probes[(index + 1)...] {
                XCTAssertGreaterThanOrEqual(Search.distanceMeters(probe.coordinate, other.coordinate), Search.minimumProbeSpacingMeters)
            }
        }
        XCTAssertTrue(Search.probes(path: [], anchors: []).isEmpty)
    }

    func testLongRoutesGetMoreProbesIncludingTheFinish() {
        // About 13 km due north, like a valley walk up to a summit.
        let long = stride(from: 51.70, through: 51.82, by: 0.01).map { GeoPoint(latitude: $0, longitude: 10.6) }
        let probes = Search.probes(path: long, anchors: [])
        XCTAssertEqual(probes.count, Search.maximumProbes)
        XCTAssertTrue(probes.contains { abs($0.coordinate.latitude - 51.82) < 0.002 }, "The finish is always searched.")
        XCTAssertEqual(Search.probeLimit(forLengthMeters: 2_000), Search.minimumProbes)
        XCTAssertEqual(Search.probeLimit(forLengthMeters: 9_500), 6)
        XCTAssertEqual(Search.probeLimit(forLengthMeters: .infinity), Search.minimumProbes)
    }

    func testAcceptsOnlyLicensedLandscapePhotosCloseToTheRouteNearestFirst() throws {
        let pages: [[String: Any]] = [
            Self.page(file: "Farther view.jpg", latitude: 51.8015, longitude: 10.63), // ~167 m
            Self.page(file: "Close view.jpg", latitude: 51.8003, longitude: 10.64), // ~33 m
            Self.page(file: "Too far.jpg", latitude: 51.804, longitude: 10.63), // ~445 m
            Self.page(file: "Wanderkarte Harz.jpg", latitude: 51.8, longitude: 10.63),
            Self.page(file: "Infotafel am Weg.jpg", latitude: 51.8, longitude: 10.63),
            Self.page(file: "Trail map 2.jpg", latitude: 51.8, longitude: 10.63),
            Self.page(file: "Portrait.jpg", latitude: 51.8, longitude: 10.63, width: 1_500, height: 2_000),
            Self.page(file: "Tiny.jpg", latitude: 51.8, longitude: 10.63, width: 800, height: 500),
            Self.page(file: "Png.png", latitude: 51.8, longitude: 10.63, mime: "image/png"),
            Self.page(file: "Unlicensed.jpg", latitude: 51.8, longitude: 10.63, licence: "All rights reserved"),
            Self.page(file: "Old licence.jpg", latitude: 51.8, longitude: 10.63,
                      licence: "CC BY-SA 2.0", licenceURL: "https://creativecommons.org/licenses/by-sa/3.0/"),
            Self.page(file: "No author.jpg", latitude: 51.8, longitude: 10.63, author: ""),
            Self.page(file: "Mismatch.jpg", latitude: 51.8, longitude: 10.63, thumbFile: "Other.jpg")
        ]
        let data = try JSONSerialization.data(withJSONObject: ["query": ["pages": pages]])
        let candidates = Search.candidates(from: data, path: path, probe: probe)
        XCTAssertEqual(candidates.map(\.photo.sourceURL.lastPathComponent), ["File:Close_view.jpg", "File:Farther_view.jpg"])
        XCTAssertEqual(candidates.first?.photo.stopID, "nearby")
        XCTAssertNil(candidates.first?.photo.wikidataID)
        XCTAssertEqual(candidates.first?.photo.author, "Ada Hiker")
    }

    func testAcceptsOlderCreativeCommonsLicencesWithTheirOwnURL() throws {
        let page = Self.page(file: "Flickr import.jpg", latitude: 51.8, longitude: 10.63,
                             licence: "CC BY-SA 2.0", licenceURL: "//creativecommons.org/licenses/by-sa/2.0")
        let data = try JSONSerialization.data(withJSONObject: ["query": ["pages": [page]]])
        let candidate = try XCTUnwrap(Search.candidates(from: data, path: path, probe: probe).first)
        XCTAssertEqual(candidate.photo.licenceURL.absoluteString, "https://creativecommons.org/licenses/by-sa/2.0/")
    }

    func testLicenceDeedPagesNormalizeToTheLicence() {
        XCTAssertEqual(WikimediaCommonsPhotoResolver.normalizedLicenceURL("http://creativecommons.org/publicdomain/zero/1.0/deed.en"),
                       "https://creativecommons.org/publicdomain/zero/1.0/")
        XCTAssertEqual(WikimediaCommonsPhotoResolver.normalizedLicenceURL("//creativecommons.org/licenses/by-sa/4.0/deed.fr"),
                       "https://creativecommons.org/licenses/by-sa/4.0/deed.fr/", "Only the English deed Commons reports is normalized.")
        XCTAssertEqual(WikimediaCommonsPhotoResolver.normalizedLicenceURL("https://creativecommons.org/licenses/by/4.0"),
                       "https://creativecommons.org/licenses/by/4.0/")
        XCTAssertEqual(WikimediaCommonsPhotoResolver.normalizedLicenceURL("https://example.com/deed.en"), "https://example.com/")
    }

    func testScenicTitlesLeadAndAddressesTrail() throws {
        XCTAssertEqual(Search.appeal(forTitle: "File:View from Track above Loddenke Harz 2022-04-08 09.jpg"), 1)
        XCTAssertEqual(Search.appeal(forTitle: "File:Ilsefälle im Ilsetal.jpg"), 1)
        XCTAssertEqual(Search.appeal(forTitle: "File:Suenbach, 4, Ilsenburg, Landkreis Harz.jpg"), -1)
        XCTAssertEqual(Search.appeal(forTitle: "File:Track at Stumpfrücken Harz 2022-04-08 11.jpg"), 0)
        XCTAssertEqual(Search.appeal(forTitle: "File:Ilsenburg Ilsetal Sept-2015 IMG 6479.JPG"), 0,
                       "A valley name says where a photo was taken, not that it shows a view.")
        XCTAssertEqual(Search.appeal(forTitle: "File:Blick ins Tal.jpg"), 1)
        XCTAssertEqual(Search.appeal(forTitle: "File:Ilsetal 8 in Ilsenburg.jpg"), -1, "House numbers trail.")
        for offTopic in ["File:Thyssenkrupp Dynamic Components Ilsenburg GmbH.jpg", "File:Lagerhalle am Bahnhof.jpg",
                         "File:Elektrizitätswerk Bibliothek ilsenburg 2020-08-01 1.jpg", "File:Industriegebiet Nord.jpg",
                         "File:Drübeck, Klosterkirche, Innenansicht.jpg", "File:Ilsenburg-Infotafel Untere Sägemühle.jpg",
                         "File:Ilsenburg railway station platforms.jpg",
                         "File:KZ-Friedhof Tiergarten.jpg", "File:Old cemetery in the woods.jpg"] {
            XCTAssertTrue(Search.isOffTopic(title: offTopic), offTopic)
        }
        for outdoor in ["File:Ilsefälle im Ilsetal.jpg", "File:Kloster Ilsenburg von WNW.jpg", "File:Brocken summit.jpg",
                        "File:Halle (Saale) Ufer.jpg", "File:Wasserfall im Wald.jpg", "File:Bremer Hütte.jpg"] {
            XCTAssertFalse(Search.isOffTopic(title: outdoor), outdoor)
        }
        let pages: [[String: Any]] = [
            Self.page(file: "Suenbach, 4, Ilsenburg.jpg", latitude: 51.8, longitude: 10.63),
            Self.page(file: "Track at Stumpfrücken.jpg", latitude: 51.8, longitude: 10.63),
            Self.page(file: "View from Stumpfrücken.jpg", latitude: 51.8015, longitude: 10.63),
            Self.page(file: "Marienkirche Ilsenburg Innen.jpg", latitude: 51.8, longitude: 10.63)
        ]
        let data = try JSONSerialization.data(withJSONObject: ["query": ["pages": pages]])
        XCTAssertEqual(Search.candidates(from: data, path: path, probe: probe).map(\.photo.sourceURL.lastPathComponent),
                       ["File:View_from_Stumpfrücken.jpg", "File:Track_at_Stumpfrücken.jpg", "File:Suenbach,_4,_Ilsenburg.jpg"])
    }

    func testRecognisedCommonsPhotosLead() throws {
        let pages: [[String: Any]] = [
            Self.page(file: "View from Stumpfrücken.jpg", latitude: 51.8, longitude: 10.63),
            Self.page(file: "Ilse river.jpg", latitude: 51.8, longitude: 10.64, categories: ["Category:Quality images"]),
            Self.page(file: "Forest track.jpg", latitude: 51.8, longitude: 10.65, categories: ["Category:Some other category"])
        ]
        let data = try JSONSerialization.data(withJSONObject: ["query": ["pages": pages]])
        XCTAssertEqual(Search.candidates(from: data, path: path, probe: probe).map(\.photo.sourceURL.lastPathComponent),
                       ["File:Ilse_river.jpg", "File:View_from_Stumpfrücken.jpg", "File:Forest_track.jpg"])
    }

    func testSelectionOpensOnTheMostAppealingPhoto() {
        let middle: [Search.Candidate] = [.init(photo: Self.photo("Puddle.jpg"), distanceToRouteMeters: 0, seriesKey: "a")]
        let finish: [Search.Candidate] = [.init(photo: Self.photo("Summit view.jpg"), distanceToRouteMeters: 0, seriesKey: "b", appeal: 1)]
        let start: [Search.Candidate] = [.init(photo: Self.photo("Track.jpg"), distanceToRouteMeters: 0, seriesKey: "c")]
        XCTAssertEqual(Search.select([middle, finish, start], limit: 6).map(\.sourceURL.lastPathComponent),
                       ["File:Summit_view.jpg", "File:Puddle.jpg", "File:Track.jpg"])
    }

    func testSelectionSkipsAnotherPhotoOfTheSameSpot() {
        let spring = DynamicResearchCoordinate(latitude: 51.8, longitude: 10.63)
        let first: [Search.Candidate] = [
            .init(photo: Self.photo("Kleine Quelle 2015.jpg"), distanceToRouteMeters: 0, seriesKey: "a", location: spring),
            .init(photo: Self.photo("Bode.jpg"), distanceToRouteMeters: 5, seriesKey: "b",
                  location: .init(latitude: 51.801, longitude: 10.63))
        ]
        let second: [Search.Candidate] = [
            .init(photo: Self.photo("Quelle am Weg 2016.jpg"), distanceToRouteMeters: 0, seriesKey: "c",
                  location: .init(latitude: 51.80015, longitude: 10.6302)) // ~20 m away
        ]
        XCTAssertEqual(Search.select([first, second], limit: 6).map(\.sourceURL.lastPathComponent),
                       ["File:Kleine_Quelle_2015.jpg", "File:Bode.jpg"])
    }

    func testSeriesKeyGroupsNumberedAndCroppedUploads() {
        XCTAssertEqual(Search.seriesKey(forTitle: "File:Ilsetal 2022-04-08 14.jpg"),
                       Search.seriesKey(forTitle: "File:Ilsetal 2022-04-08 15.jpg"))
        XCTAssertEqual(Search.seriesKey(forTitle: "File:Brocken (cropped).jpg"), Search.seriesKey(forTitle: "File:Brocken.jpg"))
        XCTAssertNotEqual(Search.seriesKey(forTitle: "File:Brocken.jpg"), Search.seriesKey(forTitle: "File:Ilsetal.jpg"))
    }

    func testSelectionAlternatesProbesAndSkipsRepeatedSeries() {
        func candidate(_ file: String, _ distance: Double) -> Search.Candidate {
            .init(photo: Self.photo(file), distanceToRouteMeters: distance, seriesKey: Search.seriesKey(forTitle: "File:" + file))
        }
        let first = [candidate("Ilsetal 1.jpg", 10), candidate("Ilsetal 2.jpg", 20), candidate("Brocken.jpg", 30)]
        let second = [candidate("Ilsetal 3.jpg", 5), candidate("Bode.jpg", 40), candidate("Brocken.jpg", 50)]
        let selected = Search.select([first, second], limit: 6).map(\.sourceURL.lastPathComponent)
        XCTAssertEqual(selected, ["File:Ilsetal_1.jpg", "File:Bode.jpg", "File:Brocken.jpg"])
        XCTAssertEqual(Search.select([first, second], limit: 2).count, 2)
    }

    func testPermissionOffNeverSendsRoutePointsAndDoesNotCacheDenial() async {
        let allowed = OSAllocatedUnfairLock(initialState: false)
        let search = Search(session: fixtureSession(), allowsOnlinePhotos: { allowed.withLock { $0 } })
        NearbyCommonsURLProtocol.handler = { _ in
            Self.response(["query": ["pages": [Self.page(file: "Close view.jpg", latitude: 51.8003, longitude: 10.64)]]])
        }
        let denied = await search.photos(along: path, anchors: [])
        XCTAssertTrue(denied.isEmpty)
        XCTAssertEqual(NearbyCommonsURLProtocol.requestCount, 0)
        allowed.withLock { $0 = true }
        let granted = await search.photos(along: path, anchors: [])
        XCTAssertEqual(granted.count, 1)
        let sent = NearbyCommonsURLProtocol.requestCount
        XCTAssertGreaterThan(sent, 0)
        allowed.withLock { $0 = false }
        let cached = await search.photos(along: path, anchors: [])
        XCTAssertEqual(cached.count, 1)
        XCTAssertEqual(NearbyCommonsURLProtocol.requestCount, sent)
    }

    func testRevocationCancelsNearbyPhotoRetries() async {
        let allowed = OSAllocatedUnfairLock(initialState: true)
        let search = Search(session: fixtureSession(), retryDelays: [.milliseconds(1)],
                            allowsOnlinePhotos: { allowed.withLock { $0 } })
        let seen = FirstRequestTracker()
        NearbyCommonsURLProtocol.handler = { request in
            XCTAssertTrue(seen.isFirst(request.url?.query ?? ""), "A revoked probe must not be retried.")
            allowed.withLock { $0 = false }
            return Self.response(["error": "busy"], statusCode: 503)
        }
        let result = await search.photos(along: path, anchors: [])
        XCTAssertTrue(result.isEmpty)
        XCTAssertGreaterThan(NearbyCommonsURLProtocol.requestCount, 0)
    }

    func testPhotosQueriesOnlyCommonsAndCachesCompleteResults() async throws {
        let search = Search(session: fixtureSession(), allowsOnlinePhotos: { true })
        NearbyCommonsURLProtocol.handler = { request in
            XCTAssertEqual(request.url?.host, "commons.wikimedia.org")
            XCTAssertTrue(request.url?.query?.contains("generator=geosearch") == true)
            return Self.response(["query": ["pages": [Self.page(file: "Close view.jpg", latitude: 51.8003, longitude: 10.64)]]])
        }
        let photos = await search.photos(along: path, anchors: [], limit: 4)
        XCTAssertEqual(photos.map(\.sourceURL.lastPathComponent), ["File:Close_view.jpg"])
        let requests = NearbyCommonsURLProtocol.requestCount
        XCTAssertGreaterThan(requests, 0)
        _ = await search.photos(along: path, anchors: [], limit: 4)
        XCTAssertEqual(NearbyCommonsURLProtocol.requestCount, requests, "A complete result is served from the cache.")
    }

    func testOverloadedCommonsIsRetriedBeforeGivingUp() async {
        let search = Search(session: fixtureSession(), retryDelays: [.milliseconds(10)], allowsOnlinePhotos: { true })
        let firstRequests = FirstRequestTracker()
        NearbyCommonsURLProtocol.handler = { request in
            if firstRequests.isFirst(request.url?.query ?? "") { return Self.response(["error": ["code": "cirrussearch-too-busy-error"]]) }
            return Self.response(["query": ["pages": [Self.page(file: "Close view.jpg", latitude: 51.8003, longitude: 10.64)]]])
        }
        let photos = await search.photos(along: path, anchors: [], limit: 4)
        XCTAssertEqual(photos.map(\.sourceURL.lastPathComponent), ["File:Close_view.jpg"])
    }

    func testFailedProbesYieldNoPhotosAndAreNotCached() async {
        let search = Search(session: fixtureSession(), retryDelays: [.milliseconds(10)], allowsOnlinePhotos: { true })
        for (body, status) in [(["error": "busy"], 503), (["error": ["code": "cirrussearch-too-busy-error"]], 200)] as [([String: Any], Int)] {
            NearbyCommonsURLProtocol.requestCount = 0
            NearbyCommonsURLProtocol.handler = { _ in Self.response(body, statusCode: status) }
            let photos = await search.photos(along: path, anchors: [], limit: 4)
            XCTAssertTrue(photos.isEmpty)
            let requests = NearbyCommonsURLProtocol.requestCount
            _ = await search.photos(along: path, anchors: [], limit: 4)
            XCTAssertGreaterThan(NearbyCommonsURLProtocol.requestCount, requests, "HTTP \(status) errors are not cached.")
        }
    }

    // MARK: - Fixtures

    private func fixtureSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NearbyCommonsURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private static func photo(_ file: String) -> CommonsRoutePhoto {
        let name = file.replacingOccurrences(of: " ", with: "_")
        return CommonsRoutePhoto(
            stopID: "nearby", wikidataID: nil,
            imageURL: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/\(name)/1280px-\(name)")!,
            sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:\(name)")!,
            licence: "CC BY 4.0", licenceURL: URL(string: "https://creativecommons.org/licenses/by/4.0/")!,
            author: "Ada", retrievedAt: .now
        )
    }

    private static func page(
        file: String, latitude: Double, longitude: Double, width: Int = 2_400, height: Int = 1_600,
        mime: String = "image/jpeg", licence: String = "CC BY-SA 4.0",
        licenceURL: String = "https://creativecommons.org/licenses/by-sa/4.0", author: String = "<a href='x'>Ada Hiker</a>",
        thumbFile: String? = nil, categories: [String] = []
    ) -> [String: Any] {
        let name = file.replacingOccurrences(of: " ", with: "_")
        let thumb = (thumbFile ?? file).replacingOccurrences(of: " ", with: "_")
        let metadata: [String: Any] = [
            "LicenseShortName": ["value": licence], "LicenseUrl": ["value": licenceURL], "Artist": ["value": author]
        ]
        let info: [String: Any] = [
            "mime": mime, "width": width, "height": height,
            "thumburl": "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/\(thumb)/1280px-\(thumb)",
            "descriptionurl": "https://commons.wikimedia.org/wiki/File:\(name)", "extmetadata": metadata
        ]
        return [
            "title": "File:" + file, "imageinfo": [info],
            "coordinates": [["lat": latitude, "lon": longitude, "primary": true, "globe": "earth"]],
            "categories": categories.map { ["ns": 14, "title": $0] }
        ]
    }

    private static func response(_ object: Any, statusCode: Int = 200) -> (HTTPURLResponse, Data) {
        let data = try! JSONSerialization.data(withJSONObject: object)
        return (HTTPURLResponse(url: URL(string: "https://commons.wikimedia.org/w/api.php")!, statusCode: statusCode,
                                httpVersion: nil, headerFields: nil)!, data)
    }
}

/// Remembers which probes were already answered; URL loading calls it off the main actor.
private nonisolated final class FirstRequestTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var seen = Set<String>()
    func isFirst(_ key: String) -> Bool { lock.withLock { seen.insert(key).inserted } }
}

private final class NearbyCommonsURLProtocol: URLProtocol {
    // One handler per test; tearDown clears it. Mirrors `CommonsURLProtocol` in the resolver tests.
    nonisolated(unsafe) static var handler: ((URLRequest) -> (HTTPURLResponse, Data))?
    // Probes now run in parallel, so the counter is guarded.
    private nonisolated(unsafe) static var count = 0
    private static let lock = NSLock()
    static var requestCount: Int {
        get { lock.withLock { count } }
        set { lock.withLock { count = newValue } }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let handler = Self.handler else { fatalError("Missing fixture") }
        Self.lock.withLock { Self.count += 1 }
        let (response, data) = handler(request)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
