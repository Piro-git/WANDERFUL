import XCTest
@testable import TrailMind

@MainActor
final class BuddyLookTests: XCTestCase {
    func testEveryPartOfEveryLookIsDrawn() {
        let art = BuddyArt.shared
        for pose in [BuddyPose.wave, .map, .walk, .jump, .oops] { XCTAssertNotNil(art.poses[pose.rawValue], "\(pose)") }
        for item in BuddyHeadwear.allCases { XCTAssertFalse((art.heads[item.rawValue] ?? []).isEmpty, item.rawValue) }
        for item in BuddyOutfit.allCases { XCTAssertFalse((art.outfits[item.rawValue] ?? []).isEmpty, item.rawValue) }
        for item in BuddyCompanion.allCases {
            for pose in art.poses { XCTAssertFalse((pose.value.friends[item.rawValue] ?? []).isEmpty, "\(item.rawValue) in \(pose.key)") }
        }
    }

    func testTheChosenLookIsRememberedAndOldDataStillLoads() throws {
        let suite = "BuddyLookTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let store = BuddyLookStore(defaults: defaults)
        XCTAssertFalse(store.hasChosen)
        XCTAssertEqual(store.look, .classic)
        let look = BuddyPreset.allCases[3].look
        store.choose(look)
        XCTAssertEqual(BuddyLookStore(defaults: defaults).look, look)
        XCTAssertTrue(BuddyLookStore(defaults: defaults).hasChosen)
        let future = Data(#"{"color":"neon","headwear":"crown","outfit":null}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(BuddyLook.self, from: future).color, BuddyLook.classic.color)
    }

    func testBuddyDressesForTheWeatherAndKeepsTheColour() {
        var look = BuddyLook.classic
        look.color = BuddyPreset.allCases[4].look.color
        let wet = look.dressed(for: .rain)
        XCTAssertEqual(wet.color, look.color)
        XCTAssertNotEqual(wet, look)
        XCTAssertEqual(look.dressed(for: .fair), look)
    }

    func testTheFirstLookFollowsTheAnswers() {
        XCTAssertEqual(BuddyPreset.suggested(activities: [], hikesWithDog: false), BuddyPreset.scout.look)
        XCTAssertEqual(BuddyPreset.suggested(activities: [.trailRunning], hikesWithDog: false), BuddyPreset.trailRun.look)
        XCTAssertEqual(BuddyPreset.suggested(activities: [.biking], hikesWithDog: false), BuddyPreset.bike.look)
        XCTAssertEqual(BuddyPreset.suggested(activities: [.hiking], hikesWithDog: true).companion, .dog)
    }
}
