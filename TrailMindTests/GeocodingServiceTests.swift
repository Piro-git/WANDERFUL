import CoreLocation
import MapKit
import XCTest
@testable import TrailMind

final class GeocodingServiceTests: XCTestCase {
    @MainActor
    func testEndpointSearchIncludesLandmarksAndAddressesWithOriginalLocality() {
        let start = Coordinate(latitude: 52.5163, longitude: 13.3777)
        for query in ["Siegessäule, Berlin", "Schierke", "123 Main Street, London"] {
            let request = NativeGeocodingService.placeSearchRequest(query: query, near: start)
            XCTAssertEqual(request.naturalLanguageQuery, query)
            XCTAssertTrue(request.resultTypes.contains(.pointOfInterest))
            XCTAssertTrue(request.resultTypes.contains(.address))
            XCTAssertEqual(request.region.center.latitude, start.latitude, accuracy: 0.000001)
            XCTAssertEqual(request.region.center.longitude, start.longitude, accuracy: 0.000001)
        }
    }

    @MainActor
    func testExplicitHikingParkingKeepsTheWholeQueryAndExcludesStreetMatches() throws {
        for prefix in ["Waldparkplatz", "Wanderparkplatz", "Parkplatz"] {
            let query = "\(prefix) Rote Schleuse, Lüneburg"
            let request = NativeGeocodingService.placeSearchRequest(query: query, near: nil, hikingLoopStart: true)
            XCTAssertEqual(request.naturalLanguageQuery, query)
            XCTAssertEqual(request.resultTypes, .pointOfInterest)
            let filter = try XCTUnwrap(request.pointOfInterestFilter)
            XCTAssertTrue(filter.includes(.parking))
            XCTAssertFalse(filter.includes(.park))
        }
    }

    @MainActor
    func testOrdinaryPlaceAndOtherRouteTypesKeepAddressResults() {
        for (query, hiking) in [("Am Parkplatz 3", true), ("Tiergarten, Lüneburg", true), ("Waldparkplatz", false)] {
            let request = NativeGeocodingService.placeSearchRequest(query: query, near: nil, hikingLoopStart: hiking)
            XCTAssertTrue(request.resultTypes.contains(.address))
            XCTAssertNil(request.pointOfInterestFilter)
        }
    }

    func testUserFacingErrorsAreDeterministicEnglish() {
        let cases: [(GeocodingServiceError, String)] = [
            (.emptyQuery, "Enter a place name."),
            (
                .noResults(query: "Ilsenburg"),
                "“Ilsenburg” could not be found. Check the place name and try again."
            ),
            (.requestInProgress, "Place search is already in progress. Try again in a moment."),
            (
                .endpointsTooClose,
                "Start and destination could not be distinguished. Use more specific place names."
            ),
            (
                .needsClarification(query: "Alps"),
                "“Alps” needs a more specific town, valley or trailhead."
            ),
            (
                .network,
                "Place search is unavailable right now. Check your connection and try again."
            ),
            (.unavailable, "Place search is not available on this device right now."),
            (
                .failed(message: "Die Internetverbindung scheint offline zu sein."),
                "Place search failed. Try again."
            )
        ]

        for (error, expectedDescription) in cases {
            XCTAssertEqual(error.errorDescription, expectedDescription)
            XCTAssertEqual(error.localizedDescription, expectedDescription)
        }
    }

    @MainActor
    func testUnqualifiedPlacesAreNeverSilentlyCountryQualified() {
        XCTAssertEqual(
            NativeGeocodingService.contextualizedQuery("Ilsenburg"),
            "Ilsenburg"
        )
        XCTAssertEqual(
            NativeGeocodingService.contextualizedQuery(
                "Schierke",
                locality: "Ilsenburg",
                subAdministrativeArea: "Landkreis Harz",
                administrativeArea: "Saxony-Anhalt"
            ),
            "Schierke"
        )
    }

    @MainActor
    func testExplicitEnglishOrGermanCountryQualifierIsNotRewritten() {
        XCTAssertEqual(
            NativeGeocodingService.contextualizedQuery("Ilsenburg, Germany"),
            "Ilsenburg, Germany"
        )
        XCTAssertEqual(
            NativeGeocodingService.contextualizedQuery("Ilsenburg, Deutschland"),
            "Ilsenburg, Deutschland"
        )
        XCTAssertEqual(
            NativeGeocodingService.contextualizedQuery("Paris, France"),
            "Paris, France"
        )
        XCTAssertEqual(
            NativeGeocodingService.contextualizedQuery("Paris, Frankreich"),
            "Paris, Frankreich"
        )
    }

    @MainActor
    func testInitialSearchHasNoImplicitCountryRegion() {
        XCTAssertNil(NativeGeocodingService.searchRegion(for: "Ilsenburg", near: nil))
    }

    @MainActor
    func testDestinationSearchUsesResolvedStartAsNearbyHint() throws {
        let start = Coordinate(latitude: 51.8666, longitude: 10.6782)
        let region = try XCTUnwrap(
            NativeGeocodingService.searchRegion(for: "Schierke", near: start)
        )

        XCTAssertEqual(region.identifier, "RouteStartBias")
        XCTAssertEqual(region.center.latitude, start.latitude, accuracy: 0.000_001)
        XCTAssertEqual(region.center.longitude, start.longitude, accuracy: 0.000_001)
        XCTAssertEqual(region.radius, NativeGeocodingService.nearbyBiasRadiusMeters)
    }

    @MainActor
    func testExplicitCountryRemovesRouteStartBias() {
        let germanStart = Coordinate(latitude: 51.8666, longitude: 10.6782)

        XCTAssertNil(
            NativeGeocodingService.searchRegion(for: "Paris, France", near: nil)
        )
        XCTAssertNil(
            NativeGeocodingService.searchRegion(for: "Paris, Frankreich", near: germanStart)
        )
        XCTAssertFalse(
            NativeGeocodingService.shouldPreferNearbyResults(
                for: "Paris, France",
                near: germanStart
            )
        )
        XCTAssertFalse(
            NativeGeocodingService.shouldPreferNearbyResults(
                for: "Paris, Frankreich",
                near: germanStart
            )
        )
        XCTAssertTrue(
            NativeGeocodingService.shouldPreferNearbyResults(
                for: "Schierke",
                near: germanStart
            )
        )
    }
}
