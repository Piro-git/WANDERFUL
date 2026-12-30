import XCTest

final class SavedRoutePhotoUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testSavedPhotoSourcePagerAndRouteOpening() {
        for extra in [[], ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl"]] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                "--trailmind-ui-saved-photo", "-wanderful.interfaceLanguage", "en"] + extra
            launchAndOpenSaved(app)
            let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "saved.photoSource.")).firstMatch
            XCTAssertTrue(source.waitForExistence(timeout: 10))
            XCTAssertTrue(reveal(source, in: app))
            capture(app, name: extra.isEmpty ? "saved-photo-light" : "saved-photo-dark-large")
            source.tap()
            XCTAssertTrue(app.navigationBars["Photo source"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["route.commons.credit"].label.contains("Synthetic fixture author"))
            capture(app, name: extra.isEmpty ? "saved-source-light" : "saved-source-dark-large")
            XCTAssertFalse(app.scrollViews["route.detail"].exists)
            app.buttons["Done"].tap()
            let page = app.descendants(matching: .any)["route.media.pageControl"].firstMatch
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            XCTAssertTrue(reveal(page, in: app))
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let y = source.frame.midY + 100
            origin.withOffset(CGVector(dx: source.frame.midX, dy: y))
                .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: 35, dy: y)))
            let predicate = NSPredicate(format: "value CONTAINS %@", "Route map")
            let expectation = XCTNSPredicateExpectation(predicate: predicate, object: page)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
            XCTAssertFalse(app.scrollViews["route.detail"].exists)
            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "saved.route.")).firstMatch
            XCTAssertTrue(reveal(route, in: app))
            route.tap()
            XCTAssertTrue(app.scrollViews["route.detail"].waitForExistence(timeout: 8))
            app.terminate()
            app.launchArguments.append("--trailmind-ui-saved-photo-reopen")
            launchAndOpenSaved(app)
            let reopened = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "saved.photoSource.")).firstMatch
            XCTAssertTrue(reopened.waitForExistence(timeout: 10), "The persisted preview must reopen offline.")
            XCTAssertTrue(reveal(reopened, in: app))
            capture(app, name: extra.isEmpty ? "saved-reopened-light" : "saved-reopened-dark-large")
            app.terminate()
        }
    }

    @MainActor
    private func launchAndOpenSaved(_ app: XCUIApplication) {
        app.launch()
        let saved = tabButton(.saved, in: app)
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertTrue(saved.wait(for: \.isHittable, toEqual: true, timeout: 5))
        saved.press(forDuration: 0.15)
        XCTAssertTrue(saved.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["saved.populatedState"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<16 {
            if element.isHittable { return true }
            let bounds = app.frame
            let scrollUp = element.frame.midY > bounds.midY || element.frame == .zero
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollUp ? 0.70 : 0.35))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollUp ? 0.48 : 0.57))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        return element.isHittable
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

}
