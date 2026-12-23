import MapKit
import XCTest
@testable import TrailMind

@MainActor
final class HikingStartFixture: LocationCandidateProviding, HikingStartProviding {
    var areas: [LocationCandidate] = []
    var entries: [LocationCandidate] = []
    var searches = 0
    var checks = 0
    var failed = false
    var cancelled = false
    var length = 905.0
    var snappedStart: Coordinate?
    var snappedEnd: Coordinate?

    func candidates(for context: LocationQueryContext) async throws -> [LocationCandidate] { areas }

    func entrances(near area: LocationCandidate, arrival: HikingArrival) async throws -> [LocationCandidate] {
        searches += 1
        if failed { throw GeocodingServiceError.network }
        return entries
    }

    func walkingLink(from entry: LocationCandidate, to area: LocationCandidate) async throws -> HikingWalkingLink? {
        checks += 1
        if cancelled { throw CancellationError() }
        return HikingWalkingLink(
            meters: length, start: snappedStart ?? entry.coordinate, end: snappedEnd ?? area.coordinate
        )
    }
}

@MainActor
final class HikingStartTests: XCTestCase {
    private func point(
        _ name: String, _ kind: LocationSemanticKind, _ longitude: Double,
        city: String = "Lüneburg", country: String = "DE"
    ) -> LocationCandidate {
        LocationCandidate(
            id: "\(name)-\(longitude)", name: name, displayName: "\(name), \(city)",
            coordinate: Coordinate(latitude: 53.208, longitude: longitude),
            semanticKind: kind, locality: city, countryCode: country, provider: .appleGeocoder
        )
    }

    private func context(
        _ query: String = "North Forest", prompt: String = "Hike", activity: ActivityType = .hiking,
        type: TrailRouteType = .loop, field: IntentMissingField = .startLocationQuery,
        accessible: Bool = false
    ) -> LocationQueryContext {
        LocationQueryContext(
            originalQuery: query, originalPrompt: prompt, routeType: type,
            activityType: activity, requestedField: field, requiresAccessibleStart: accessible
        )
    }

    private func fixture() -> HikingStartFixture {
        let data = HikingStartFixture()
        data.areas = [point("North Forest", .park, 10.427)]
        data.entries = [point("North Forest Trailhead", .trailhead, 10.415)]
        return data
    }

    private func choices(_ result: LocationResolution) -> [LocationCandidate] {
        guard case let .needsClarification(question) = result else {
            XCTFail("Expected a concrete start question")
            return []
        }
        XCTAssertTrue(question.allowsFreeText)
        XCTAssertNotNil(question.germanSupportingText)
        return question.candidates
    }

    func testNativeAreaDetectionKeepsTownsAndSpecificPOIs() {
        XCTAssertTrue(HikingStartSearch.isArea(name: "West", locality: nil, category: .park))
        XCTAssertTrue(HikingStartSearch.isArea(name: "Tiergarten", locality: "Deutsch Evern", category: nil))
        XCTAssertFalse(HikingStartSearch.isArea(name: "Am Tiergarten", locality: "Deutsch Evern", category: nil))
        XCTAssertFalse(HikingStartSearch.isArea(name: "Forest", locality: "Forest", category: nil))
        XCTAssertFalse(HikingStartSearch.isArea(name: "North Forest", locality: nil, category: .parking))
    }

    func testNamedConnectedStartReplacesAreaAndIsCached() async throws {
        let data = fixture()
        let resolver = LocationResolutionService(provider: data)
        for _ in 0..<2 {
            let result = try await resolver.resolve(context())
            XCTAssertEqual(result, .resolved(data.entries[0]))
        }
        XCTAssertEqual(data.searches, 1)
        XCTAssertEqual(data.checks, 1)
    }

    func testDifferentMunicipalityRequiresConfirmationAndLocalParking() async throws {
        let data = fixture()
        data.areas = [point("Tiergarten", .park, 10.427, city: "Deutsch Evern")]
        let start = point("Waldparkplatz Lüneburg Brücke Fluss", .landmark, 10.415)
        data.entries = [
            point("Car park", .landmark, 10.417), point("Waldparkplatz", .landmark, 10.418, city: "Bonn"),
            start, start, point("Tiergarten Trailhead", .trailhead, 10.412, country: "FR")
        ]
        let result = try await LocationResolutionService(provider: data).resolve(context("Tiergarten, Lüneburg"))
        XCTAssertEqual(choices(result), [start])
        XCTAssertEqual(data.checks, 1)
    }

