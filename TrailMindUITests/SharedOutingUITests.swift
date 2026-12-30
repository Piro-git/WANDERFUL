import XCTest

/// Planning an outing with friends, against a small server inside the app.
final class SharedOutingUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func open(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailbuddy-review-screen", screen,
                               "-AppleLanguages", "(de)", "-wanderful.interfaceLanguage", "de"]
        app.launch()
        return app
    }

    @MainActor func testSharingSaysWhatItMeansAndEndsWithALink() {
        let app = open("outing-share")
        let name = app.textFields["outing.share.name"], create = app.buttons["outing.share.create"]
        XCTAssertTrue(name.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'sieht Namen, Touren mit Startpunkt und Treffpunkte'")).firstMatch.exists)
        XCTAssertFalse(create.isEnabled, "Friends should know who invites them.")
        name.tap()
        name.typeText("Kim")
        create.tap()
        let send = app.buttons["outing.share.send"]
        XCTAssertTrue(send.waitForExistence(timeout: 6))
        capture("share-link")
        app.buttons["outing.share.off"].tap()
        XCTAssertTrue(create.waitForExistence(timeout: 5), "The link can be made again.")
        create.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 5))
    }

    @MainActor func testAFriendTakesTheKeptPlaceVotesAndLeaves() {
        let app = open("outing-join")
        XCTAssertTrue(app.staticTexts["join.title"].waitForExistence(timeout: 12))
        let join = app.buttons["join.join"]
        XCTAssertFalse(join.isEnabled)
        app.buttons["join.guest.Anna"].tap()
        XCTAssertEqual(app.textFields["join.name"].value as? String, "Anna")
        capture("share-join")
        join.tap()

        // The outing opens with its tours; the group sees Anna's own answer.
        XCTAssertTrue(app.staticTexts["outing.title"].waitForExistence(timeout: 8))
        let vote = app.buttons["outing.vote"].firstMatch
        XCTAssertTrue(vote.waitForExistence(timeout: 8), "The tour arrived with its route.")
        XCTAssertTrue(vote.isSelected, "Kim had voted for Anna's place.")
        vote.tap()
        XCTAssertTrue(vote.wait(for: \.isSelected, toEqual: false, timeout: 4))
        capture("share-joined")
        app.buttons["outing.people"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Plant selbst mit'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Kim entfernen"].exists, "Only the person who shares it takes others out.")
        app.buttons["Fertig"].firstMatch.tap()

        app.buttons["outing.more"].tap()
        XCTAssertFalse(app.buttons["outing.stopSharing"].exists)
        app.buttons["outing.delete"].tap()
        app.buttons["Ausflug verlassen"].firstMatch.tap()
        XCTAssertTrue(app.buttons["trips.first"].waitForExistence(timeout: 6))
    }

    @MainActor func testAnOldLinkEndsKindlyAndWithoutAnAccountThereIsAWayIn() {
        var app = open("outing-join-ended")
        XCTAssertTrue(app.staticTexts["join.problem"].waitForExistence(timeout: 12))
        app.buttons["join.retry"].tap()
        XCTAssertTrue(app.staticTexts["join.problem"].waitForNonExistence(timeout: 5))
        app.terminate()

        app = open("outing-join-signin")
        XCTAssertTrue(app.staticTexts["join.title"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.descendants(matching: .any)["outing.signIn"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["join.join"].exists)
        XCTAssertFalse(app.buttons["join.guest.Anna"].exists, "Names are for people who are signed in.")
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
