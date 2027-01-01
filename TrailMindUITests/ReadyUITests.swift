import XCTest

/// The screen before the start: moving the tour, packing and changing the list.
final class ReadyUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testMovingTheTourChangesTheForecastAndThePackingList() {
        let app = launch("ready")
        let time = app.staticTexts["ready.time"]
        XCTAssertTrue(time.waitForExistence(timeout: 15))
        XCTAssertTrue(time.label.hasPrefix("10:00 bis 14:52"), time.label)
        XCTAssertTrue(time.label.contains("Regen ab 13 Uhr"), time.label)
        let jacket = app.buttons["preparation.item.layers"]
        XCTAssertTrue(jacket.waitForExistence(timeout: 5))
        XCTAssertTrue(jacket.label.contains("Regen ab Kilometer"), jacket.label)
        shoot(app, "ready-rain")

        // Two hours earlier the tour is back before the rain.
        let track = app.otherElements["ready.track"]
        XCTAssertTrue(track.exists)
        let bar = track.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4))
        bar.press(forDuration: 0.05, thenDragTo: track.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.4)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(wait { time.label.hasPrefix("7:") || time.label.hasPrefix("8:0") }, time.label)
        XCTAssertTrue(time.label.contains("Trocken"), time.label)
        XCTAssertFalse(jacket.label.contains("Kilometer"), jacket.label)
        XCTAssertTrue(app.staticTexts["Laut Vorhersage sind wir vor dem Regen zurück!"].exists)
        shoot(app, "ready-dry")

        // Dragging right must not leave the page.
        bar.press(forDuration: 0.05, thenDragTo: track.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.4)), withVelocity: .fast, thenHoldForDuration: 0.1)
        XCTAssertTrue(time.exists)

        // The forecast opens hour by hour.
        app.buttons["ready.weather"].tap()
        XCTAssertTrue(app.navigationBars["Wetter"].waitForExistence(timeout: 5))
        app.navigationBars["Wetter"].buttons["Fertig"].tap()

        app.buttons["ready.date"].tap()
        XCTAssertTrue(app.datePickers["ready.date.time"].waitForExistence(timeout: 5))
        shoot(app, "ready-date")
        app.buttons["ready.date.done"].tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
    }

    @MainActor func testPackingEditingAndOwnThings() {
        let app = launch("ready-plain")
        let progress = app.staticTexts["preparation.progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 15))
        XCTAssertEqual(progress.label, "0 von 14 eingepackt")
        let water = app.buttons["preparation.item.water"]
        water.tap()
        XCTAssertTrue(wait { progress.label == "1 von 14 eingepackt" }, progress.label)
        XCTAssertEqual(water.value as? String, "Eingepackt")

        app.buttons["preparation.more"].tap()
        shoot(app, "ready-menu")
        app.buttons["Liste ändern"].firstMatch.tap()
        XCTAssertTrue(app.buttons["preparation.edit.done"].waitForExistence(timeout: 5))
        let more = app.steppers["preparation.water"].buttons.element(boundBy: 1)
        XCTAssertTrue(reveal(more, in: app))
        more.tap()
        XCTAssertTrue(wait { (app.steppers["preparation.water"].value as? String)?.contains("3,5 Liter") == true })
        shoot(app, "ready-editing")
        let sun = app.buttons["preparation.exclude.sun"]
        XCTAssertTrue(reveal(sun, in: app))
        sun.tap()
        let restore = app.buttons["preparation.restore.sun"]
        XCTAssertTrue(reveal(restore, in: app))
        shoot(app, "ready-excluded")

        let own = app.textFields["preparation.addOwn"]
        XCTAssertTrue(reveal(own, in: app))
        own.tap()
        own.typeText("Fernglas\n")
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH 'preparation.rename.custom.'")).firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<12 where !app.buttons["preparation.edit.done"].isHittable { app.swipeDown() }
        app.buttons["preparation.edit.done"].tap()
        XCTAssertTrue(wait { progress.label == "1 von 14 eingepackt" }, progress.label)

        let share = app.buttons["preparation.check.share"]
        XCTAssertTrue(reveal(share, in: app))
        shoot(app, "ready-checks")
        share.tap()
        XCTAssertEqual(share.value as? String, "Erledigt")
        app.swipeUp()
        app.swipeUp()
        shoot(app, "ready-end")
    }

    @MainActor func testRoutePageLeadsHereAndKeepsTheChosenStart() {
        let app = launch("detail")
        let ready = app.buttons["Bereit machen"].firstMatch
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 15))
        for _ in 0..<14 where !(ready.exists && ready.isHittable) { app.swipeUp() }
        XCTAssertTrue(ready.isHittable)
        ready.tap()
        XCTAssertTrue(app.buttons["ready.date"].waitForExistence(timeout: 5))
        let tomorrow = app.buttons["route.tripStart.tomorrow"]
        if tomorrow.waitForExistence(timeout: 3) { tomorrow.tap() }
        let time = app.staticTexts["ready.time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        let chosen = time.label
        let water = app.buttons["preparation.item.water"]
        XCTAssertTrue(reveal(water, in: app))
        water.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // The tile opens the same screen, with the same start and what is already packed.
        let tile = app.buttons["route.preparation"]
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        for _ in 0..<6 where !tile.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(wait { tile.label.contains("1 von ") }, tile.label)
        tile.tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertEqual(time.label, chosen)
        XCTAssertTrue(app.buttons["preparation.showPacked"].exists)
    }

    @MainActor func testOutingKeepsTheMovedStart() {
        let app = launch("outing")
        let ready = app.buttons["outing.prepare"].firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 15))
        XCTAssertTrue(ready.wait(for: \.isHittable, toEqual: true, timeout: 6))
        ready.tap()
        let time = app.staticTexts["ready.time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        let before = time.label
        let track = app.otherElements["ready.track"]
        track.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: track.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.4)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(wait { time.label != before }, time.label)
        let moved = time.label
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(ready.waitForExistence(timeout: 5))
        XCTAssertTrue(ready.wait(for: \.isHittable, toEqual: true, timeout: 6))
        shoot(app, "ready-outing-after")
        app.buttons["outing.packing"].tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertEqual(time.label, moved)
    }

    // MARK: Helpers

    @MainActor private func launch(_ screen: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-light-mode", "--trailbuddy-review-screen", screen,
                               "-wanderful.interfaceLanguage", "de", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + extra
        app.launch()
        return app
    }

    @MainActor private func wait(_ condition: () -> Bool) -> Bool {
        for _ in 0..<25 { if condition() { return true }; RunLoop.current.run(until: .now + 0.2) }
        return condition()
    }

    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        // Before the day of the tour there are two buttons. The upper one covers the page.
        let main = ["ready.done", "ready.start"].map { app.buttons[$0] }
        for _ in 0..<14 {
            if element.exists, element.isHittable, main.allSatisfy({ !$0.exists || element.frame.maxY < $0.frame.minY }) { return true }
            let page = app.scrollViews.firstMatch
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 0.02, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
        }
        return element.exists && element.isHittable
    }

    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