    func testPrivateClosedAndUnrelatedPlacesNeverBecomeChoices() async throws {
        let data = fixture()
        data.entries = [
            point("Private North Forest Trailhead", .trailhead, 10.415),
            point("Wanderparkplatz North Forest gesperrt", .landmark, 10.416),
            point("North Forest Parking", .landmark, 10.414),
            point("North Forest Trailhead", .trailhead, 11.005),
            point("North Forest Trailhead", .trailhead, 10.427)
        ]
        let result = try await LocationResolutionService(provider: data).resolve(context())
        XCTAssertEqual(choices(result), [])
        XCTAssertEqual(data.checks, 0)
    }

    func testMultipleNamedStartsRequireChoiceAndBoundDirectionsCalls() async throws {
        let data = fixture()
        data.entries += [
            point("North Forest West Trailhead", .trailhead, 10.413),
            point("North Forest East Trailhead", .trailhead, 10.411)
        ]
        let result = try await LocationResolutionService(provider: data).resolve(context())
        XCTAssertEqual(choices(result), Array(data.entries.prefix(2)))
        XCTAssertEqual(data.checks, 2)
    }

    func testNoAutomaticSubstituteForAmbiguousAreaOrWrongCountry() async throws {
        let data = fixture()
        data.areas.append(point("North Forest", .park, 11.3))
        let resolver = LocationResolutionService(provider: data)
        for query in ["North Forest", "North Forest, France", "Other Park"] {
            let result = try await resolver.resolve(context(query))
            XCTAssertEqual(choices(result), [])
        }
        XCTAssertEqual(data.searches, 0)
    }

    func testConcreteAndOutOfScopeStartsDoNotTriggerSearch() async throws {
        let data = fixture()
        let resolver = LocationResolutionService(provider: data)
        for request in [context(activity: .biking), context(type: .pointToPoint), context(field: .endLocationQuery),
                        context(prompt: "ab Bahnhof"), context(accessible: true)] {
            _ = try await resolver.resolve(request)
        }
        data.areas = [point("North Forest Trailhead", .trailhead, 10.42)]
        let result = try await resolver.resolve(context("North Forest Trailhead"))
        XCTAssertEqual(result, .resolved(data.areas[0]))
        XCTAssertEqual(data.searches, 0)
    }

    func testParkingPreferenceAndCarFreeHikeStaySeparate() async throws {
        let data = fixture()
        data.entries.append(point("Wanderparkplatz North Forest", .landmark, 10.414))
        let resolver = LocationResolutionService(provider: data)
        let parking = try await resolver.resolve(context(prompt: "mit dem Auto zum Wanderparkplatz"))
        let walking = try await resolver.resolve(context(prompt: "Wanderung ohne Auto"))
        XCTAssertEqual(parking, .resolved(data.entries[1]))
        XCTAssertEqual(walking, .resolved(data.entries[0]))
    }

    func testBadWalkingLinksAndUnavailableSearchNeverUseCentroidOrPoisonCache() async throws {
        let data = fixture()
        let resolver = LocationResolutionService(provider: data)
        for failure in 0...3 {
            data.failed = failure == 0
            data.length = failure == 1 ? 4_000 : 905
            data.snappedStart = failure == 2 ? data.areas[0].coordinate : nil
            data.snappedEnd = failure == 3 ? data.entries[0].coordinate : nil
            let result = try await resolver.resolve(context())
            XCTAssertEqual(choices(result), [])
        }
        data.snappedEnd = nil
        let recovered = try await resolver.resolve(context())
        XCTAssertEqual(recovered, .resolved(data.entries[0]))
    }

    func testCancelledWalkingCheckDoesNotDeliverChoice() async throws {
        let data = fixture()
        data.cancelled = true
        do {
            _ = try await LocationResolutionService(provider: data).resolve(context())
            XCTFail("Cancellation swallowed")
        } catch is CancellationError {}
    }
}
