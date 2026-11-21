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

            let suggestions = app.scrollViews["planning.suggestions"]
            XCTAssertTrue(suggestions.waitForExistence(timeout: 10))
            let disclosure = suggestions.descendants(matching: .any).matching(identifier: "route.webResearchUnavailable").firstMatch
            XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
            for _ in 0..<6 where !disclosure.isHittable { suggestions.swipeUp() }
            XCTAssertTrue(disclosure.isHittable)
            XCTAssertEqual(disclosure.label, notice)
            capture(app, "web-unavailable-suggestions-" + language)

            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            for _ in 0..<10 where !route.isHittable { suggestions.swipeUp() }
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

    @MainActor private func check(language: String, appearance: String, largest: Bool = false) {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-variants",
            "-wanderful.interfaceLanguage", language, "--trailmind-ui-" + appearance + "-mode"]
        if largest { app.launchArguments.append("--trailmind-ui-accessibility-xxxl") }
        app.launch()
        let disclosure = language == "de" ? "Geometrie geprüft, nicht eigens bewertet." : "Geometry checked, not separately quality reviewed."
        let variant = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@ AND label CONTAINS %@",
            "route.open.", disclosure, language == "de" ? "Kürzer" : "Shorter")).firstMatch
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 10))
        for _ in 0..<20 {
            if variant.exists && variant.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(variant.isHittable)
        XCTAssertGreaterThanOrEqual(variant.frame.height, 44)
        XCTAssertTrue(variant.label.contains(language == "de" ? "5,5 km" : "5.5 km"))
        if largest {
            for _ in 0..<8 {
                if variant.frame.maxY < app.frame.maxY - 80 { break }
                app.swipeUp()
            }
        }
        capture(app, "variants-card-" + language + (largest ? "-xxxl" : "-" + appearance))
        variant.tap()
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
            let actions = app.buttons["route.exportGPX"]
            for _ in 0..<6 {
                if notice.frame.maxY + 12 < actions.frame.minY { break }
                let offset = min(100, notice.frame.maxY + 20 - actions.frame.minY)
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let from = origin.withOffset(CGVector(dx: app.frame.midX, dy: app.frame.height * 0.55))
                let to = origin.withOffset(CGVector(dx: app.frame.midX, dy: app.frame.height * 0.55 - offset))
                from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            XCTAssertGreaterThan(notice.frame.minY, app.frame.minY + 100, "The disclosure remains below navigation")
            XCTAssertLessThan(notice.frame.maxY, actions.frame.minY, "The complete disclosure remains above the fixed actions")
        }
        capture(app, "variants-detail-" + language + (largest ? "-xxxl" : "-" + appearance))
        app.terminate()
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
