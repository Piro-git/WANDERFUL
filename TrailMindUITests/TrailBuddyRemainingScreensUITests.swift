import XCTest

/// Visual fixtures never submit a planning request or use a real account/store.
final class TrailBuddyRemainingScreensUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor func testMissingLocalCoverageDoesNotLookLikeACompletedCheck() {
        for language in ["en", "de"] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                                   "--trailbuddy-review-screen", "conditions-unavailable", "-wanderful.interfaceLanguage", language]
            app.launch()
            let german = language == "de"
            let row = app.buttons["route.conditions.open"]
            XCTAssertTrue(row.waitForExistence(timeout: 8))
            XCTAssertTrue(row.label.contains(german ? "Lokale Meldungen nicht verfügbar" : "Local reports unavailable"), row.label)
            let message = german ? "Für diese Route konnte keine lokale Quelle geprüft werden."
                                 : "No local source could be checked for this route."
            XCTAssertTrue(app.staticTexts[message].waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", german ? "Geprüft:" : "Checked:")).firstMatch.exists)
            capture("local-coverage-unavailable-" + language)
            app.terminate()
        }
    }

    @MainActor func testWeatherStartControlsAndFinishAtLargestTextSize() {
        for language in ["en", "de"] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                                   "--trailbuddy-review-screen", "weather-loaded", "-wanderful.interfaceLanguage", language,
                                   "--trailmind-ui-accessibility-xxxl"]
            app.launch()
            let earlier = app.buttons["route.tripStart.earlier"]
            let later = app.buttons["route.tripStart.later"]
            let finish = app.descendants(matching: .any)["route.tripStart.finish"].firstMatch
            XCTAssertTrue(finish.waitForExistence(timeout: 10))
            // The accessibility-sized fixture header can push the finish time below the fold.
            if finish.frame.maxY > app.frame.maxY - 40 {
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.77))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.46))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
            }
            XCTAssertTrue(earlier.isHittable)
            XCTAssertTrue(later.isHittable)
            XCTAssertEqual(earlier.label, language == "de" ? "Eine Stunde früher starten" : "Start one hour earlier")
            XCTAssertEqual(later.label, language == "de" ? "Eine Stunde später starten" : "Start one hour later")
            XCTAssertGreaterThanOrEqual(earlier.frame.height, 44)
            XCTAssertGreaterThanOrEqual(later.frame.height, 44)
            XCTAssertTrue(finish.label.contains(language == "de" ? "Ziel ~" : "Finish ~"), finish.label)
            XCTAssertGreaterThanOrEqual(finish.frame.minY, later.frame.maxY)
            XCTAssertLessThanOrEqual(finish.frame.maxX, app.frame.maxX)
            XCTAssertLessThanOrEqual(finish.frame.maxY, app.frame.maxY)
            capture("weather-finish-xxxl-" + language)
            let originalFinish = finish.label
            let credit = app.descendants(matching: .any)["route.weather.attribution"].firstMatch
            later.tap()
            XCTAssertTrue(credit.waitForExistence(timeout: 8))
            XCTAssertNotEqual(finish.label, originalFinish)
            earlier.tap()
            XCTAssertTrue(finish.wait(for: \.label, toEqual: originalFinish, timeout: 8))
            XCTAssertTrue(credit.waitForExistence(timeout: 8))
            app.terminate()
        }
    }

    @MainActor func testForecastAttributionAndOptionalPackingPermission() {
        for screen in ["weather-tile", "weather-loaded", "preparation-weather"] {
            let app = XCUIApplication()
            let packing = screen == "preparation-weather"
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                                   "--trailbuddy-review-screen", screen, "-wanderful.interfaceLanguage", packing ? "de" : "en",
                                   packing ? "--trailmind-ui-dark-mode" : "--trailmind-ui-light-mode"]
            app.launch()
            let credit = app.descendants(matching: .any)["route.weather.attribution"].firstMatch
            XCTAssertTrue(credit.waitForExistence(timeout: 8), screen)
            for _ in 0..<8 where !credit.isHittable { app.swipeUp() }
            XCTAssertTrue(credit.isHittable)
            XCTAssertTrue(credit.label.contains("Apple Weather"), credit.label)
            XCTAssertTrue(credit.label.contains(packing ? "Datenquellen" : "Other data sources"), credit.label)
            XCTAssertGreaterThanOrEqual(credit.frame.height, 44)
            capture(screen + "-attribution")
            if packing {
                let suggest = app.buttons["preparation.suggest"]
                for _ in 0..<18 where !suggest.isHittable { app.swipeUp() }
                XCTAssertTrue(suggest.isHittable)
                suggest.tap()
                let notice = app.staticTexts["planning.permission.packing"].firstMatch
                XCTAssertTrue(notice.waitForExistence(timeout: 5))
                XCTAssertTrue(notice.label.contains("Google Gemini") && notice.label.contains("Tourart"), notice.label)
                XCTAssertEqual(app.buttons["planning.permission.allow"].label, "Erlauben & Extras vorschlagen")
                let later = app.buttons["planning.permission.later"]
                XCTAssertTrue(later.wait(for: \.isHittable, toEqual: true, timeout: 5))
                later.tap()
                let dismissed = notice.waitForNonExistence(timeout: 8)
                if !dismissed { capture("packing-after-not-now") }
                XCTAssertTrue(dismissed)
                XCTAssertTrue(suggest.isEnabled)
            }
            app.terminate()
        }
    }

    @MainActor func testLanguageChoiceUpdatesContinueButtonBeforeSaving() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailbuddy-review-screen", "language", "-wanderful.interfaceLanguage", "en"]
        app.launch()
        let next = app.buttons["languageSelection.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        for (code, title) in [("de", "Weiter"), ("en", "Continue")] {
            let option = app.buttons["languageSelection.\(code)"]
            XCTAssertTrue(option.wait(for: \.isHittable, toEqual: true, timeout: 5))
            // Keep each tap down long enough to register on a busy simulator.
            option.press(forDuration: 0.15)
            XCTAssertTrue(option.wait(for: \.isSelected, toEqual: true, timeout: 5))
            XCTAssertTrue(next.wait(for: \.label, toEqual: title, timeout: 5), next.label)
        }
    }

    @MainActor func testGermanSavedEmptyState() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailbuddy-review-screen", "saved-empty", "-wanderful.interfaceLanguage", "de"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch nichts gespeichert"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Speichere eine berechnete Route auf ihrer Detailseite, damit sie hier erscheint."].exists)
    }

    @MainActor func testTrailProfileEditorUsesSelectedLanguage() {
        for (language, heading, duration) in [
            ("de", "Wanderprofil bearbeiten", "1–2 Stunden"),
            ("en", "Edit Trail Profile", "1–2 hours")
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailbuddy-review-screen", "trail-profile", "-wanderful.interfaceLanguage", language]
            app.launch()
            XCTAssertTrue(app.navigationBars[heading].waitForExistence(timeout: 10), language)
            let durationLabel = app.staticTexts[duration]
            for _ in 0..<5 where !durationLabel.isHittable { app.swipeUp() }
            XCTAssertTrue(durationLabel.exists, language)
            app.terminate()
        }
    }

    @MainActor func testTrailProfileSummaryUsesSelectedLanguage() {
        for (language, activity, duration, experiences) in [
            ("de", "Wandern", "1 Std.–2 Std.", "Aussichtspunkte, Wälder"),
            ("en", "Hiking", "1 hr–2 hr", "Viewpoints, Forests")
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailbuddy-review-screen", "trail-profile-summary", "-wanderful.interfaceLanguage", language]
            app.launch()
            let elements = app.descendants(matching: .any)
            XCTAssertTrue(elements.matching(NSPredicate(format: "label CONTAINS %@", activity)).firstMatch.waitForExistence(timeout: 10), language)
            XCTAssertTrue(elements.matching(NSPredicate(format: "label CONTAINS %@", duration)).firstMatch.exists, language)
            XCTAssertTrue(elements.matching(NSPredicate(format: "label CONTAINS %@", experiences)).firstMatch.exists, language)
            app.terminate()
        }
    }

    @MainActor func testOptionalAppleSignInCanBeSkippedInBothLanguages() {
        for language in ["en", "de"] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                                   "--trailbuddy-review-screen", "onboarding-account", "-wanderful.interfaceLanguage", language]
            app.launch()
            let apple = app.descendants(matching: .any)["onboarding.account.apple"].firstMatch
            let later = app.buttons["onboarding.secondary"]
            XCTAssertTrue(apple.waitForExistence(timeout: 10))
            XCTAssertTrue(apple.isHittable)
            XCTAssertTrue(later.isHittable)
            XCTAssertGreaterThanOrEqual(later.frame.height, 44)
            XCTAssertGreaterThanOrEqual(later.frame.width, 44)
            XCTAssertEqual(later.label, language == "de" ? "Später" : "Later")
            capture("account-before-skip-" + language)
            later.tap()
            let firstRoute = app.buttons["onboarding.firstRoute.later"]
            let advanced = firstRoute.waitForExistence(timeout: 8)
            if !advanced { capture("account-after-skip-" + language) }
            XCTAssertTrue(advanced, language)
            XCTAssertEqual(firstRoute.label, language == "de" ? "Erst mal umsehen" : "Look around first")
            XCTAssertGreaterThanOrEqual(firstRoute.frame.height, 44)
            XCTAssertFalse(app.staticTexts["onboarding.account.error"].exists)
            app.terminate()
        }
    }

    @MainActor func testSignedOutAccountDisablesDeletionAndExplainsSubscriptionInBothLanguages() {
        for language in ["en", "de"] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
                                   "--trailbuddy-review-screen", "account", "-wanderful.interfaceLanguage", language]
            app.launch()
            let apple = app.descendants(matching: .any)["account.apple.signIn"].firstMatch
            XCTAssertTrue(apple.waitForExistence(timeout: 10))
            XCTAssertTrue(apple.isHittable)
            let delete = app.buttons["account.delete"]
            XCTAssertTrue(delete.exists)
            XCTAssertFalse(delete.isEnabled)
            XCTAssertEqual(delete.label, language == "de" ? "Konto löschen" : "Delete account")
            let warning = language == "de" ? "Das Löschen deines Kontos kündigt kein App-Store-Abonnement."
                                           : "Deleting your account does not cancel an App Store subscription."
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", warning)).firstMatch.exists)
            app.terminate()
        }
    }

    @MainActor func testProfileHidesAccountSectionWhileAccountsAreDisabled() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailbuddy-review-screen", "profile", "-wanderful.interfaceLanguage", "en"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 10))

        let accountSection = app.descendants(matching: .any).matching(NSPredicate(
            format: "label ==[c] %@ OR label == %@",
            "Account", "Saved routes and packing lists remain on this iPhone."
        )).firstMatch
        let language = app.descendants(matching: .any).matching(identifier: "profile.language").firstMatch
        for _ in 0..<8 {
            XCTAssertFalse(accountSection.exists)
            if language.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(language.isHittable)
        XCTAssertFalse(accountSection.exists)
    }

    @MainActor func testLightScreens() { captureScreens(variant: "light", arguments: ["--trailmind-ui-light-mode"]) }
    @MainActor func testDarkScreens() { captureScreens(variant: "dark", arguments: ["--trailmind-ui-dark-mode"]) }
    @MainActor func testLargestTextScreens() {
        captureScreens(variant: "xxxl", arguments: ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl",
            "-UIAccessibilityDarkerSystemColorsEnabled", "YES", "-UIAccessibilityReduceMotionEnabled", "YES"])
    }

    @MainActor func testPolishedLargestLayouts() {
        let screens = ["profile", "about", "privacy", "help", "copilot", "trail-profile", "research-fit", "research-highlights",
            "research-limitations", "research-summary", "research-clarification"]
            + ["welcome", "experience", "distance", "companions", "interests", "buddy", "trust", "online-planning", "location", "first-route"].map { "onboarding-" + $0 }
        captureScreens(variant: "xxxl", arguments: ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl",
            "-UIAccessibilityDarkerSystemColorsEnabled", "YES", "-UIAccessibilityReduceMotionEnabled", "YES"], screens: screens)
    }

    @MainActor func testResearchSnippetAppearances() {
        for (variant, arguments) in [("light", ["--trailmind-ui-light-mode"]), ("dark", ["--trailmind-ui-dark-mode"]),
            ("xxxl", ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl", "-UIAccessibilityReduceMotionEnabled", "YES"])] {
            captureScreens(variant: variant, arguments: arguments, screens: ["research-web"])
        }
    }

    @MainActor func testSupplementaryDetails() {
        let screens = ["photo-source", "weather-loaded", "stays-details", "research-web"]
        for (variant, arguments) in [("light", ["--trailmind-ui-light-mode"]), ("dark", ["--trailmind-ui-dark-mode"]),
            ("xxxl", ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl", "-UIAccessibilityReduceMotionEnabled", "YES"])] {
            captureScreens(variant: variant, arguments: arguments, screens: screens)
        }
    }

    @MainActor private func captureScreens(variant: String, arguments: [String], screens requestedScreens: [String]? = nil) {
        let screens = ["saved-empty", "saved", "profile", "about", "privacy", "help", "trail-profile", "account", "language", "preparation", "copilot",
            "weather", "stays", "conditions", "offline", "wishes", "research-fit", "research-highlights",
            "research-limitations", "research-summary", "research-clarification", "research-stops", "terrain-entry", "paywall", "onboarding-loading", "onboarding-recovery"]
            + ["welcome", "experience", "distance", "companions", "interests", "buddy", "trust", "online-planning", "location", "first-route"].map { "onboarding-" + $0 }
        for screen in requestedScreens ?? screens {
            let app = XCUIApplication()
            var extra: [String] = []
            if screen == "stays" || screen == "stays-details" { extra = ["--trailmind-ui-stays"] }
            if screen == "wishes" { extra = ["--trailmind-ui-wishes"] }
            if screen == "photo-source" { extra = ["--trailmind-ui-photo-source"] }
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
                // The pinned button below must not catch the tap.
                let start = app.buttons["ready.start"]
                for _ in 0..<8 {
                    if item.exists && item.isHittable && item.frame.maxY < start.frame.minY { break }
                    app.swipeUp(velocity: .slow)
                }
                XCTAssertTrue(item.isHittable)
                let previous = item.value as? String
                item.tap()
                XCTAssertNotEqual(item.value as? String, previous)
                item.tap()
                XCTAssertEqual(item.value as? String, previous)
                for _ in 0..<4 { app.swipeDown() }
            }
            if screen == "stays-details" {
                let places = app.buttons["View places (1)"]
                XCTAssertTrue(places.waitForExistence(timeout: 5))
                places.tap()
                let details = app.buttons["Details and sources"]
                for _ in 0..<12 {
                    if details.isHittable { break }
                    app.swipeUp()
                }
                XCTAssertTrue(details.isHittable)
                details.tap()
            }
            if screen == "research-web" {
                let research = app.buttons["route.evidence.originalResearch"]
                for _ in 0..<15 {
                    if research.isHittable { break }
                    app.swipeUp()
                }
                XCTAssertTrue(research.isHittable)
                research.tap()
                let title = app.staticTexts["Web research with Google"]
                for _ in 0..<12 {
                    if title.isHittable { break }
                    app.swipeUp()
                }
                XCTAssertTrue(title.isHittable)
                let snippet = app.webViews.firstMatch
                XCTAssertTrue(snippet.waitForExistence(timeout: 5))
                for _ in 0..<25 {
                    if snippet.isHittable && snippet.frame.minY >= 120 && snippet.frame.maxY < app.frame.height - 20 { break }
                    if snippet.frame.minY < 120 { app.swipeDown() } else { app.swipeUp() }
                }
                XCTAssertTrue(snippet.isHittable)
            }
            capture("round2-\(screen)-\(variant)")
            if ["profile", "about", "privacy", "help", "trail-profile", "preparation", "offline", "onboarding-interests", "onboarding-trust", "onboarding-first-route", "research-stops", "paywall", "stays-details", "research-web", "weather-loaded"].contains(screen) {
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
