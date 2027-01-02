import XCTest

/// A tour talked over with Buddy, from the first sentence to the trip it ends in. Nothing here needs a network.
final class BuddyTalkUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func open(_ screen: String? = nil, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-online-planning-allowed",
                               "-AppleLanguages", "(de)", "-wanderful.interfaceLanguage", "de"] + (screen.map { ["--trailbuddy-review-screen", $0] } ?? []) + extra
        app.launch()
        return app
    }

    @MainActor private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    @MainActor private func answer(_ app: XCUIApplication, _ text: String) {
        let chip = app.buttons[text]
        XCTAssertTrue(chip.waitForExistence(timeout: 8), "“\(text)” is not offered.")
        XCTAssertTrue(chip.wait(for: \.isHittable, toEqual: true, timeout: 4))
        XCTAssertGreaterThanOrEqual(chip.frame.height, 43.5)
        chip.tap()
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testATourIsTalkedOverPlannedAndTaken() {
        let app = open()
        let row = app.buttons["home.talk"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        XCTAssertTrue(row.wait(for: \.isHittable, toEqual: true, timeout: 4), "It has to be seen without scrolling.")
        row.tap()

        let words = element(app, "talk.words")
        XCTAssertTrue(words.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["talk.plan"].exists, "Nothing to plan yet.")
        words.tap()
        words.typeText("Ein Tag im Harz zu viert")
        app.buttons["talk.say"].tap()
        answer(app, "Lieber gemütlich")
        XCTAssertTrue(app.buttons["talk.decide"].waitForExistence(timeout: 8), "Any question can be left to Buddy.")
        XCTAssertTrue(element(app, "talk.ai").isHittable, "That an AI answers is always in sight.")
        capture("talk-question")
        app.buttons["talk.decide"].tap()

        // What was agreed stands on top, and the tour comes from the ordinary planning.
        let plan = app.buttons["talk.plan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 8))
        XCTAssertTrue(element(app, "talk.facts").exists)
        capture("talk-ready")
        plan.tap()
        let take = app.buttons["talk.take"].firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["talk.map"].firstMatch.exists)
        capture("talk-tours")

        // The same tours on the big map, and back to the talk.
        app.buttons["talk.map"].firstMatch.tap()
        let back = app.buttons["planning.leave"]
        XCTAssertTrue(back.waitForExistence(timeout: 8))
        capture("talk-map")
        back.tap()
        answer(app, "Die nehmen wir")

        // A trip of its own, with the tour in it, and the talk goes on there.
        let again = element(app, "outing.talk")
        XCTAssertTrue(again.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Harz zu viert"].firstMatch.exists)
        capture("talk-trip")
    }

    @MainActor func testATalkWaitsUntilItIsOpenedAgain() {
        let app = open()
        let row = app.buttons["home.talk"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        row.tap()
        let words = element(app, "talk.words")
        XCTAssertTrue(words.waitForExistence(timeout: 6))
        words.tap()
        words.typeText("Harz")
        app.buttons["talk.say"].tap()
        XCTAssertTrue(app.buttons["Lieber gemütlich"].waitForExistence(timeout: 8))
        app.buttons["talk.close"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        capture("talk-home-goes-on")
        row.tap()
        XCTAssertTrue(app.buttons["Lieber gemütlich"].waitForExistence(timeout: 6), "The question is still open.")
    }

    @MainActor func testATripIsTalkedOverWithWhatItAlreadyKnows() {
        let app = open("outing-trip")
        let talk = element(app, "outing.talk")
        XCTAssertTrue(talk.waitForExistence(timeout: 12))
        XCTAssertTrue(talk.wait(for: \.isHittable, toEqual: true, timeout: 6))
        XCTAssertGreaterThanOrEqual(talk.frame.height, 43.5)
        capture("talk-from-trip")
        talk.tap()
        XCTAssertTrue(element(app, "talk.words").waitForExistence(timeout: 6))
        XCTAssertTrue(element(app, "talk.facts").exists, "Region and days are already known.")
        capture("talk-in-trip")
        app.buttons["talk.close"].tap()
        XCTAssertTrue(talk.waitForExistence(timeout: 6), "Back to the trip.")
    }

    /// The largest text must still leave the field and the answers reachable.
    @MainActor func testTheTalkWorksWithVeryLargeText() {
        let app = open("talk-question", ["--trailmind-ui-accessibility-xxxl"])
        XCTAssertTrue(element(app, "talk.words").waitForExistence(timeout: 12))
        XCTAssertTrue(element(app, "talk.words").isHittable)
        answer(app, "Lieber gemütlich")
        XCTAssertTrue(app.buttons["Hotel oder Gasthof"].waitForExistence(timeout: 8))
        capture("talk-large")
    }
}
