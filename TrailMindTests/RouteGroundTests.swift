import XCTest
@testable import TrailMind

@MainActor
final class RouteGroundTests: XCTestCase {
    private func summary(_ spans: [(String, Double)], breakdown: [(String, Double)] = [], meters: Double) -> RouteGroundSummary<RouteSurfaceKind>? {
        RouteGroundSummary(spans: spans.map { RouteWaySpan(value: $0.0, meters: $0.1) },
                           breakdown: breakdown.map { VerifiedRouteCharacteristicValue(value: $0.0, distanceMeters: $0.1) },
                           routeMeters: meters, unknown: .unknown, kind: RouteSurfaceKind.init(mapped:))
    }

    func testGroundKeepsTheWalkingOrderAndListsTheLongestFirst() throws {
        let ground = try XCTUnwrap(summary([("asphalt", 300), ("concrete", 200), ("ground", 700), ("", 100), ("grass", 600), ("wood", 10), ("volcanic_glass", 90)], meters: 2_000))
        XCTAssertTrue(ground.isInWalkingOrder)
        XCTAssertEqual(ground.parts.map(\.kind), [.asphalt, .natural, .unknown, .natural, .wood, .unknown])
        XCTAssertEqual(ground.parts.map(\.meters).reduce(0, +), 2_000)
        XCTAssertEqual(ground.rows.map(\.kind), [.natural, .asphalt, .unknown])
        XCTAssertEqual(ground.share(ground.rows[0]), 0.65, accuracy: 0.001)
    }

    func testAnOlderSavedRouteShowsSharesWithoutAnOrder() throws {
        let ground = try XCTUnwrap(summary([], breakdown: [("gravel", 900), ("paved", 500)], meters: 2_000))
        XCTAssertFalse(ground.isInWalkingOrder)
        XCTAssertEqual(ground.rows.map(\.kind), [.gravel, .asphalt, .unknown])
        XCTAssertEqual(ground.rows.last?.meters, 600)
    }

    func testTooLittleOrBrokenDataShowsNothing() {
        XCTAssertNil(summary([("ground", 900), ("", 1_100)], meters: 2_000))
        XCTAssertNil(summary([], meters: 2_000))
        XCTAssertNil(summary([("ground", .nan)], meters: 2_000))
        XCTAssertNil(summary([("ground", 5_000)], meters: 2_000))
        XCTAssertNil(summary([("ground", 1)], meters: 0))
    }

    func testANearbyPlaceIsMeasuredAgainstTheLineAndNotItsCorners() throws {
        let path = [GeoPoint(latitude: 53, longitude: 10), GeoPoint(latitude: 53, longitude: 10.03)]
        let nearest = try XCTUnwrap(RouteDetailInsights.nearestPoint(to: .init(latitude: 53.00135, longitude: 10.015), on: path))
        XCTAssertEqual(nearest.offsetMeters, 150, accuracy: 3)
        XCTAssertEqual(nearest.kilometers, 1.0, accuracy: 0.02)
        XCTAssertNil(RouteDetailInsights.nearestPoint(to: .init(latitude: 53.004, longitude: 10.015), on: path))
    }

    func testAStretchMarksItsPartOfThePath() {
        let path = (0...10).map { GeoPoint(latitude: 53, longitude: 10 + Double($0) * 0.0015) } // about 100 m each
        XCTAssertEqual(RouteDetailInsights.range(of: .init(kind: .forest, fromMeters: 250, toMeters: 650), on: path), 2...7)
        XCTAssertEqual(RouteDetailInsights.range(of: .init(kind: .forest, fromMeters: 0, toMeters: 5_000), on: path), 0...10)
        XCTAssertNil(RouteDetailInsights.range(of: .init(kind: .forest, fromMeters: 0, toMeters: 400), on: []))
        XCTAssertEqual(RouteStretch.checked([.init(kind: .water, fromMeters: 0, toMeters: 200), .init(kind: .water, fromMeters: 500, toMeters: 1_000)],
                                            routeMeters: 1_000).map(\.fromMeters), [500])
    }
}
