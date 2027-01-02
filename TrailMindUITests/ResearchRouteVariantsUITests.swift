import XCTest

final class ResearchRouteVariantsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor func testEnglishLightVariantOpensOwnDetail() { check(language: "en", appearance: "light") }
    @MainActor func testGermanDarkVariantOpensOwnDetail() { check(language: "de", appearance: "dark") }
    @MainActor func testLargestGermanTextVariantDisclosureReflows() { check(language: "de", appearance: "dark", largest: true) }

    @MainActor func testARouteWithoutAWebCheckSaysQuietlyWhereItComesFrom() {
        for (language, notice, appearance) in [
            ("en", "The way and its places come from OpenStreetMap, measured by GraphHopper. We have not looked up opening hours and closures online.", "light"),
            ("de", "Weg und Orte kommen aus der Karte von OpenStreetMap, gemessen hat GraphHopper. Öffnungszeiten und Sperrungen haben wir nicht im Internet nachgesehen.", "dark")
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-variants",
                "--trailmind-ui-web-unavailable", "-wanderful.interfaceLanguage", language, "--trailmind-ui-" + appearance + "-mode"]
            if language == "de" { app.launchArguments.append("--trailmind-ui-accessibility-xxxl") }
            app.launch()

            XCTAssertTrue(app.descendants(matching: .any)["planning.suggestions"].firstMatch.waitForExistence(timeout: 10))
            // Nothing failed, so nothing warns at first sight. The source stands at the end of the panel.
            XCTAssertFalse(app.buttons["planning.notesPeek"].exists)
            openPanel(app)
            let suggestions = panel(in: app)
            let disclosure = suggestions.descendants(matching: .any).matching(identifier: "route.origin").firstMatch
            XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
            for _ in 0..<12 where !disclosure.isHittable { suggestions.swipeUp() }
            XCTAssertTrue(disclosure.isHittable)
            XCTAssertEqual(disclosure.label, notice)
            capture(app, "web-unavailable-suggestions-" + language)

            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            for _ in 0..<10 where !route.isHittable { suggestions.swipeDown() }
            XCTAssertTrue(route.isHittable)
            route.tap()

            let detail = app.scrollViews["route.detail"]
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            let detailDisclosure = detail.descendants(matching: .any).matching(identifier: "route.origin").firstMatch
            for _ in 0..<10 where !detailDisclosure.isHittable { detail.swipeUp() }
            XCTAssertTrue(detailDisclosure.isHittable)
            XCTAssertEqual(detailDisclosure.label, notice)
            XCTAssertTrue(app.buttons["route.exportGPX"].exists)
            capture(app, "web-unavailable-detail-" + language)
            app.terminate()
        }
    }

    @MainActor func testGermanMultiDayComparisonOpensCompactRoute() {
        check(language: "de", appearance: "light", multiDay: true)
    }

    @MainActor private func check(language: String, appearance: String, largest: Bool = false, multiDay: Bool = false) {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-variants",
            "-wanderful.interfaceLanguage", language, "--trailmind-ui-" + appearance + "-mode"]
        if multiDay { app.launchArguments.append("--trailmind-ui-trip-variants") }
        if largest { app.launchArguments.append("--trailmind-ui-accessibility-xxxl") }
        app.launch()
        let disclosure = language == "de" ? "Geometrie geprüft, nicht eigens bewertet." : "Geometry checked, not separately quality reviewed."
        XCTAssertTrue(app.descendants(matching: .any)["planning.suggestions"].firstMatch.waitForExistence(timeout: 10))
        let take = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 5))
        if multiDay {
            for words in ["1 zusätzlicher Stopp", "+1,1 km", "+60 m Aufstieg"] { XCTAssertTrue(take.label.contains(words), take.label) }
        }
        // Each proposal is one tile. Everything else on the page belongs to the chosen one.
        let tile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "route.choose.",
            language == "de" ? "5,5 km" : "5.5 km")).firstMatch
        reach(tile, in: app)
        XCTAssertGreaterThanOrEqual(tile.frame.height, 44)
        if multiDay { XCTAssertTrue(tile.label.contains("Kompakt"), tile.label) }
        tile.tap()
        XCTAssertTrue(tile.wait(for: \.isSelected, toEqual: true, timeout: 4))
        XCTAssertTrue(take.label.contains(disclosure), take.label)
        capture(app, "variants-card-" + language + (largest ? "-xxxl" : "-" + appearance))
        openPanel(app)
        let note = app.descendants(matching: .any).matching(identifier: "route.variant.disclosure").firstMatch
        for _ in 0..<14 where !note.isHittable { panel(in: app).swipeUp(velocity: .slow) }
        XCTAssertTrue(note.label.contains(disclosure), note.label)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).count, 1, "One route, one button to take it.")
        capture(app, "variants-details-" + language + (largest ? "-xxxl" : "-" + appearance))
        reach(take, in: app)
        take.tap()
        let detail = app.scrollViews["route.detail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        let notice = app.descendants(matching: .any).matching(identifier: "route.variant.disclosure").firstMatch
        for _ in 0..<12 {
            if notice.exists && notice.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(notice.exists)
        XCTAssertFalse(app.staticTexts["route.quality.summary"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", language == "de" ? "5,5 km" : "5.5 km")).firstMatch.exists)
        if largest {
            // The start and export buttons stack at accessibility sizes.
            let start = app.buttons["route.startGuidance"]
            let export = app.buttons["route.exportGPX"]
            XCTAssertTrue(start.exists)
            XCTAssertTrue(export.exists)
            let firstAction = min(start.frame.minY, export.frame.minY)
            alignBottom(of: notice, above: firstAction, in: app)
            XCTAssertGreaterThan(notice.frame.minY, app.frame.minY + 100, "The disclosure remains below navigation")
            XCTAssertLessThan(notice.frame.maxY, firstAction, "The complete disclosure remains above the fixed actions")
        }
        if multiDay {
            let highlight = app.buttons["route.highlight.osm:node:9001"]
            for _ in 0..<10 where !highlight.isHittable { detail.swipeUp() }
            XCTAssertTrue(highlight.isHittable)
            capture(app, "nearby-highlights-de")
            highlight.tap()
            XCTAssertTrue(app.navigationBars["Routenkarte"].waitForExistence(timeout: 5))
        }
        capture(app, "variants-detail-" + language + (largest ? "-xxxl" : "-" + appearance))
        app.terminate()
    }

    /// At the largest text everything is one page, so a button can be above or below.
    @MainActor private func reach(_ button: XCUIElement, in app: XCUIApplication) {
        let page = panel(in: app)
        for _ in 0..<16 where !button.isHittable {
            if button.exists, button.frame.maxY < app.frame.midY { page.swipeDown(velocity: .slow) } else { page.swipeUp(velocity: .slow) }
        }
        XCTAssertTrue(button.isHittable)
    }

    /// With the largest text the panel is the page itself and answers to its name.
    @MainActor private func panel(in app: XCUIApplication) -> XCUIElement {
        app.scrollViews.matching(NSPredicate(format: "identifier IN %@", ["planning.panel", "planning.suggestions"])).firstMatch
    }

    /// The cards are in the panel. With the largest text everything is one long page.
    @MainActor private func openPanel(_ app: XCUIApplication) {
        let toggle = app.buttons["planning.panel.toggle"]
        guard toggle.waitForExistence(timeout: 5) else { return }
        toggle.tap()
        XCTAssertTrue(app.buttons["planning.startOver"].waitForExistence(timeout: 5))
    }

    // A full swipe can pass a disclosure entirely on smaller phones. Use
    // short drags in either direction and remeasure after the scroll settles.
    @MainActor private func alignBottom(of item: XCUIElement, above limit: CGFloat, in app: XCUIApplication) {
        let height = app.frame.height
        for _ in 0..<12 {
            let delta = item.frame.maxY - (limit - 28)
            if abs(delta) < 22 { return }
            let distance = min(height * 0.35, abs(delta))
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: delta > 0 ? 0.63 : 0.28))
            let end = start.withOffset(CGVector(dx: 0, dy: delta > 0 ? -distance : distance))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
