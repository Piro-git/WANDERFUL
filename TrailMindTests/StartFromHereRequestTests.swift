import CoreLocation
import XCTest
@testable import TrailMind

@MainActor
final class StartFromHereRequestTests: XCTestCase {
    func testPromptAlwaysNamesDistanceActivityAndLoop() {
        let hike = StartFromHereRequest(activity: .hiking, distanceKm: 12)
        XCTAssertEqual(hike.prompt(placeName: "Ilsenburg", language: .english), "Hiking loop from Ilsenburg, about 12 km")
        XCTAssertEqual(hike.prompt(placeName: "Ilsenburg", language: .german), "Rundwanderung ab Ilsenburg, ungefähr 12 km")
        XCTAssertEqual(
            StartFromHereRequest(activity: .trailRunning, distanceKm: 8).prompt(placeName: "Innsbruck", language: .english),
            "Trail run loop from Innsbruck, about 8 km"
        )
        XCTAssertEqual(
            StartFromHereRequest(activity: .biking, distanceKm: 40).prompt(placeName: "Lyon", language: .german),
            "Radtour als Runde ab Lyon, ungefähr 40 km"
        )
    }

    func testPromptParsesAsLoopWithTheChosenDistance() throws {
        for language in AppLanguage.allCases {
            for activity in ActivityType.allCases {
                var request = StartFromHereRequest(activity: activity)
                XCTAssertTrue(try parsed(request, language).desiredFeatures.isEmpty)
                StartFromHereRequest.wishChoices.forEach { request.toggleWish($0) }
                request.wishText = "gern mit Café am Ende"
                let intent = try parsed(request, language)
                XCTAssertEqual(intent.routeType, .loop, "\(activity) \(language)")
                XCTAssertEqual(intent.activityType, activity)
                XCTAssertEqual(intent.preferredDistanceKilometers, Double(request.distanceKm))
                XCTAssertEqual(intent.startLocationQuery, "Ilsenburg")
                XCTAssertEqual(Set(intent.desiredFeatures), Set(StartFromHereRequest.wishChoices))
            }
        }
    }

    func testWishesAreOptionalAndFollowTheirOrderOnTheSheet() {
        var request = StartFromHereRequest(activity: .hiking, distanceKm: 10)
        request.toggleWish(.water)
        request.toggleWish(.forest)
        XCTAssertEqual(request.prompt(placeName: "Lüneburg", language: .german),
                       "Rundwanderung ab Lüneburg, ungefähr 10 km, durch den Wald, am Wasser entlang")
        request.toggleWish(.water)
        request.wishText = "  an der Ilmenau\nentlang  "
        XCTAssertEqual(request.prompt(placeName: "Lüneburg", language: .german),
                       "Rundwanderung ab Lüneburg, ungefähr 10 km, durch den Wald. an der Ilmenau entlang")
        request.toggleWish(.forest)
        request.wishText = " \n "
        XCTAssertEqual(request.prompt(placeName: "Lüneburg", language: .german), "Rundwanderung ab Lüneburg, ungefähr 10 km")
        request.wishText = String(repeating: "x", count: 5_000)
        XCTAssertLessThan(request.prompt(placeName: "Lüneburg", language: .german).count, 300)
    }

    func testOnlyWishesOnTheSheetCountAsStated() {
        var request = StartFromHereRequest(activity: .hiking, distanceKm: 10)
        func state() -> AdventureIntentPreferenceFieldStateV1 {
            RoutePromptParser().hikingPreferenceExplicitness(in: request.prompt(placeName: "Lüneburg", language: .german)).requestedExperiences
        }
        XCTAssertEqual(state(), .omitted, "Without a wish the Trail Profile may still shape the walk.")
        request.toggleWish(.quiet)
        XCTAssertEqual(state(), .specified)
    }

    private func parsed(_ request: StartFromHereRequest, _ language: AppLanguage) throws -> ParsedRoutePrompt {
        try RoutePromptParser().parse(request.prompt(placeName: "Ilsenburg", language: language))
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
