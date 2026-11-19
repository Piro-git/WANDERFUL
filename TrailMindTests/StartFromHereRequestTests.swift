import CoreLocation
import XCTest
@testable import TrailMind

@MainActor
final class StartFromHereRequestTests: XCTestCase {
    func testPromptAlwaysNamesDistanceActivityAndLoop() {
        XCTAssertEqual(
            StartFromHereRequest(activity: .hiking, distanceKm: 12).prompt(placeName: "Ilsenburg"),
            "Plan an approximately 12 km hiking loop from Ilsenburg"
        )
        XCTAssertEqual(
            StartFromHereRequest(activity: .trailRunning, distanceKm: 8).prompt(placeName: "Innsbruck"),
            "Plan an approximately 8 km trail run loop from Innsbruck"
        )
        XCTAssertEqual(
            StartFromHereRequest(activity: .biking, distanceKm: 40).prompt(placeName: "Lyon"),
            "Plan an approximately 40 km bike loop from Lyon"
        )
    }

    func testPromptParsesAsLoopWithTheChosenDistance() throws {
        for activity in ActivityType.allCases {
            let request = StartFromHereRequest(activity: activity)
            let intent = try RoutePromptParser().parse(request.prompt(placeName: "Ilsenburg"))
            XCTAssertEqual(intent.routeType, .loop, "\(activity)")
            XCTAssertEqual(intent.activityType, activity)
            XCTAssertEqual(intent.preferredDistanceKilometers, Double(request.distanceKm))
            XCTAssertEqual(intent.startLocationQuery, "Ilsenburg")
        }
    }

    func testDefaultsComeFromTheTrailProfile() {
        let profile = HikingPreferenceProfileV1(
            defaultActivity: .trailRunning,
            comfortableOuting: .distanceKilometers(minimum: 10, maximum: 14)
        )
        let request = StartFromHereRequest(profile: profile)
        XCTAssertEqual(request.activity, .trailRunning)
        XCTAssertEqual(request.distanceKm, 12)

        XCTAssertEqual(StartFromHereRequest(profile: nil), StartFromHereRequest(activity: .hiking, distanceKm: 10))
    }

    func testDistanceIsClampedAndSnappedPerActivity() {
        XCTAssertEqual(StartFromHereRequest(activity: .hiking, distanceKm: 200).distanceKm, 30)
        XCTAssertEqual(StartFromHereRequest(activity: .hiking, distanceKm: 1).distanceKm, 3)
        XCTAssertEqual(StartFromHereRequest(activity: .biking, distanceKm: 27).distanceKm, 25)
        XCTAssertEqual(StartFromHereRequest(activity: .biking, distanceKm: 3).distanceKm, 10)
        XCTAssertEqual(StartFromHereRequest(activity: .biking, distanceKm: Int.max).distanceKm, 100)
    }

    func testUsableLocationRequiresACurrentValidFix() {
        let now = Date()
        func fix(accuracy: Double, age: TimeInterval) -> CLLocation {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: 52.3, longitude: 13.2),
                       altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1,
                       timestamp: now.addingTimeInterval(-age))
        }
        XCTAssertTrue(CoreLocationCurrentLocationService.isUsable(fix(accuracy: 25, age: 5), now: now))
        XCTAssertFalse(CoreLocationCurrentLocationService.isUsable(fix(accuracy: 300, age: 5), now: now))
        XCTAssertFalse(CoreLocationCurrentLocationService.isUsable(fix(accuracy: 25, age: 60), now: now))
        XCTAssertFalse(CoreLocationCurrentLocationService.isUsable(fix(accuracy: -1, age: 5), now: now))
    }

    func testSwitchingActivityResetsToItsTypicalDistance() {
        var request = StartFromHereRequest(activity: .hiking, distanceKm: 18)
        request.selectActivity(.biking)
        XCTAssertEqual(request.distanceKm, 25)
        request.selectActivity(.biking)
        XCTAssertEqual(request.distanceKm, 25)
    }

    func testDurationHintRoundsToQuarterHours() {
        XCTAssertEqual(StartFromHereRequest(activity: .hiking, distanceKm: 10).estimatedMinutes, 150)
        XCTAssertEqual(StartFromHereRequest(activity: .biking, distanceKm: 25).estimatedMinutes, 90)
    }
}
