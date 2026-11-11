import XCTest

/// Visual fixtures never submit a planning request or use a real account/store.
final class TrailBuddyRemainingScreensUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor func testLightScreens() { captureScreens(variant: "light", arguments: ["--trailmind-ui-light-mode"]) }
    @MainActor func testDarkScreens() { captureScreens(variant: "dark", arguments: ["--trailmind-ui-dark-mode"]) }
    @MainActor func testLargestTextScreens() {
        captureScreens(variant: "xxxl", arguments: ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl",
            "-UIAccessibilityDarkerSystemColorsEnabled", "YES", "-UIAccessibilityReduceMotionEnabled", "YES"])
    }

    @MainActor private func captureScreens(variant: String, arguments: [String]) {
        let screens = ["saved-empty", "saved", "profile", "about", "privacy", "help", "trail-profile", "account", "language", "preparation", "copilot",
            "weather", "stays", "conditions", "offline", "wishes", "research-fit", "research-highlights",
            "research-limitations", "research-summary", "research-clarification", "research-stops", "terrain-entry", "paywall", "onboarding-loading", "onboarding-recovery"]
            + ["welcome", "activity", "distance", "route-shape", "effort", "interests", "trust", "ready"].map { "onboarding-" + $0 }
        for screen in screens {
            let app = XCUIApplication()
            var extra: [String] = []
            if screen == "stays" { extra = ["--trailmind-ui-stays"] }
            if screen == "wishes" { extra = ["--trailmind-ui-wishes"] }
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                "--trailbuddy-review-screen", screen, "-wanderful.interfaceLanguage", "en"] + arguments + extra
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8), screen)
            XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 8), screen)
            Thread.sleep(forTimeInterval: 0.7)
            if screen == "saved" {
                XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "saved.remove.")).firstMatch.waitForExistence(timeout: 5))
            }
            if screen == "language" {
                let button = app.buttons["languageSelection.continue"]
                XCTAssertTrue(button.isHittable)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            }
            if screen.hasPrefix("onboarding-") && !["onboarding-loading", "onboarding-recovery"].contains(screen) {
                let button = app.buttons["onboarding.continue"]
                XCTAssertTrue(button.isHittable, screen)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            }
            if screen == "paywall" {
                XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "premium.subscribe.")).firstMatch.exists,
                    "The disabled store must not expose a priced product.")
            }
            if ["about", "privacy", "help"].contains(screen) {
                let identifier = screen == "about" ? "about.section.currentCapabilities"
                    : screen == "privacy" ? "about.destination.privacyAndData" : "about.destination.helpAndSafety"
                let target = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
                for _ in 0..<35 {
                    if target.exists && target.isHittable { break }
                    app.swipeUp()
                }
                XCTAssertTrue(target.isHittable, screen)
                if screen != "about" { target.tap() }
                Thread.sleep(forTimeInterval: 0.5)
            }
            if screen == "preparation" {
                let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "preparation.item.")).firstMatch
                for _ in 0..<8 {
                    if item.exists && item.isHittable { break }
                    app.swipeUp()
                }
                XCTAssertTrue(item.isHittable)
                let previous = item.value as? String
                item.tap()
                XCTAssertNotEqual(item.value as? String, previous)
                item.tap()
                XCTAssertEqual(item.value as? String, previous)
                for _ in 0..<8 { app.swipeDown() }
            }
            capture("round2-\(screen)-\(variant)")
            if ["profile", "about", "privacy", "help", "trail-profile", "preparation", "offline", "onboarding-interests", "onboarding-trust", "onboarding-ready", "research-stops", "paywall"].contains(screen) {
                app.swipeUp()
                capture("round2-\(screen)-scrolled-\(variant)")
            }
            if screen == "terrain-entry" {
                let map = app.buttons["route.map.open"].firstMatch
                XCTAssertTrue(map.isHittable)
                if map.isHittable {
                    for _ in 0..<4 {
                        if app.buttons["route.terrain.open"].exists { break }
                        map.tap()
                        Thread.sleep(forTimeInterval: 0.6)
                    }
                    XCTAssertTrue(app.buttons["route.terrain.open"].waitForExistence(timeout: 5))
                    capture("round2-terrain-button-\(variant)")
                }
            }
            app.terminate()
        }
    }

    @MainActor private func capture(_ name: String) {
        Thread.sleep(forTimeInterval: 0.3)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
