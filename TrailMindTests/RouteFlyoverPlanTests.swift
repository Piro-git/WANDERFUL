import XCTest
@testable import TrailMind

@MainActor
final class RouteFlyoverPlanTests: XCTestCase {
    private let ilsenburgToBrocken = [
        GeoPoint(latitude: 51.8633, longitude: 10.6800),
        GeoPoint(latitude: 51.8565, longitude: 10.6705),
        GeoPoint(latitude: 51.8360, longitude: 10.6590),
        GeoPoint(latitude: 51.8150, longitude: 10.6400),
        GeoPoint(latitude: 51.7991, longitude: 10.6156)
    ]

    func testFlyoverStartsAndEndsOnTheRouteAndScalesWithLength() throws {
        let plan = try XCTUnwrap(RouteFlyoverPlan(path: ilsenburgToBrocken))
        XCTAssertEqual(plan.stops.first?.latitude ?? 0, 51.8633, accuracy: 1e-9)
        XCTAssertEqual(plan.stops.last?.latitude ?? 0, 51.7991, accuracy: 1e-9)
        XCTAssertEqual(plan.stops.last?.longitude ?? 0, 10.6156, accuracy: 1e-9)
        XCTAssertTrue((4...RouteFlyoverPlan.maximumStops).contains(plan.stops.count))
        XCTAssertTrue((1_500...3_000).contains(plan.cameraDistance))
        XCTAssertLessThanOrEqual(plan.totalDuration, 40, "The flyover stays short.")
    }

    func testHeadingsFaceTheDirectionOfTravel() throws {
        let plan = try XCTUnwrap(RouteFlyoverPlan(path: ilsenburgToBrocken))
        // The route runs south-west, so the camera looks between south and west.
        for stop in plan.stops {
            let normalized = (stop.heading.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            XCTAssertTrue((180...270).contains(normalized), "Heading \(normalized)")
        }
    }

    func testHeadingsAreUnwrappedAcrossNorth() throws {
        // A zig-zag that crosses north: north-west, then north-east.
        let path = [
            GeoPoint(latitude: 51.80, longitude: 10.62),
            GeoPoint(latitude: 51.81, longitude: 10.61),
            GeoPoint(latitude: 51.82, longitude: 10.62),
            GeoPoint(latitude: 51.83, longitude: 10.61),
            GeoPoint(latitude: 51.84, longitude: 10.62)
        ]
        let plan = try XCTUnwrap(RouteFlyoverPlan(path: path))
        for (previous, next) in zip(plan.stops, plan.stops.dropFirst()) {
            XCTAssertLessThanOrEqual(abs(next.heading - previous.heading), 180)
        }
    }

    func testRejectsTooShortOrInvalidLines() {
        XCTAssertNil(RouteFlyoverPlan(path: []))
        XCTAssertNil(RouteFlyoverPlan(path: [GeoPoint(latitude: 51.8, longitude: 10.6)]))
        XCTAssertNil(RouteFlyoverPlan(path: [
            GeoPoint(latitude: 51.8, longitude: 10.6), GeoPoint(latitude: 51.8001, longitude: 10.6)
        ]), "About 11 m is too short to fly along.")
        XCTAssertNil(RouteFlyoverPlan(path: [
            GeoPoint(latitude: .nan, longitude: 10.6), GeoPoint(latitude: 91, longitude: 10.6)
        ]))
    }
}
