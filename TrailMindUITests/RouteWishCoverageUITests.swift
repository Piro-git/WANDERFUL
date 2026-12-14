import XCTest

final class RouteWishCoverageUITests: XCTestCase {
    @MainActor
    func testEveryWishShowsItsStateInWordsNotOnlyColor() {
        let app = launch(["--trailmind-ui-wishes-de"])
        XCTAssertTrue(app.staticTexts["Deine Wünsche"].waitForExistence(timeout: 10))
        let met = app.descendants(matching: .any)["route.wish.kind:waterfall"]
        XCTAssertEqual(met.label, "Erfüllt. Wasserfall. Offline source fixture 1 · bei km\u{00A0}3,2")
        XCTAssertEqual(app.descendants(matching: .any)["route.wish.kind:food"].label, "Offen. Einkehr. Bei der Kartensuche nicht gefunden")
        XCTAssertEqual(app.descendants(matching: .any)["route.wish.place:0"].label,
                       "Offen. Synthetic summit. In den Kartendaten nicht eindeutig gefunden")
        attach(app, "Wishes — German")
    }

    @MainActor
    func testEnglishAtLargestDynamicTypeKeepsEveryRowReadable() {
        let app = launch(["--trailmind-ui-accessibility-xxxl"])
        XCTAssertTrue(app.staticTexts["Your wishes"].waitForExistence(timeout: 10))
        let trail = app.descendants(matching: .any)["route.wish.trail:0"]
        for _ in 0..<8 where !trail.isHittable { app.swipeUp() }
        XCTAssertTrue(trail.isHittable)
        XCTAssertEqual(trail.label, "Open. Synthetic Trail Way. Following this trail is not checked")
        attach(app, "Wishes — English, accessibility XXXL")
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-evidence", "--trailmind-ui-wishes"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
