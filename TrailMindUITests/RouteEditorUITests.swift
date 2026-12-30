import XCTest

/// Changing a finished route by hand and by command. Every answer comes from an offline fixture.
final class RouteEditorUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func open(_ screen: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-online-planning-allowed",
                               "--trailbuddy-review-screen", screen, "-AppleLanguages", "(de)", "-wanderful.interfaceLanguage", "de"] + extra
        app.launch()
        return app
    }

    @MainActor private func points(_ app: XCUIApplication, _ prefix: String = "editor.point.") -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
    }

    /// The markers move until the map has found its place.
    @MainActor private func settle(_ element: XCUIElement) {
        var frame = CGRect.null, calm = 0
        for _ in 0..<20 where calm < 3 {
            calm = element.frame == frame ? calm + 1 : 0
            frame = element.frame
            _ = element.waitForNonExistence(timeout: 0.3)
        }
    }

    @MainActor func testPointsAreDraggedAddedTakenOutAndBroughtBack() {
        let app = open("editor")
        let stop = points(app, "editor.point.osm").firstMatch, undo = app.buttons["editor.undo"], redo = app.buttons["editor.redo"]
        XCTAssertTrue(stop.waitForExistence(timeout: 12))
        XCTAssertFalse(undo.isEnabled)
        settle(stop)
        let stops = app.buttons["editor.stops"], before = stops.label

        // A stop dragged somewhere else.
        let from = stop.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 46, dy: 70)), withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        let own = points(app, "editor.point.via")
        XCTAssertEqual(own.count, 1)
        capture("editor-dragged")
        undo.tap()
        XCTAssertTrue(redo.wait(for: \.isEnabled, toEqual: true, timeout: 4))
        XCTAssertEqual(own.count, 0)

        // Holding the map adds a point of one's own.
        app.descendants(matching: .any)["editor.map"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.42)).press(forDuration: 0.8)
        XCTAssertTrue(own.firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertNotEqual(stops.label, before)

        // Tapping it offers to take it out again.
        own.firstMatch.tap()
        let remove = app.buttons["editor.remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 4))
        capture("editor-selected")
        remove.tap()
        XCTAssertTrue(stops.wait(for: \.label, toEqual: before, timeout: 8))
        XCTAssertEqual(own.count, 0)

        // Holding and pulling on sets the point where the finger lets go.
        let hold = app.descendants(matching: .any)["editor.map"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.42))
        hold.press(forDuration: 0.8, thenDragTo: hold.withOffset(CGVector(dx: 60, dy: 70)), withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(own.firstMatch.waitForExistence(timeout: 8))
        capture("editor-pulled")
    }

    @MainActor func testCommandsWordsAndTheListReachTheSameRoute() {
        let app = open("editor")
        let shorter = app.buttons["editor.command.shorter"]
        XCTAssertTrue(shorter.waitForExistence(timeout: 12))
        XCTAssertTrue(shorter.isHittable)
        XCTAssertGreaterThanOrEqual(shorter.frame.height, 44)
        shorter.tap()
        let undo = app.buttons["editor.undo"]
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Dafür ohne '")).firstMatch.waitForExistence(timeout: 4))

        app.buttons["editor.command.flatter"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Flacher finde ich hier'")).firstMatch.waitForExistence(timeout: 6))

        let words = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'editor.words'")).firstMatch
        words.tap()
        words.typeText("ohne den ersten Stopp")
        capture("editor-writing")
        app.buttons["editor.say"].tap()
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 8))

        app.buttons["editor.stops"].tap()
        XCTAssertTrue(app.buttons["editor.list.done"].waitForExistence(timeout: 5))
        capture("editor-list")
        app.buttons["editor.list.done"].tap()

        // Closing with changes asks first.
        app.buttons["editor.close"].tap()
        XCTAssertTrue(app.buttons["Verwerfen"].waitForExistence(timeout: 4))
    }

    @MainActor func testAChangedRouteReplacesTheOneOnTheDetailPage() {
        let app = open("detail")
        let adjust = app.buttons["route.adjust"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 12))
        let distance = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Strecke: '")).firstMatch
        XCTAssertTrue(distance.waitForExistence(timeout: 4))
        let before = distance.label
        if !adjust.isHittable { app.swipeUp(velocity: .slow) }
        adjust.tap()
        let shorter = app.buttons["editor.command.shorter"]
        XCTAssertTrue(shorter.waitForExistence(timeout: 8))
        shorter.tap()
        XCTAssertTrue(app.buttons["editor.undo"].wait(for: \.isEnabled, toEqual: true, timeout: 8))
        app.buttons["editor.done"].tap()
        XCTAssertTrue(adjust.waitForExistence(timeout: 8))
        XCTAssertNotEqual(distance.label, before)
        capture("detail-adjusted")
    }

    @MainActor func testTheEditorWorksWithTheLargestText() {
        let app = open("editor", ["--trailmind-ui-accessibility-xxxl"])
        let done = app.buttons["editor.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 12))
        XCTAssertTrue(done.isHittable)
        let shorter = app.buttons["editor.command.shorter"]
        // The map stays on top. A command counts as reachable once it is fully below it.
        let map = app.descendants(matching: .any)["editor.map"].firstMatch
        for _ in 0..<12 where !shorter.isHittable || shorter.frame.minY < map.frame.maxY {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let isAbove = shorter.exists && shorter.frame.minY < map.frame.maxY
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: isAbove ? 70 : -110)), withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        XCTAssertTrue(shorter.isHittable)
        XCTAssertLessThanOrEqual(shorter.frame.maxX, app.frame.maxX)
        capture("editor-xxxl")
        shorter.tap()
        XCTAssertTrue(app.buttons["editor.undo"].wait(for: \.isEnabled, toEqual: true, timeout: 8))
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
