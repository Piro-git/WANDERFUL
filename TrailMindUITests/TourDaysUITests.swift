import XCTest

/// A tour over several days: where each day ends, its nights, its weather and its start. Everything comes from offline examples.
final class TourDaysUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func open(_ screen: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-online-planning-allowed",
                               "--trailbuddy-review-screen", screen, "-AppleLanguages", "(de)", "-wanderful.interfaceLanguage", "de"] + extra
        app.launch()
        return app
    }

    @MainActor private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    @MainActor private func labelled(_ app: XCUIApplication, _ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    @MainActor func testADayEndsInAnotherVillageAndTheDaysFollow() {
        let app = open("compare-trip-open")
        let first = element(app, "planning.stage.1"), night = app.buttons["planning.stage.night.1"]
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        XCTAssertTrue(first.label.contains("Wehlen bis Rathen"), first.label)
        XCTAssertTrue(night.label.contains("Nacht in Rathen"), night.label)
        XCTAssertGreaterThanOrEqual(night.frame.height, 44)
        night.tap()

        let other = labelled(app, "Porschdorf")
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        XCTAssertTrue(labelled(app, "Rathen").isSelected)
        XCTAssertTrue(element(app, "dayEnd.stay").exists, "The places to sleep are listed by name.")
        capture("day-end")
        other.tap()
        XCTAssertTrue(other.wait(for: \.isSelected, toEqual: true, timeout: 4))
        app.buttons["Fertig"].firstMatch.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(wait { first.label.contains("Wehlen bis Porschdorf") }, first.label)
        XCTAssertTrue(element(app, "planning.stage.2").label.contains("Porschdorf bis Hohnstein"))
        capture("day-end-changed")
    }

    @MainActor func testTheEditorMovesTheEndOfADayByTapAndByHand() {
        let app = open("editor-trip")
        let day = app.buttons["editor.day.1"], undo = app.buttons["editor.undo"]
        XCTAssertTrue(day.waitForExistence(timeout: 15))
        let before = day.label
        day.tap()
        let other = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'editor.dayEnd.' AND label BEGINSWITH 'Altendorf'")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        capture("editor-night")
        other.tap()
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        undo.tap()
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: false, timeout: 4))
        let close = app.buttons["editor.selection.close"]
        if close.exists { close.tap() }
        XCTAssertTrue(day.waitForExistence(timeout: 4))
        XCTAssertEqual(day.label, before)

        // A moon pulled along the map ends the day somewhere else as well.
        let moon = element(app, "editor.point.night-1")
        XCTAssertTrue(moon.waitForExistence(timeout: 5))
        let from = moon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 30, dy: -90)), withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertTrue(wait { !day.exists || day.label != before })
        capture("editor-night-pulled")
    }

    @MainActor func testEveryDayHasItsOwnWeatherAndArrival() {
        let app = open("ready-trip")
        let second = app.buttons["ready.day.2"], way = element(app, "ready.day.way"), time = element(app, "ready.time")
        XCTAssertTrue(second.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["ready.day.1"].isSelected)
        XCTAssertTrue(way.label.contains("Wehlen bis Rathen"), way.label)
        XCTAssertTrue(wait { second.label.contains("Trocken") || second.label.contains("Regen") }, "The days beside it have a forecast too: " + second.label)
        let first = time.label
        second.tap()
        XCTAssertTrue(wait { way.label.contains("Rathen bis Hohnstein") }, way.label)
        XCTAssertNotEqual(time.label, first)
        // Days before the tour there is nothing to start yet.
        XCTAssertTrue(app.buttons["ready.done"].isHittable)
        XCTAssertEqual(app.buttons["ready.start"].label, "Tag 2 doch jetzt starten")
        capture("ready-day-2")
    }

    @MainActor func testTheSecondMorningStartsTheSecondDay() {
        let app = open("ready-trip-today")
        let start = app.buttons["ready.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        XCTAssertEqual(start.label, "Tag 2 starten")
        XCTAssertFalse(app.buttons["ready.done"].exists)
        app.buttons["ready.day.1"].tap()
        XCTAssertTrue(app.staticTexts["Den Tag haben wir hinter uns!"].waitForExistence(timeout: 4))
        capture("ready-day-behind")
    }

    @MainActor func testWithoutADateTheRouteAsksWhichDayToWalk() {
        let app = open("detail-trip")
        let start = app.buttons["route.startGuidance"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let day = app.buttons["Tag 2: Rathen bis Hohnstein"]
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        capture("choose-day")
        day.tap()
        XCTAssertTrue(element(app, "guidance.screen").waitForExistence(timeout: 8) || element(app, "guidance.starting").exists)
        capture("guidance-day-2")
    }

    @MainActor private func wait(_ condition: () -> Bool) -> Bool {
        for _ in 0..<25 { if condition() { return true }; RunLoop.current.run(until: .now + 0.2) }
        return condition()
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
