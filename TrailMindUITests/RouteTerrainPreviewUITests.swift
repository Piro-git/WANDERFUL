import XCTest

final class RouteTerrainPreviewUITests: XCTestCase {
    @MainActor
    func testFlyoverRunsAndReturnsControlToTheUser() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-evidence",
                               "--trailmind-ui-terrain", "-wanderful.interfaceLanguage", "de"]
        app.launch()
        let flyover = app.buttons["route.terrain.flyover"]
        XCTAssertTrue(flyover.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["route.terrain.done"].exists)
        attach(app, "3D preview — overview")
        flyover.tap()
        XCTAssertFalse(flyover.isEnabled, "The button stays disabled while the camera flies.")
        Thread.sleep(forTimeInterval: 6)
        attach(app, "3D preview — during flyover")
        let enabled = NSPredicate(format: "isEnabled == true")
        expectation(for: enabled, evaluatedWith: flyover)
        waitForExpectations(timeout: 45)
        attach(app, "3D preview — after flyover")
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
