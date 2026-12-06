import XCTest
@testable import TrailMind

@MainActor
final class PaywallRouteShapeTests: XCTestCase {
    func testFewerThanTwoPointsProduceNoShape() {
        XCTAssertNil(PaywallRouteShape.encode([]))
        XCTAssertNil(PaywallRouteShape.encode([GeoPoint(latitude: 51, longitude: 10)]))
    }

    func testSquareLoopPreservesAspectAndPutsNorthOnTop() {
        let latitude = 60.0
        let side = 0.01
        let meanLatitude = latitude + side * 2 / 5
        let longitudeSpan = side / cos(meanLatitude * .pi / 180)
        let west = -105.0
        let east = west + longitudeSpan
        let path = [
            GeoPoint(latitude: latitude, longitude: west),
            GeoPoint(latitude: latitude, longitude: east),
            GeoPoint(latitude: latitude + side, longitude: east),
            GeoPoint(latitude: latitude + side, longitude: west),
            GeoPoint(latitude: latitude, longitude: west)
        ]

        XCTAssertEqual(PaywallRouteShape.encode(path), "0,1000 1000,1000 1000,0 0,0 0,1000")
    }

    func testLongPathUsesAtMost64WholeNumberPointsAndKeepsEndpoints() throws {
        let interior = (1..<4_999).map { index in
            let longitude = Double(min(max(index, 500), 4_500) - 2_500) / 100_000
            return GeoPoint(latitude: 0, longitude: longitude)
        }
        let path = [GeoPoint(latitude: -0.01, longitude: 0)] +
            interior + [GeoPoint(latitude: 0.01, longitude: 0)]
        let shape = try XCTUnwrap(PaywallRouteShape.encode(path))
        let points = shape.split(separator: " ")

        XCTAssertLessThanOrEqual(points.count, 64)
        XCTAssertEqual(points.first, "500,750")
        XCTAssertEqual(points.last, "500,250")
        for point in points {
            let axes = point.split(separator: ",")
            XCTAssertEqual(axes.count, 2)
            for axis in axes {
                let value = try XCTUnwrap(Int(axis))
                XCTAssertTrue((0...1000).contains(value))
            }
        }
    }

    func testAntimeridianCrossingKeepsTheLocalEastwardDirection() {
        let path = [
            GeoPoint(latitude: 0, longitude: 179.99),
            GeoPoint(latitude: 0, longitude: -179.99)
        ]

        XCTAssertEqual(PaywallRouteShape.encode(path), "0,500 1000,500")
    }

    func testPaywallParamsUseThePlacementContract() {
        let path = [
            GeoPoint(latitude: 49, longitude: 12),
            GeoPoint(latitude: 49.01, longitude: 12)
        ]
        let route = sampleRoute(ascent: 324, durationHours: 1.275, path: path)
        let params = RouteAccessGate.paywallParams(for: route, freeRouteUsed: true)

        XCTAssertEqual(Set(params.keys), [
            "route_type", "distance_km", "free_route_used", "activity", "ascent_m", "duration_min", "route_shape"
        ])
        XCTAssertEqual(params["route_type"] as? String, "Loop")
        XCTAssertEqual(params["distance_km"] as? Double, 12.4)
        XCTAssertEqual(params["free_route_used"] as? Bool, true)
        XCTAssertEqual(params["activity"] as? String, "Trail running")
        XCTAssertEqual(params["ascent_m"] as? Int, 324)
        XCTAssertEqual(params["duration_min"] as? Int, 77)
        XCTAssertEqual(params["route_shape"] as? String, "500,1000 500,0")
    }

    func testPaywallParamsOmitUnknownValuesAndKeepKnownZeroAscent() {
        let unknown = sampleRoute(ascent: 0, durationHours: 0)
        let unknownParams = RouteAccessGate.paywallParams(for: unknown, freeRouteUsed: false)
        XCTAssertEqual(Set(unknownParams.keys), ["route_type", "distance_km", "free_route_used", "activity"])
        XCTAssertEqual(unknownParams["free_route_used"] as? Bool, false)

        let routeWithoutElevation = sampleRoute(ascent: 0, durationHours: 0.25, path: [
            GeoPoint(latitude: 52, longitude: 10),
            GeoPoint(latitude: 52.01, longitude: 10)
        ])
        let paramsWithoutElevation = RouteAccessGate.paywallParams(for: routeWithoutElevation, freeRouteUsed: false)
        XCTAssertNil(paramsWithoutElevation["ascent_m"])
        XCTAssertEqual(paramsWithoutElevation["route_shape"] as? String, "500,1000 500,0")

        let flat = sampleRoute(ascent: 0, durationHours: 0.25, path: [
            GeoPoint(latitude: 52, longitude: 10, elevationMeters: 80),
            GeoPoint(latitude: 52.01, longitude: 10, elevationMeters: 80)
        ])
        XCTAssertEqual(RouteAccessGate.paywallParams(for: flat, freeRouteUsed: false)["ascent_m"] as? Int, 0)
    }

    private func sampleRoute(ascent: Int, durationHours: Double, path: [GeoPoint] = []) -> TrailRoute {
        TrailRoute(
            id: UUID(),
            provenance: .unverified(.legacyRecord),
            title: "Test loop",
            location: "Test location",
            activity: .trailRunning,
            distanceKilometers: 12.4,
            elevationGainMeters: ascent,
            durationHours: durationHours,
            difficulty: .moderate,
            routeType: .loop,
            summary: "",
            whyItMatches: "",
            highlights: [],
            waypoints: [],
            days: [],
            safetyNotes: [],
            elevationProfile: [],
            path: path
        )
    }
}
