import XCTest

final class RouteGuideStoryUITests: XCTestCase {
    @MainActor
    func testEveryStepSpeaksItsMarkerAndText() {
        let app = launch(["--trailmind-ui-guide-de"])
        XCTAssertTrue(app.staticTexts["Unterwegs"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["route.guide.0"].label.hasPrefix("Start. Du startest in Synthetic Start auf 242 m."))
        XCTAssertTrue(app.descendants(matching: .any)["route.guide.1"].label.hasPrefix("Stopp 1. Bei km 4,4 erreichst du"))
        XCTAssertTrue(app.descendants(matching: .any)["route.guide.2"].label.hasPrefix("Stopp 2. Weiter geht es 4,0 km"))
        XCTAssertTrue(app.descendants(matching: .any)["route.guide.3"].label.hasPrefix("Ziel. Nach 15,3 km"))
        XCTAssertEqual(app.descendants(matching: .any)["route.guide.4"].label, "Noch offen. Mit Kartendaten nicht prüfbar: viele Highlights.")
        attach(app, "Guide story — German")
    }

    @MainActor
    func testLargestDynamicTypeKeepsTheWholeStoryReadable() {
        let app = launch(["--trailmind-ui-accessibility-xxxl"])
        XCTAssertTrue(app.staticTexts["Along the way"].waitForExistence(timeout: 10))
        let hints = app.descendants(matching: .any)["route.guide.5"]
        for _ in 0..<12 where !hints.isHittable { app.swipeUp() }
        XCTAssertTrue(hints.isHittable)
        XCTAssertTrue(hints.label.hasPrefix("Notes. Kartierte Orte sind keine Garantie"))
        XCTAssertTrue(app.staticTexts["Sources: GraphHopper, OpenStreetMap and Wikidata. A planning aid — review before you start."].exists)
        attach(app, "Guide story — English, accessibility XXXL")
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-evidence", "--trailmind-ui-guide", "-wanderful.interfaceLanguage", extra.contains("--trailmind-ui-guide-de") ? "de" : "en"] + extra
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
