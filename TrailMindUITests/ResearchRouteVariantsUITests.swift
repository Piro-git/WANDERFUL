import XCTest

final class ResearchRouteVariantsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor func testEnglishLightVariantOpensOwnDetail() { check(language: "en", appearance: "light") }
    @MainActor func testGermanDarkVariantOpensOwnDetail() { check(language: "de", appearance: "dark") }
    @MainActor func testLargestGermanTextVariantDisclosureReflows() { check(language: "de", appearance: "dark", largest: true) }

    @MainActor func testWebOutageShowsRoutedSuggestionsAndDetailInBothLanguages() {
        for (language, notice, appearance) in [
            ("en", "Web sources could not be verified. This route is based on map data and GraphHopper routing.", "light"),
            ("de", "Webquellen konnten nicht bestätigt werden. Diese Route basiert auf Kartendaten und der Routenberechnung von GraphHopper.", "dark")
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-variants",
                "--trailmind-ui-web-unavailable", "-wanderful.interfaceLanguage", language, "--trailmind-ui-" + appearance + "-mode"]
            if language == "de" { app.launchArguments.append("--trailmind-ui-accessibility-xxxl") }
            app.launch()

            XCTAssertTrue(app.descendants(matching: .any)["planning.suggestions"].firstMatch.waitForExistence(timeout: 10))
            // One line says so at first sight; the whole notice is in the panel.
            XCTAssertTrue(app.buttons["planning.notesPeek"].waitForExistence(timeout: 5))
            openPanel(app)
            let suggestions = panel(in: app)
            let disclosure = suggestions.descendants(matching: .any).matching(identifier: "route.webResearchUnavailable").firstMatch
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
            let detailDisclosure = detail.descendants(matching: .any).matching(identifier: "route.webResearchUnavailable").firstMatch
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
        let variant = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@ AND label CONTAINS %@",
            "route.card.open.", disclosure, multiDay ? "Kompakte Tour" : (language == "de" ? "Kürzer" : "Shorter"))).firstMatch
        XCTAssertTrue(app.descendants(matching: .any)["planning.suggestions"].firstMatch.waitForExistence(timeout: 10))
        openPanel(app)
        if multiDay {
            let primary = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                "route.card.open.", "1 zusätzlicher Stopp")).firstMatch
            XCTAssertTrue(primary.waitForExistence(timeout: 5))
            XCTAssertTrue(primary.label.contains("+1,1 km"))
            XCTAssertTrue(primary.label.contains("+60 m Aufstieg"))
        }
        for _ in 0..<20 {
            if variant.exists && variant.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(variant.isHittable)
        XCTAssertGreaterThanOrEqual(variant.frame.height, 44)
        XCTAssertTrue(variant.label.contains(language == "de" ? "5,5 km" : "5.5 km"))
        if largest {
            alignBottom(of: variant, above: app.frame.maxY - 80, in: app)
        }
        capture(app, "variants-card-" + language + (largest ? "-xxxl" : "-" + appearance))
        if largest {
            // The accessibility-sized card can be taller than the screen.
            // Tap its visible content below navigation, even when its center is offscreen.
            let visible = variant.frame.intersection(app.frame.insetBy(dx: 0, dy: 100))
            guard visible.height >= 44, visible.width >= 44 else {
                XCTFail("The route card must leave a reachable target below navigation.")
                return
            }
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: visible.midX, dy: visible.midY)).tap()
        } else {
            variant.tap()
        }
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
