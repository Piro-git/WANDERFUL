import XCTest

final class SavedRoutePhotoUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testSavedPhotoSourcePagerAndRouteOpening() {
        for extra in [[], ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl"]] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                "--trailmind-ui-saved-photo", "-wanderful.interfaceLanguage", "en"] + extra
            app.launch()
            XCTAssertTrue(app.buttons["tab.saved"].waitForExistence(timeout: 10))
            app.buttons["tab.saved"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["saved.populatedState"].firstMatch.waitForExistence(timeout: 10))
            let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "saved.photoSource.")).firstMatch
            for _ in 0..<6 where !source.isHittable { app.swipeUp() }
            XCTAssertTrue(source.waitForExistence(timeout: 10))
            XCTAssertTrue(source.isHittable)
            source.tap()
            XCTAssertTrue(app.navigationBars["Photo source"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["route.commons.credit"].label.contains("Synthetic fixture author"))
            XCTAssertFalse(app.scrollViews["route.detail"].exists)
            app.buttons["Done"].tap()
            let page = app.descendants(matching: .any)["route.media.pageControl"].firstMatch
            for _ in 0..<6 where !page.isHittable { app.swipeDown() }
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let y = source.frame.midY + 100
            origin.withOffset(CGVector(dx: source.frame.midX, dy: y))
                .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: 35, dy: y)))
            let predicate = NSPredicate(format: "value CONTAINS %@", "Route map")
            let expectation = XCTNSPredicateExpectation(predicate: predicate, object: page)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
            XCTAssertFalse(app.scrollViews["route.detail"].exists)
            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "saved.route.")).firstMatch
            for _ in 0..<6 where !route.isHittable { app.swipeUp() }
            XCTAssertTrue(route.isHittable)
            route.tap()
            XCTAssertTrue(app.scrollViews["route.detail"].waitForExistence(timeout: 8))
            app.terminate()
        }
    }
}
