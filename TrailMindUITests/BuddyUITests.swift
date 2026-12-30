import XCTest

/// Dressing Buddy in the onboarding and later in the profile.
final class BuddyUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testTheChosenBuddyComesAlongFromOnboardingToProfile() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "onboarding", "--trailmind-ui-light-mode",
                               "-wanderful.interfaceLanguage", "de"]
        app.launch()
        let next = app.buttons["onboarding.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        next.tap()
        for title in ["Wie oft bist du draußen unterwegs?", "Was fühlt sich für dich nach einem angenehmen Tag an?"] {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), title)
            next.tap()
        }
        let dog = app.buttons["onboarding.companion.dog"]
        XCTAssertTrue(dog.waitForExistence(timeout: 5))
        dog.tap()
        next.tap()
        XCTAssertTrue(app.staticTexts["Was macht für dich einen schönen Tag draußen aus?"].waitForExistence(timeout: 5))
        next.tap()

        // The first look follows the answers, then the person takes over.
        XCTAssertTrue(app.staticTexts["Wähl deinen Buddy"].waitForExistence(timeout: 5))
        XCTAssertTrue(wait { self.look(in: app).contains("Hund") }, look(in: app))
        let winter = app.buttons["buddy.option.winter"]
        for _ in 0..<4 where winter.frame.maxY > next.frame.minY {
            app.buttons["buddy.option.scout"].swipeUp(velocity: .slow)
        }
        winter.tap()
        XCTAssertTrue(wait { app.buttons["buddy.option.winter"].isSelected })
        app.buttons["Kopf"].firstMatch.tap()
        let hat = app.buttons["buddy.option.flower-crown"]
        XCTAssertTrue(hat.waitForExistence(timeout: 5))
        for _ in 0..<4 where hat.frame.maxY > next.frame.minY {
            app.buttons["buddy.option.beanie"].swipeUp(velocity: .slow)
        }
        hat.tap()
        XCTAssertTrue(wait { hat.isSelected })
        let chosen = look(in: app)
        shoot(app, "buddy-onboarding")
        next.tap()

        XCTAssertTrue(app.staticTexts["Berechnete Routen. Ehrliche Hinweise."].waitForExistence(timeout: 5))
        next.tap()
        let later = app.buttons["onboarding.onlinePlanning.later"]
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        later.tap()
        XCTAssertTrue(app.staticTexts["Direkt vor deiner Haustür starten"].waitForExistence(timeout: 5))
        next.tap()
        let decline = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Don", "Nicht")).firstMatch
        if decline.waitForExistence(timeout: 5) { decline.tap() }
        let lookAround = app.buttons["onboarding.firstRoute.later"]
        XCTAssertTrue(lookAround.waitForExistence(timeout: 8))
        lookAround.tap()

        XCTAssertTrue(app.buttons["home.typeInstead"].waitForExistence(timeout: 10))
        shoot(app, "buddy-home")
        app.tabBars.buttons["Profil"].tap()
        app.buttons["profile.buddy"].tap()
        XCTAssertTrue(app.buttons["buddy.done"].waitForExistence(timeout: 5))
        XCTAssertEqual(look(in: app), chosen)

        // A surprise is always something new.
        app.buttons["buddy.shuffle"].tap()
        XCTAssertTrue(wait { self.look(in: app) != chosen })
        app.buttons["buddy.done"].tap()
        XCTAssertTrue(app.buttons["profile.buddy"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        shoot(app, "buddy-profile")
    }

    @MainActor private func look(in app: XCUIApplication) -> String {
        app.descendants(matching: .any)["buddy.stage"].firstMatch.value as? String ?? ""
    }

    @MainActor private func wait(_ condition: () -> Bool) -> Bool {
        for _ in 0..<25 { if condition() { return true }; RunLoop.current.run(until: .now + 0.2) }
        return condition()
    }

    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
