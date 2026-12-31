import Foundation
import XCTest
@testable import TrailMind

@MainActor
final class RouteDetailInsightsTests: XCTestCase {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!

    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }

    private func localTime(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour!, parts.minute!)
    }

    private func minutes(_ time: String) -> Int {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        return parts[0] * 60 + parts[1]
    }

    func testSunsetMatchesPublishedTimesForBerlin() throws {
        // Published Berlin sunsets: 21:33 on the summer solstice, 15:54 on the winter solstice.
        let summer = try XCTUnwrap(RouteDetailInsights.daylight(on: date("2026-06-21T10:00:00Z"),
                                                                latitude: 52.52, longitude: 13.405, timeZone: berlin))
        XCTAssertLessThanOrEqual(abs(minutes(localTime(summer.sunset)) - minutes("21:33")), 3)
        XCTAssertGreaterThan(summer.dark, summer.sunset)

        let winter = try XCTUnwrap(RouteDetailInsights.daylight(on: date("2026-12-21T10:00:00Z"),
                                                                latitude: 52.52, longitude: 13.405, timeZone: berlin))
        XCTAssertLessThanOrEqual(abs(minutes(localTime(winter.sunset)) - minutes("15:54")), 3)
        XCTAssertLessThan(winter.dark.timeIntervalSince(winter.sunset), 60 * 60)
    }

    func testSunsetAndTwilightUseTheRequestedLocalDayNearTheDateLine() throws {
        let dates = [
            ("Pacific/Auckland", -36.85, 174.76, "2026-11-18T00:00:00Z"),
            ("Pacific/Kiritimati", 1.87, -157.43, "2026-11-17T22:00:00Z")
        ]
        for (name, latitude, longitude, timestamp) in dates {
            let zone = try XCTUnwrap(TimeZone(identifier: name))
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let requested = date(timestamp)
            let events = try XCTUnwrap(RouteDetailInsights.daylight(on: requested, latitude: latitude,
                                                                    longitude: longitude, timeZone: zone))
            XCTAssertTrue(calendar.isDate(events.sunset, inSameDayAs: requested), name)
            XCTAssertTrue(calendar.isDate(events.dark, inSameDayAs: requested), name)
            XCTAssertGreaterThan(events.dark, events.sunset)
            XCTAssertTrue((17...21).contains(calendar.component(.hour, from: events.sunset)), name)
        }
    }

    func testNoSunsetIsReportedDuringPolarDay() {
        XCTAssertNil(RouteDetailInsights.daylight(on: date("2026-06-21T10:00:00Z"), latitude: 69.65, longitude: 18.96,
                                                  timeZone: TimeZone(identifier: "Europe/Oslo")!))
        XCTAssertNil(RouteDetailInsights.daylight(on: .now, latitude: .nan, longitude: 10, timeZone: berlin))
    }

    func testElevationLandmarksUseMeasuredPathDistances() throws {
        // About 111 m between points along a meridian; climb from km 1 to km 2.
        let elevations: [Double] = [200, 202, 204, 206, 208, 210, 212, 214, 216, 218,
                                    230, 245, 260, 275, 290, 305, 320, 335, 350, 365,
                                    360, 340, 320, 300, 280]
        let path = elevations.enumerated().map { index, elevation in
            GeoPoint(latitude: 50 + Double(index) * 0.001, longitude: 10, elevationMeters: elevation)
        }
        let landmarks = try XCTUnwrap(RouteDetailInsights.elevationLandmarks(path: path))
        XCTAssertEqual(landmarks.summitMeters, 365)
        XCTAssertEqual(landmarks.summitKilometers, 19 * 0.1112, accuracy: 0.02)
        let climb = try XCTUnwrap(landmarks.steepestClimbStartKilometers)
        XCTAssertEqual(climb, 1.0, accuracy: 0.25)
    }

    func testMissingHeightsKeepTheStartAndBendsInSummitDistance() throws {
        let path = [
            GeoPoint(latitude: 0, longitude: 0),
            GeoPoint(latitude: 0, longitude: 0.005, elevationMeters: 10),
            GeoPoint(latitude: 0.005, longitude: 0.005),
            GeoPoint(latitude: 0.005, longitude: 0, elevationMeters: 120)
        ]
        let result = try XCTUnwrap(RouteDetailInsights.elevationLandmarks(path: path))
        XCTAssertEqual(result.summitKilometers, 1.668, accuracy: 0.003)
        XCTAssertNil(result.steepestClimbStartKilometers)
    }

    func testFlatOrElevationlessPathsHaveNoInventedLandmarks() {
        let flat = (0..<30).map { GeoPoint(latitude: 50 + Double($0) * 0.001, longitude: 10, elevationMeters: 100 + Double($0 % 2)) }
        XCTAssertNil(RouteDetailInsights.elevationLandmarks(path: flat)?.steepestClimbStartKilometers)
        let noElevation = (0..<30).map { GeoPoint(latitude: 50 + Double($0) * 0.001, longitude: 10) }
        XCTAssertNil(RouteDetailInsights.elevationLandmarks(path: noElevation))
    }

    func testStopKilometreRequiresAStopCloseToThePath() {
        let path = (0...20).map { GeoPoint(latitude: 50 + Double($0) * 0.001, longitude: 10) }
        let near = DynamicResearchCoordinate(latitude: 50.010, longitude: 10.0005)
        let along = RouteDetailInsights.alongRouteKilometers(of: near, on: path)
        XCTAssertEqual(along ?? -1, 1.112, accuracy: 0.02)
        let far = DynamicResearchCoordinate(latitude: 50.010, longitude: 10.02)
        XCTAssertNil(RouteDetailInsights.alongRouteKilometers(of: far, on: path))
    }

    func testWaypointRoutesListIntermediatePointsInRouteOrder() {
        let route = TrailRoute(
            id: UUID(), provenance: .demo(.testFixture), title: "Fixture", location: "Fixture",
            activity: .hiking, distanceKilometers: 8, elevationGainMeters: 200, durationHours: 2.5,
            difficulty: .moderate, routeType: .loop, summary: "", whyItMatches: "", highlights: [],
            waypoints: [
                Waypoint(name: "Finish", detail: "", distanceKilometers: 8, kind: .finish, coordinate: GeoPoint(latitude: 50, longitude: 10)),
                Waypoint(name: "Lake rest", detail: "", distanceKilometers: 5.2, kind: .rest, coordinate: GeoPoint(latitude: 50.02, longitude: 10)),
                Waypoint(name: "Start", detail: "", distanceKilometers: 0, kind: .start, coordinate: GeoPoint(latitude: 50, longitude: 10)),
                Waypoint(name: "Ridge view", detail: "", distanceKilometers: 2.1, kind: .viewpoint, coordinate: GeoPoint(latitude: 50.01, longitude: 10))
            ],
            days: [], safetyNotes: [], elevationProfile: [], path: [])
        let stops = RouteDetailInsights.trailStops(on: route)
        XCTAssertEqual(stops.map(\.name), ["Ridge view", "Lake rest"])
        XCTAssertEqual(stops.map(\.alongRouteKilometers), [2.1, 5.2])
        XCTAssertTrue(stops.allSatisfy { $0.number == nil && !$0.opensMap })
    }

    func testWeatherToneFollowsForecastValues() {
        XCTAssertEqual(RouteDetailInsights.weatherTone(maximumPrecipitationMmPerHour: 0, maximumWindKmh: 12), .fair)
        XCTAssertEqual(RouteDetailInsights.weatherTone(maximumPrecipitationMmPerHour: 0.8, maximumWindKmh: 20), .wet)
        XCTAssertEqual(RouteDetailInsights.weatherTone(maximumPrecipitationMmPerHour: 2, maximumWindKmh: 65), .stormy)
    }

    func testRoutesWithoutARequestShowNoWishBadges() {
        let route = TrailRoute(
            id: UUID(), provenance: .demo(.testFixture), title: "Fixture", location: "Fixture",
            activity: .hiking, distanceKilometers: 8, elevationGainMeters: 200, durationHours: 2.5,
            difficulty: .moderate, routeType: .loop, summary: "", whyItMatches: "", highlights: [],
            waypoints: [], days: [], safetyNotes: [], elevationProfile: [], path: [])
        XCTAssertTrue(RouteLocalizedCopy(route: route, language: .german).wishBadges().isEmpty)
    }

    func testAWishedTimeIsShownAsTimeAndNeverAsAnAssumedDistance() {
        func words(_ prompt: String, _ kilometers: Double?, _ minutes: Int?, _ features: [DesiredFeature] = [.forest]) -> (pill: String, badges: [String]) {
            let request = RoutePlanningRequest(validatedIntent: ValidatedAdventureIntent(intent: AdventureIntent(
                rawPrompt: prompt, parserSource: .remoteAI, confidence: 1, activityType: .hiking, routeType: .loop,
                startLocationQuery: "Ilsenburg", endLocationQuery: nil, regionQuery: nil, targetDistanceKm: kilometers,
                targetDurationMinutes: minutes, difficulty: nil, desiredFeatures: features, avoidFeatures: [])))
            XCTAssertNotNil(request.targetDistanceKm, "The search still gets a length to aim for.")
            let route = TrailRoute(
                id: UUID(), provenance: .demo(.testFixture), title: "Fixture", location: "Fixture",
                activity: .hiking, distanceKilometers: 11.6, elevationGainMeters: 200, durationHours: 3.9,
                difficulty: .moderate, routeType: .loop, summary: "", whyItMatches: "", highlights: [],
                waypoints: [], days: [], safetyNotes: [], elevationProfile: [], path: [], planningMetadata: request.metadata)
            return (RouteLocalizedCopy.shortRequest(of: route, prompt: prompt, language: .german),
                    RouteLocalizedCopy(route: route, language: .german).wishBadges().map(\.id))
        }
        let time = words("Drei bis vier Stunden durch den Wald", nil, 210)
        XCTAssertEqual(time.pill, "3:30 h, Wald")
        XCTAssertFalse(time.badges.contains("distance"))
        XCTAssertTrue(time.badges.contains("duration"))

        let both = words("15 km in höchstens drei Stunden", 15, 180)
        XCTAssertEqual(both.pill, "15 km, Wald")
        XCTAssertTrue(both.badges.contains("distance"))

        XCTAssertEqual(words("Eine Runde durch den Wald", nil, nil).pill, "Wald")
        XCTAssertEqual(words("10 km durch den Wald", 10, nil).pill, "10 km, Wald")
        XCTAssertEqual(words("Eine schöne Runde", nil, nil, []).pill, "Eine schöne Runde")
    }
}
