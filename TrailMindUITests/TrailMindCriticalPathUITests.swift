import XCTest

final class TrailMindCriticalPathUITests: XCTestCase {
    private enum Scenario: String {
        case onboarding
        case onboardingLoading = "onboarding-loading"
        case core
        case premium
        case failOnce = "fail-once"
        case noRoutes = "no-routes"
        case researchComplete = "research-complete"
        case researchPartial = "research-partial"
        case researchFallback = "research-fallback"
        case researchClarification = "research-clarification"
        case guidance
        case guidanceOffRoute = "guidance-off-route"
        case guidanceComplete = "guidance-complete"
        case guidanceDenied = "guidance-denied"
        case guidanceReducedAccuracy = "guidance-reduced-accuracy"
        case guidanceRestricted = "guidance-restricted"
        case guidanceDirect = "guidance-direct"
    }

    private let pointToPointRouteID = "11111111-1111-4111-8111-111111111111"
    private let accessibilityStressArguments = [
        "--trailmind-ui-accessibility-xxxl",
        "--trailmind-ui-dark-mode",
        "-UIAccessibilityDarkerSystemColorsEnabled",
        "YES",
        "-UIAccessibilityReduceMotionEnabled",
        "YES"
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOnboardingCompletesIntoDeterministicHome() {
        let app = launch(.onboarding)
        let continueButton = app.buttons["onboarding.continue"]

        XCTAssertTrue(
            app.staticTexts["Say what you feel like. We’ll find the way."]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            tap(continueButton, until: app.staticTexts["How often do you head outside?"]),
            "The welcome action should advance to the first question."
        )
        // A single-choice answer moves on by itself.
        app.buttons["onboarding.experience.regular"].tap()
        XCTAssertTrue(app.staticTexts["What feels like a comfortable day?"].waitForExistence(timeout: 5))
        app.buttons["onboarding.distance.15"].tap()

        XCTAssertTrue(app.staticTexts["Who usually comes along?"].waitForExistence(timeout: 5))
        app.buttons["onboarding.companion.dog"].tap()
        continueButton.tap()

        XCTAssertTrue(app.staticTexts["What makes a day outside feel worth it?"].waitForExistence(timeout: 5))
        app.buttons["onboarding.interest.views"].tap()
        continueButton.tap()

        XCTAssertTrue(app.staticTexts["Choose your Buddy"].waitForExistence(timeout: 5))
        continueButton.tap()

        XCTAssertTrue(
            app.staticTexts["Routed options. Honest guidance."].waitForExistence(timeout: 5),
            "Continue should advance to the planning-safety step."
        )
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["Allow once, then just plan."].waitForExistence(timeout: 5),
            "Onboarding should ask for online planning once."
        )
        XCTAssertTrue(waitForLabel("Allow online planning", on: continueButton))
        XCTAssertTrue(app.buttons["onboarding.onlinePlanning.later"].exists)
        continueButton.tap()

        XCTAssertTrue(app.staticTexts["Start right from your door"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["onboarding.back"].exists, "The pre-alert screen leads only to the system prompt.")
        passLocationStep(in: app)

        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 5))
        let wish = element("onboarding.firstRoute.wish", in: app)
        XCTAssertTrue(wish.waitForExistence(timeout: 5))
        XCTAssertEqual(wish.value as? String, "Scenic loop hike, about 10–15 km, with my dog, with views")
        XCTAssertTrue(waitForLabel("Plan my first route", on: continueButton))
        XCTAssertFalse(continueButton.isEnabled, "A typed start place is needed without location access.")
        XCTAssertEqual(
            element("onboarding.firstRoute.locationNote", in: app).label,
            "Location access is off, so type a place to start.",
            "The first-route screen should reflect the declined location prompt."
        )

        let place = app.textFields["onboarding.firstRoute.place"]
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        place.tap()
        place.typeText("Ilsenburg")
        XCTAssertTrue(waitUntilHittable(continueButton, in: app))
        XCTAssertTrue(continueButton.isEnabled)
        continueButton.tap()
        XCTAssertTrue(
            element("planning.suggestions", in: app).waitForExistence(timeout: 15),
            "The prepared first route should plan straight from Home."
        )
    }

    @MainActor
    func testLanguageSelectionContinuesIntoLocalizedOnboarding() {
        for (language, welcome, firstQuestion) in [
            ("de", "Sag, worauf du Lust hast. Wir finden den Weg.", "Wie oft bist du draußen unterwegs?"),
            ("en", "Say what you feel like. We’ll find the way.", "How often do you head outside?")
        ] {
            let app = XCUIApplication()
            // The Release simulator uses the real defaults and ignores Debug-only test arguments.
            // Start both launches at the language picker, even after the first choice was saved.
            app.launchArguments = [
                "--trailmind-ui-testing", "--trailmind-ui-scenario", "onboarding", "--trailmind-ui-language-onboarding",
                "-wanderful.didChooseInterfaceLanguage", "NO", "-hasCompletedTrailMindOnboarding", "NO"
            ]
            app.launch()
            let languageButton = app.buttons["languageSelection.\(language)"]
            XCTAssertTrue(languageButton.waitForExistence(timeout: 10), language)
            XCTAssertTrue(languageButton.wait(for: \.isHittable, toEqual: true, timeout: 5))
            languageButton.press(forDuration: 0.15)
            let confirm = app.buttons["languageSelection.continue"]
            XCTAssertTrue(languageButton.wait(for: \.isSelected, toEqual: true, timeout: 5))
            XCTAssertTrue(waitForLabel(language == "de" ? "Weiter" : "Continue", on: confirm))
            confirm.tap()
            XCTAssertTrue(app.staticTexts[welcome].waitForExistence(timeout: 10), language)
            let summary = app.staticTexts["onboarding.welcome.summary"]
            let next = app.buttons["onboarding.continue"]
            XCTAssertTrue(summary.waitForExistence(timeout: 5))
            XCTAssertLessThanOrEqual(summary.frame.maxY, next.frame.minY - 6, language)
            captureScreen(named: "onboarding-welcome-" + language)
            XCTAssertTrue(next.wait(for: \.isHittable, toEqual: true, timeout: 5))
            if language == "de" {
                next.tap()
            } else {
                // Check the space between the title and arrow as well as a normal tap.
                next.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)).tap()
            }
            XCTAssertTrue(app.staticTexts[firstQuestion].waitForExistence(timeout: 10), language)
            #if !DEBUG
            // Release persists native progress. A normal relaunch must keep
            // both the chosen language and the current onboarding question.
            app.terminate()
            app.launchArguments = []
            app.launch()
            XCTAssertTrue(app.staticTexts[firstQuestion].waitForExistence(timeout: 10), language)
            XCTAssertFalse(app.buttons["languageSelection.continue"].exists)
            captureScreen(named: "onboarding-resumed-" + language)
            #endif
            // Save the welcome step before the next language starts.
            let back = app.buttons["onboarding.back"]
            XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 5), language)
            back.press(forDuration: 0.15)
            XCTAssertTrue(app.staticTexts[welcome].waitForExistence(timeout: 10), language)
            app.terminate()
        }
    }

    @MainActor
    func testGermanOnboardingShowsLocalizedChoicesAndWish() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "onboarding", "-wanderful.interfaceLanguage", "de"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Sag, worauf du Lust hast. Wir finden den Weg."].waitForExistence(timeout: 10))
        let next = app.buttons["onboarding.continue"]
        next.tap()
        XCTAssertTrue(app.staticTexts["Wie oft bist du draußen unterwegs?"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["onboarding.back"].label, "Vorheriger Schritt")
        app.buttons["onboarding.experience.beginner"].tap()
        XCTAssertTrue(app.staticTexts["Was fühlt sich für dich nach einem angenehmen Tag an?"].waitForExistence(timeout: 5))
        // Each comfort option keeps its own description.
        XCTAssertEqual(
            app.buttons["onboarding.distance.25"].label,
            "15–25 km, Ein längerer Tag, wenn Route und Bedingungen passen"
        )
        app.buttons["onboarding.distance.25"].tap()
        XCTAssertTrue(app.staticTexts["Mit wem bist du meistens unterwegs?"].waitForExistence(timeout: 5))
        let dog = app.buttons["onboarding.companion.dog"]
        XCTAssertEqual(dog.value as? String, "Nicht ausgewählt")
        dog.tap()
        XCTAssertEqual(dog.value as? String, "Ausgewählt")
        XCTAssertTrue(dog.label.hasPrefix("Mit Hund"))
    }

    @MainActor
    func testOnboardingWithoutAnswersPreparesAPlainWish() {
        let app = launch(.onboarding)
        let continueButton = app.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(continueButton, until: app.staticTexts["How often do you head outside?"]))

        // Every question is optional; Continue without an answer adds no default.
        for title in ["What feels like a comfortable day?",
                      "Who usually comes along?", "What makes a day outside feel worth it?", "Choose your Buddy",
                      "Routed options. Honest guidance."] {
            continueButton.tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), title)
        }
        continueButton.tap()
        skipOnlinePlanningStep(in: app)
        passLocationStep(in: app)

        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 5))
        let wish = element("onboarding.firstRoute.wish", in: app)
        XCTAssertTrue(wish.waitForExistence(timeout: 5))
        XCTAssertEqual(wish.value as? String, "Scenic loop hike")
        let later = app.buttons["onboarding.firstRoute.later"]
        XCTAssertTrue(waitUntilHittable(later, in: app))
        XCTAssertTrue(tap(later, until: app.buttons["home.typeInstead"]), "Look around first should open Home.")
    }

    @MainActor
    func testOnboardingSupportsAccessibilityDynamicType() {
        let app = launch(
            .onboarding,
            extraArguments: [
                "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"
            ]
        )
        let continueButton = app.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(continueButton, in: app))
        XCTAssertTrue(tap(continueButton, until: app.buttons["onboarding.experience.regular"]))

        // Experience and distance stay unanswered: Continue alone moves on.
        let answers: [String?] = [nil, nil, "onboarding.companion.solo", "onboarding.interest.views", "buddy.option.rain"]
        for choiceID in answers {
            if let choiceID {
                let choice = app.buttons[choiceID]
                XCTAssertTrue(choice.waitForExistence(timeout: 5), "Missing \(choiceID)")
                XCTAssertTrue(waitUntilHittable(choice, in: app, maximumSwipes: 12))
                choice.tap()
            }
            XCTAssertTrue(waitUntilHittable(continueButton, in: app, maximumSwipes: 12))
            continueButton.tap()
        }

        XCTAssertTrue(app.staticTexts["Routed options. Honest guidance."].waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(continueButton, in: app, maximumSwipes: 12))
        continueButton.tap()
        skipOnlinePlanningStep(in: app)
        passLocationStep(in: app)
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(app.buttons["onboarding.firstRoute.later"], in: app, maximumSwipes: 12))
    }

    @MainActor
    func testPointToPointPlanningOpensVerifiedRouteActions() {
        let app = launch(.core)

        openPointToPointRoute(in: app)

        XCTAssertTrue(element("route.detail", in: app).exists)
        XCTAssertTrue(app.buttons["route.saveToggle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["route.exportGPX"].waitForExistence(timeout: 5))
        XCTAssertFalse(element("route.unverifiedNotice", in: app).exists)
    }

    @MainActor
    func testMonetizationDisabledLeavesGuestFlowAndProfileUnchanged() {
        let app = launch(.core)
        XCTAssertFalse(element("premium.paywall", in: app).exists)
        XCTAssertFalse(app.buttons["premium.entry"].exists)

        openPointToPointRoute(in: app)
        app.swipeUp()
        app.swipeUp()
        XCTAssertFalse(app.buttons["premium.entry"].exists)

        returnHome(in: app)
        let profile = tabButton(.profile, in: app)
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        XCTAssertFalse(element("premium.profile.status", in: app).exists)
        XCTAssertFalse(app.buttons["premium.profile.restore"].exists)
        XCTAssertFalse(app.buttons["premium.profile.manage"].exists)
    }

    @MainActor
    func testGermanProfileRowsSpeakGermanToVoiceOver() {
        let app = launch(.core, language: "de")
        let profile = tabButton(.profile, in: app)
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()

        let privacy = element("about.destination.privacyAndData", in: app)
        XCTAssertTrue(waitUntilHittable(privacy, in: app, maximumSwipes: 12, above: profile))
        XCTAssertEqual(
            privacy.label,
            "Datenschutz. Prüfe die aktuelle Datennutzung und die lokalen Kontrollen."
        )
        privacy.tap()
        XCTAssertTrue(app.navigationBars["Datenschutz"].waitForExistence(timeout: 5))
        let disclosure = app.staticTexts[
            "Wanderful hat keine Nutzerkonten, keine Cloud-Synchronisation und keine Werbung."
        ]
        XCTAssertTrue(waitUntilHittable(disclosure, in: app, maximumSwipes: 16))
    }

    @MainActor
    func testPremiumAppearsOnlyAfterVerifiedRouteAndHasRequiredControls() {
        let app = launch(.premium)
        XCTAssertFalse(element("premium.paywall", in: app).exists)
        XCTAssertFalse(app.buttons["premium.entry"].exists)

        tapHomeExample(
            "home.example.pointToPoint",
            in: app,
            until: element("planning.suggestions", in: app)
        )
        XCTAssertFalse(element("premium.paywall", in: app).exists)
        XCTAssertFalse(app.buttons["premium.entry"].exists)

        let routeLink = routeAction(titled: "Ilsenburg to Schierke Route", in: app)
        XCTAssertTrue(routeLink.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(routeLink, until: element("route.detail", in: app), timeout: 8)
        )

        let premiumEntry = app.buttons["premium.entry"]
        XCTAssertTrue(waitUntilHittable(
            premiumEntry, in: app, maximumSwipes: 18, above: app.buttons["route.startGuidance"]
        ))
        premiumEntry.tap()

        let paywall = element("premium.paywall", in: app)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(app.buttons["premium.subscribe.weekly"], in: app))
        XCTAssertTrue(app.staticTexts["Wanderful Premium Weekly"].exists)
        XCTAssertTrue(app.staticTexts["6,99\u{00a0}€"].exists)
        XCTAssertTrue(waitUntilHittable(app.buttons["premium.subscribe.annual"], in: app))
        XCTAssertTrue(app.staticTexts["Wanderful Premium Annual"].exists)
        XCTAssertTrue(app.staticTexts["49,99\u{00a0}€"].exists)

        let close = app.buttons["premium.close"]
        XCTAssertTrue(close.exists)
        let restore = app.buttons["premium.restore"]
        XCTAssertTrue(waitUntilHittable(restore, in: app, maximumSwipes: 12))
        restore.tap()
        let restoreError = element("premium.restore.error", in: app)
        XCTAssertTrue(restoreError.waitForExistence(timeout: 5))
        XCTAssertTrue(restoreError.label.contains("The App Store is unavailable right now"))
        XCTAssertFalse(element("premium.restore.result", in: app).exists)

        XCTAssertTrue(app.buttons["premium.manage"].exists)
        XCTAssertTrue(element("premium.renewalDisclosure", in: app).exists)
        for (identifier, label) in [
            ("premium.privacy", "Privacy Policy"),
            ("premium.terms", "Terms of Use")
        ] {
            let link = element(identifier, in: app)
            XCTAssertTrue(waitUntilHittable(link, in: app))
            XCTAssertEqual(link.label, label)
        }

        close.tap()
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("route.detail", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testPremiumPaywallRemainsReachableAtAccessibilityXXXL() {
        let app = launch(
            .premium,
            extraArguments: [
                "--trailmind-ui-accessibility-xxxl",
                "--trailmind-ui-dark-mode",
                "-UIAccessibilityDarkerSystemColorsEnabled",
                "YES",
                "-UIAccessibilityReduceMotionEnabled",
                "YES"
            ]
        )
        openPointToPointRoute(in: app)
        let premiumEntry = app.buttons["premium.entry"]
        XCTAssertTrue(waitUntilHittable(
            premiumEntry, in: app, maximumSwipes: 24, above: app.buttons["route.startGuidance"]
        ))
        premiumEntry.tap()

        XCTAssertTrue(element("premium.paywall", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(
            waitUntilHittable(
                app.buttons["premium.subscribe.annual"],
                in: app,
                maximumSwipes: 20
            )
        )
        XCTAssertTrue(
            waitUntilHittable(app.buttons["premium.restore"], in: app, maximumSwipes: 20)
        )
        XCTAssertTrue(app.buttons["premium.manage"].exists)
        captureScreen(named: "premium-accessibility-xxxl-dark")
    }

    @MainActor
    func testTrailBuddyLoadingAndCancellationAcrossAppearances() {
        let variants: [(String, [String])] = [
            ("light", []),
            ("dark", ["--trailmind-ui-dark-mode"]),
            ("xxxl-reduced-motion", accessibilityStressArguments + ["-wanderful.interfaceLanguage", "de"])
        ]
        for (name, arguments) in variants {
            let app = launch(.core, extraArguments: arguments + ["--trailmind-ui-hold-generation"])
            tapHomeExample("home.example.loop", in: app, until: element("planning.loading", in: app))
            XCTAssertTrue(element("planning.stage.2", in: app).waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts[name.contains("xxxl") ? "Deine Route entsteht" : "Planning your route"].exists)
            captureScreen(named: "trailbuddy-loading-" + name)
            if name == "light" { Thread.sleep(forTimeInterval: 6) } // Visual recording of a complete motion cycle.
            let cancel = app.buttons["generation.cancel"]
            XCTAssertTrue(cancel.isHittable)
            XCTAssertGreaterThanOrEqual(cancel.frame.height, 44)
            if name.contains("xxxl") {
                XCTAssertTrue(waitUntilHittable(element("planning.stage.3", in: app), in: app, maximumSwipes: 10))
                captureScreen(named: "trailbuddy-loading-xxxl-stages")
            }
            cancel.tap()
            XCTAssertTrue(element("planning.cancelled", in: app).waitForExistence(timeout: 5))
            XCTAssertFalse(element("planning.loading", in: app).exists)
            app.terminate()
        }
    }

    @MainActor
    func testTrailBuddyScreensInLightAndDark() {
        for (name, arguments) in [("light", [String]()), ("dark", ["--trailmind-ui-dark-mode"])] {
            let app = launch(.core, extraArguments: arguments)
            XCTAssertTrue(app.buttons["home.typeInstead"].waitForExistence(timeout: 5))
            captureScreen(named: "trailbuddy-" + name + "-home")
            tapHomeExample("home.example.loop", in: app, until: element("planning.suggestions", in: app))
            let numbers = element("route.measuredStats.22222222-2222-4222-8222-222222222221", in: app)
            XCTAssertTrue(numbers.waitForExistence(timeout: 5))
            let take = routeAction(titled: "Ilsenburg North Loop", in: app)
            XCTAssertTrue(take.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertLessThanOrEqual(numbers.frame.maxY, take.frame.minY, "The numbers and the choice fit without pulling.")
            XCTAssertLessThanOrEqual(take.frame.maxY, app.frame.maxY)
            XCTAssertGreaterThanOrEqual(numbers.frame.minX, 0)
            XCTAssertLessThanOrEqual(numbers.frame.maxX, app.frame.width)
            captureScreen(named: "trailbuddy-" + name + "-results")
            openPanel(in: app)
            XCTAssertTrue(waitUntilHittable(app.buttons["planning.startOver"], in: app, maximumSwipes: 12, above: take))
            captureScreen(named: "trailbuddy-" + name + "-results-last")
            app.buttons["planning.panel.toggle"].tap()
            XCTAssertTrue(app.buttons["planning.startOver"].waitForNonExistence(timeout: 5))
            openRoute(titled: "Ilsenburg North Loop", in: app)
            XCTAssertTrue(app.buttons["route.exportGPX"].waitForExistence(timeout: 5))
            XCTAssertFalse(tabButton(.plan, in: app).exists, "Detail uses its own bottom actions.")
            captureScreen(named: "trailbuddy-" + name + "-detail")
            app.buttons["route.map.open"].tap()
            XCTAssertTrue(app.navigationBars["Route map"].waitForExistence(timeout: 5))
            app.buttons["Done"].tap()
            let preparation = app.buttons["route.preparation"]
            XCTAssertTrue(waitUntilHittable(preparation, in: app, maximumSwipes: 14))
            preparation.tap()
            XCTAssertTrue(element("ready.page", in: app).waitForExistence(timeout: 5))
            let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "preparation.item.")).firstMatch
            XCTAssertTrue(waitUntilHittable(item, in: app, maximumSwipes: 10))
            let previous = item.value as? String
            item.tap()
            XCTAssertNotEqual(item.value as? String, previous)
            captureScreen(named: "trailbuddy-" + name + "-packing")
            item.tap()
            XCTAssertEqual(item.value as? String, previous)
            app.terminate()
        }
    }

    @MainActor
    func testLargestTextKeepsAllTabsReachableInBothLanguages() {
        for (language, labels) in [("en", ["Trips", "Plan", "Profile"]), ("de", ["Ausflüge", "Planen", "Profil"])] {
            let app = launch(.core, language: language, extraArguments: ["--trailmind-ui-accessibility-xxxl"])
            for (kind, title) in zip([AppTabButton.saved, .plan, .profile], labels) {
                let tab = tabButton(kind, in: app)
                XCTAssertTrue(tab.waitForExistence(timeout: 8))
                XCTAssertTrue(tab.isHittable)
                XCTAssertEqual(tab.label, title)
                XCTAssertGreaterThanOrEqual(tab.frame.height, 44)
                XCTAssertLessThan(tab.frame.height, app.frame.height / 5, "Leave room for the route content.")
            }
            captureScreen(named: "tabs-\(language)-accessibility-xxxl")
            app.terminate()
        }
    }

    @MainActor
    func testPlanSheetKeepsTheKindOfRouteAcrossTabs() {
        let app = launch(.core)
        let pointToPoint = app.buttons["home.routeShape.pointToPoint"]
        XCTAssertTrue(tap(app.buttons["home.otherPlace"], until: pointToPoint, timeout: 5))
        dismissKeyboardIfPresent(in: app)
        XCTAssertTrue(pointToPoint.isHittable, "The kind of tour is the first choice, not hidden behind a word.")
        XCTAssertTrue(app.buttons["home.routeShape.loop"].isSelected)
        XCTAssertTrue(app.buttons["home.routeShape.multiDay"].exists)
        pointToPoint.tap()
        XCTAssertTrue(pointToPoint.isSelected)
        XCTAssertTrue(app.buttons["plan.token.destination"].waitForExistence(timeout: 5), "A route from A to B may name its destination.")

        app.buttons["home.fromHere.close"].tap()
        let saved = tabButton(.saved, in: app)
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(saved.wait(for: \.isHittable, toEqual: true, timeout: 5))
        saved.tap()
        tabButton(.plan, in: app).tap()
        XCTAssertTrue(tap(app.buttons["home.otherPlace"], until: app.buttons["plan.token.destination"], timeout: 5))
    }

    @MainActor
    func testOwnWordsLightUpTheKindOfTourAndSurviveTheSwitch() {
        let app = launch(.core, language: "de")
        let prompt = openComposer(in: app)
        let loop = app.buttons["home.routeShape.loop"], days = app.buttons["home.routeShape.multiDay"]
        XCTAssertFalse(loop.isSelected)
        prompt.tap()
        prompt.typeText("Ich möchte eine Runde laufen")
        XCTAssertTrue(loop.wait(for: \.isSelected, toEqual: true, timeout: 5), "The words name the kind by themselves.")
        prompt.typeText(", mehrtägige Wanderung mit Freunden im Harz")
        XCTAssertTrue(days.wait(for: \.isSelected, toEqual: true, timeout: 5))
        captureScreen(named: "own-words-kind-typing")
        dismissKeyboardIfPresent(in: app)
        XCTAssertTrue(element("plan.words.days", in: app).waitForExistence(timeout: 5), "Several days need a number.")
        captureScreen(named: "own-words-kind")

        let switchMode = app.buttons["plan.switchMode"]
        XCTAssertTrue(waitUntilHittable(switchMode, in: app))
        switchMode.tap()
        XCTAssertTrue(app.buttons["plan.token.start"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["plan.token.start"].label.contains("Harz"))
        XCTAssertTrue(app.buttons["plan.token.length"].label.contains("3 Tage"))
        XCTAssertTrue(app.buttons["plan.token.wish.extra"].label.contains("Freunden"))
        XCTAssertTrue(days.isSelected)
        captureScreen(named: "own-words-as-sentence")
        XCTAssertTrue(waitUntilHittable(switchMode, in: app))
        switchMode.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.value as? String, "Ich möchte eine Runde laufen, mehrtägige Wanderung mit Freunden im Harz")
    }

    @MainActor
    func testComposerExposesADescriptiveRouteRequestElement() {
        let app = launch(.core)
        let prompt = openComposer(in: app)

        XCTAssertEqual(prompt.label, "Route request")
        XCTAssertTrue(prompt.isHittable)
    }

    @MainActor
    func testComposerUsesSelectedInterfaceLanguage() {
        for (language, heading, inputLabel, submitTitle) in [
            ("de", "Erzähl mal", "Routenanfrage", "Erlauben & Route planen"),
            ("en", "Tell me about it", "Route request", "Allow & plan route")
        ] {
            let app = launch(.core, language: language)
            let prompt = openComposer(in: app)
            dismissKeyboardIfPresent(in: app)
            let greeting = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", heading))
                .firstMatch
            XCTAssertTrue(greeting.waitForExistence(timeout: 5), language)
            XCTAssertEqual(prompt.label, inputLabel, language)
            XCTAssertEqual(app.buttons["composer.submit"].label, submitTitle, language)
            let age = language == "de" ? "mindestens 18" : "18 or older"
            let disclosure = app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Google Gemini", age)
            ).firstMatch
            XCTAssertTrue(disclosure.waitForExistence(timeout: 5), language)
            XCTAssertLessThanOrEqual(prompt.frame.maxY, disclosure.frame.minY, "Consent must not cover the editor.")
            XCTAssertLessThanOrEqual(disclosure.frame.maxY, app.buttons["composer.submit"].frame.minY)
            captureScreen(named: "online-planning-\(language)-before-consent")
            XCTAssertLessThanOrEqual(app.buttons["composer.submit"].frame.maxY, app.frame.maxY)
            captureScreen(named: "online-planning-\(language)-keyboard-closed")
            app.terminate()
        }
    }

    @MainActor
    func testExampleNeedsOnlyAPlaceAndTypingNeverGivesConsent() {
        let app = launch(.core, language: "de")
        let example = app.buttons["home.example.pointToPoint"]
        XCTAssertTrue(example.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(example, in: app))
        let start = app.textFields["plan.start"]
        XCTAssertTrue(tap(example, until: start, timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The missing place can be typed right away.")
        start.typeText("Ilsenburg")

        // Return finishes the place. It must never authorize the request.
        start.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 6))
        XCTAssertTrue(app.buttons["plan.start.open"].isSelected, "Wanderful looks for the start unless told otherwise.")
        let destination = app.textFields["plan.destination"]
        XCTAssertTrue(tap(app.buttons["plan.token.destination"], until: destination))
        destination.tap()
        XCTAssertTrue(destination.wait(for: \.isHittable, toEqual: true, timeout: 5),
                      "The consent area must leave the destination reachable above the keyboard.")
        destination.typeText("Thale")
        XCTAssertEqual(destination.value as? String, "Thale")
        captureScreen(named: "example-destination-keyboard-de")
        destination.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 6))
        XCTAssertTrue(app.buttons["composer.submit"].isEnabled)
        XCTAssertTrue(element("home.example.disclosure", in: app).label.contains("mindestens 18"))
        XCTAssertFalse(element("planning.suggestions", in: app).exists)
    }

    @MainActor
    func testGermanExampleConsentAtLargestTextSize() {
        let app = launch(.core, language: "de", extraArguments: ["--trailmind-ui-accessibility-xxxl"])
        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.suggestions", in: app),
            expectedConfirmation: "Erlauben & Route planen"
        )
    }

    @MainActor
    func testGermanMissingLocationClarification() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "-wanderful.interfaceLanguage", "de"]
        app.launch()
        let prompt = openComposer(in: app)
        prompt.tap()
        prompt.typeText("Plan a 12 km loop")
        dismissKeyboardIfPresent(in: app)
        allowOnlinePlanning(in: app)
        let question = element("planning.clarification.question", in: app)
        XCTAssertTrue(tap(app.buttons["composer.submit"], until: question, timeout: 8))
        XCTAssertEqual(question.label, "Wo soll die Route starten?")
        XCTAssertEqual(app.buttons["planning.clarification.continue"].label, "Weiter")
    }

    @MainActor
    func testGermanNoRouteRecoveryTitle() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "no-routes", "-wanderful.interfaceLanguage", "de"]
        app.launch()
        tapHomeExample("home.example.loop", in: app, until: element("planning.noRoutes", in: app))
        XCTAssertTrue(app.staticTexts["Keine Route auf kartierten Wegen gefunden"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["planning.retry"].label, "Erneut versuchen")
    }

    @MainActor
    func testLoopPlanningShowsThreeDistinctMappedOptions() {
        let app = launch(.core)

        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.suggestions", in: app)
        )
        // Every shape can be chosen, and the one yellow button then opens exactly that route.
        for (index, title) in ["Ilsenburg North Loop", "Ilsenburg South Loop", "Ilsenburg Ridge Loop"].enumerated() {
            let tile = app.buttons["route.choose.22222222-2222-4222-8222-22222222222\(index + 1)"]
            XCTAssertTrue(tile.waitForExistence(timeout: 5))
            // The third shape starts at the edge of the strip.
            if tile.frame.midX > app.frame.maxX { app.buttons["route.choose.22222222-2222-4222-8222-222222222222"].swipeLeft() }
            tile.tap()
            XCTAssertTrue(tile.wait(for: \.isSelected, toEqual: true, timeout: 5), title)
            XCTAssertTrue(routeAction(titled: title, in: app).waitForExistence(timeout: 5), title)
        }
    }

    @MainActor
    func testRouteComparisonRemainsReadableAndReachableAtAccessibilityXXXL() {
        let app = launch(
            .core,
            extraArguments: [
                "--trailmind-ui-accessibility-xxxl"
            ]
        )

        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.suggestions", in: app)
        )

        let requestSummary = app.buttons["planning.requestSummary"]
        XCTAssertTrue(requestSummary.waitForExistence(timeout: 5))
        XCTAssertEqual(requestSummary.label, "Built around “Hiking loop in the Ilsenburg area, about 15 km”",
                       "A place alone is an area: Wanderful looks for the start there.")
        let routeButton = routeAction(titled: "Ilsenburg North Loop", in: app)
        XCTAssertTrue(routeButton.waitForExistence(timeout: 5))
        for expectedPart in [
            "Ilsenburg North Loop",
            "Comparison:",
            "Hiking, Moderate physical effort estimate",
            "330 m climb",
            "time",
            "Important limitation:"
        ] {
            XCTAssertTrue(
                routeButton.label.contains(expectedPart),
                "The single route action should include \(expectedPart). Actual label: \(routeButton.label)"
            )
        }
        XCTAssertTrue(
            routeButton.label.contains("14.8 km distance")
                || routeButton.label.contains("14,8 km distance"),
            "The route action should preserve the measured distance using the active locale. Actual label: \(routeButton.label)"
        )
        XCTAssertEqual(
            app.buttons
                .matching(NSPredicate(format: "identifier == %@", routeButton.identifier))
                .count,
            1
        )
        XCTAssertEqual(routeButton.descendants(matching: .button).count, 0)
        for measuredTerm in ["distance", "climb", "time"] {
            XCTAssertEqual(
                routeButton.label.components(separatedBy: measuredTerm).count - 1,
                1,
                "The single route action should announce \(measuredTerm) exactly once. Actual label: \(routeButton.label)"
            )
        }

        let startOver = app.buttons["planning.startOver"]
        XCTAssertTrue(waitUntilHittable(startOver, in: app, maximumSwipes: 24))
    }

    @MainActor
    func testNativePrivacyAndHelpRemainReachableWithoutConfiguredWebLinks() {
        // This test asserts English labels. Override the launch argument domain,
        // without changing the user's persisted interface-language preference.
        let app = launch(.core, extraArguments: ["-wanderful.interfaceLanguage", "en"])
        let profile = tabButton(.profile, in: app)
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()

        let privacy = element("about.destination.privacyAndData", in: app)
        XCTAssertTrue(waitUntilHittable(privacy, in: app, maximumSwipes: 16, above: profile))
        privacy.tap()
        XCTAssertTrue(app.navigationBars["Privacy & data"].waitForExistence(timeout: 5))
        XCTAssertFalse(element("about.link.privacyPolicy", in: app).exists)

        app.navigationBars.buttons["Profile"].tap()
        let help = element("about.destination.helpAndSafety", in: app)
        XCTAssertTrue(waitUntilHittable(help, in: app, maximumSwipes: 16, above: profile))
        help.tap()
        XCTAssertTrue(app.navigationBars["Help & safety"].waitForExistence(timeout: 5))
        XCTAssertFalse(element("about.link.supportWebsite", in: app).exists)
    }

    #if !DEBUG
    @MainActor
    func testReleaseProfileShowsPublicLinks() throws {
        try XCTSkipIf(
            Bundle(for: Self.self).bundleIdentifier == "com.trailmind.app.staging.uitests",
            "The public links are only configured for Release."
        )

        for language in ["en", "de"] {
            let german = language == "de"
            let app = XCUIApplication()
            app.launchArguments = [
                "-wanderful.didChooseInterfaceLanguage", "YES",
                "-hasCompletedTrailMindOnboarding", "YES",
                "-wanderful.interfaceLanguage", language
            ]
            app.launch()
            let profile = tabButton(.profile, in: app)
            XCTAssertTrue(profile.waitForExistence(timeout: 10), language)
            XCTAssertTrue(profile.wait(for: \.isHittable, toEqual: true, timeout: 5), language)
            profile.press(forDuration: 0.15)
            XCTAssertTrue(profile.wait(for: \.isSelected, toEqual: true, timeout: 5), language)

            // Inspect the links without leaving the app or contacting a website.
            for (row, link, title) in [
                ("privacyAndData", "privacyPolicy", german ? "Öffentliche Datenschutzerklärung" : "Public privacy policy"),
                ("helpAndSafety", "supportWebsite", german ? "Support-Website" : "Support website")
            ] {
                let destination = element("about.destination.\(row)", in: app)
                XCTAssertTrue(waitUntilHittable(destination, in: app, maximumSwipes: 8, above: profile))
                destination.tap()
                let external = element("about.link.\(link)", in: app)
                XCTAssertTrue(external.waitForExistence(timeout: 5), title)
                XCTAssertTrue(external.isHittable, title)
                XCTAssertTrue(external.label.hasPrefix(title), external.label)
                captureScreen(named: "release-\(language)-\(link)")
                app.navigationBars.buttons[german ? "Profil" : "Profile"].tap()
            }

            let terms = element("about.termsOfUse", in: app)
            XCTAssertTrue(waitUntilHittable(terms, in: app, maximumSwipes: 4, above: profile))
            XCTAssertTrue(terms.label.hasPrefix(german ? "Nutzungsbedingungen" : "Terms of Use"), terms.label)
            captureScreen(named: "release-\(language)-terms")
            app.terminate()
        }
    }
    #endif

    @MainActor
    func testAppStoreVisualQAAtStandardSizeInLight() {
        exerciseAppStoreVisualPath(
            label: "standard-light",
            extraArguments: ["--trailmind-ui-light-mode"]
        )
    }

    @MainActor
    func testAppStoreVisualQAAtStandardSizeInDark() {
        exerciseAppStoreVisualPath(
            label: "standard-dark",
            extraArguments: ["--trailmind-ui-dark-mode"]
        )
    }

    @MainActor
    func testAppStoreVisualQAAtAccessibilityXXXLInLight() {
        exerciseAppStoreVisualPath(
            label: "accessibility-xxxl-light",
            extraArguments: [
                "--trailmind-ui-accessibility-xxxl",
                "--trailmind-ui-light-mode"
            ]
        )
    }

    @MainActor
    func testAppStoreVisualQAAtAccessibilityXXXLInDarkIncreasedContrastReducedMotion() {
        exerciseAppStoreVisualPath(
            label: "accessibility-xxxl-dark-increased-contrast-reduced-motion",
            extraArguments: accessibilityStressArguments
        )
    }

    @MainActor
    func testOnboardingAndSuperwallLoadingVisualQAUnderAccessibilityStress() {
        let loadingApp = launch(
            .onboardingLoading,
            extraArguments: accessibilityStressArguments
        )
        let loading = loadingApp.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Preparing onboarding"))
            .firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 5))
        captureScreen(named: "superwall-loading-accessibility-stress")

        let onboardingApp = launch(
            .onboarding,
            extraArguments: accessibilityStressArguments
        )
        let welcome = onboardingApp.staticTexts["Say what you feel like. We’ll find the way."]
        XCTAssertTrue(welcome.waitForExistence(timeout: 5))
        captureScreen(named: "native-onboarding-accessibility-stress")

        let continueButton = onboardingApp.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(
                continueButton,
                until: onboardingApp.staticTexts["How often do you head outside?"]
            )
        )
        captureScreen(named: "native-onboarding-choice-accessibility-stress")
    }

    @MainActor
    func testResearchCompleteShowsCardFitHighlightsAndEvidenceSummary() {
        let app = launch(.researchComplete)

        openLoopResearchRoute(in: app)

        XCTAssertTrue(
            element("research.detail.evidenceSummary", in: app)
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            element("research.detail.fitReasons", in: app).exists
        )
        XCTAssertTrue(
            element("research.detail.highlights", in: app).exists
        )
        let routeShapeReason = element(
            "research.detail.fitReasons.routeShape",
            in: app
        )
        XCTAssertTrue(routeShapeReason.exists)
        XCTAssertTrue(
            routeShapeReason.label.contains(
                "The verified route returns to its start point."
            )
        )
        let firstHighlight = element(
            "research.detail.highlight.0",
            in: app
        )
        XCTAssertTrue(firstHighlight.exists)
        XCTAssertTrue(
            firstHighlight.label.contains(
                "Route approaches this researched location"
            )
        )
        XCTAssertFalse(
            element("research.detail.limitations", in: app).exists
        )
    }

    @MainActor
    func testGermanResearchDetailShowsGermanFitLimitationsAndSafetyCopy() {
        let app = launch(.researchPartial, language: "de")

        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.suggestions", in: app)
        )
        let routeLink = routeAction(titled: "Ilsenburg North Loop", in: app)
        XCTAssertTrue(routeLink.waitForExistence(timeout: 5))
        XCTAssertTrue(routeLink.label.contains("Wichtige Einschränkung:"), routeLink.label)
        openRoute(titled: "Ilsenburg North Loop", in: app)
        let details = openDetailsAndSources(in: app, title: "Details & Quellen")

        checkResearchLimitations(
            in: app,
            heading: "Was du prüfen solltest",
            accessMessage: "Offizielle Zugangsinformationen waren nicht verfügbar."
        )
        XCTAssertTrue(
            element("research.detail.fitReasons.routeShape", in: app).label
                .contains("Die geprüfte Route kehrt zum Startpunkt zurück.")
        )
        XCTAssertTrue(
            app.staticTexts["Prüfe aktuelles Wetter, Wegzustand und lokale Regeln."].exists
        )

        expandResearchLimitations(
            in: app,
            mappedPresenceMessage: "Hervorgehobene Orte sind kartiert, ihr aktueller Status wurde aber nicht geprüft."
        )
        details.buttons["Fertig"].tap()
        XCTAssertTrue(details.waitForNonExistence(timeout: 5))
        let save = app.buttons["route.saveToggle"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertEqual(save.label, "Aus gespeicherten Routen entfernen", "Taking a route keeps it.")
    }

    @MainActor
    func testResearchPartialShowsCalmBoundedLimitations() {
        let app = launch(.researchPartial)

        openLoopResearchRoute(in: app)

        checkResearchLimitations(in: app)
        expandResearchLimitations(
            in: app,
            mappedPresenceMessage: "Highlighted places are mapped, but current status wasn’t verified."
        )
    }

    @MainActor
    func testResearchPartialSupportsAccessibilityDynamicType() {
        let app = launch(
            .researchPartial,
            extraArguments: ["--trailmind-ui-accessibility-xxxl"]
        )

        openLoopResearchRoute(in: app)

        XCTAssertTrue(
            element("research.detail.evidenceSummary", in: app)
                .waitForExistence(timeout: 5)
        )
        checkResearchLimitations(in: app)
    }

    @MainActor
    func testResearchFallbackKeepsStandardRouteUsefulWithoutResearchBadge() {
        let app = launch(.researchFallback)

        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.suggestions", in: app)
        )
        openPanel(in: app)
        let planningNotes = app.buttons["Planning notes"]
        XCTAssertTrue(waitUntilHittable(planningNotes, in: app, maximumSwipes: 12, above: routeAction(titled: "Ilsenburg North Loop", in: app)))
        planningNotes.tap()
        XCTAssertTrue(
            app.staticTexts[
                "A standard routed option was built because research-guided matching was unavailable."
            ].waitForExistence(timeout: 5)
        )
        let routeLink = routeAction(titled: "Ilsenburg North Loop", in: app)
        XCTAssertTrue(routeLink.waitForExistence(timeout: 5))
        XCTAssertFalse(routeLink.label.contains("Research-guided route"), routeLink.label)
        XCTAssertFalse(routeLink.label.contains("on-route highlight"), routeLink.label)

        openRoute(titled: "Ilsenburg North Loop", in: app)
        openDetailsAndSources(in: app)
        let summary = element("research.detail.evidenceSummary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.hasPrefix("Standard routed option."), summary.label)
        XCTAssertFalse(
            element("research.detail.highlights", in: app).exists
        )
    }

    @MainActor
    func testResearchClarificationExplainsWhySpecificLocationMatters() {
        let app = launch(.researchClarification)

        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.clarification.question", in: app)
        )
        XCTAssertTrue(
            element("research.clarification", in: app)
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.staticTexts[
                "A precise starting place helps Wanderful research places that can connect to a real routed option."
            ].exists
        )
    }

    @MainActor
    func testOnlinePermissionIsAskedOnceAndCanBeTurnedOff() {
        let app = launch(.core)
        // Closing without sending never grants permission.
        var prompt = openComposer(in: app)
        XCTAssertTrue(element("planning.onlineConsent", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["composer.submit"].isEnabled, "An empty request cannot be sent")
        prompt.tap()
        prompt.typeText("Plan a 12 km loop")
        dismissKeyboardIfPresent(in: app)
        XCTAssertTrue(waitForLabel("Allow & plan route", on: app.buttons["composer.submit"]))
        closeComposer(prompt, in: app)
        XCTAssertFalse(element("planning.suggestions", in: app).exists)
        prompt = openComposer(in: app)
        XCTAssertTrue(element("planning.onlineConsent", in: app).waitForExistence(timeout: 5))
        closeComposer(prompt, in: app)

        // Allowing it once in Profile is remembered for the next request.
        let profileTab = tabButton(.profile, in: app)
        XCTAssertTrue(profileTab.waitForExistence(timeout: 5))
        profileTab.tap()
        let setting = onlinePlanningSetting(in: app)
        XCTAssertEqual(setting.value as? String, "0")
        let toggle = setting.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        toggle.tap()
        let allow = app.buttons["planning.permission.allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        app.buttons["planning.permission.later"].tap()
        XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
        XCTAssertEqual(setting.value as? String, "0")
        toggle.tap()
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        allow.tap()
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "1"), object: setting
        )], timeout: 3) == .completed)

        app.terminate()
        app.launchArguments.append("--trailmind-ui-keep-online-planning-consent")
        app.launch()

        prompt = openComposer(in: app)
        XCTAssertTrue(element("planning.onlineStatus", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("planning.onlineConsent", in: app).exists)
        prompt.tap()
        prompt.typeText("Plan a 10 km loop")
        dismissKeyboardIfPresent(in: app)
        XCTAssertTrue(waitForLabel("Plan route", on: app.buttons["composer.submit"]))

        // Turning it off asks again.
        let status = element("planning.onlineStatus", in: app)
        XCTAssertTrue(waitUntilHittable(status, in: app, above: app.buttons["composer.submit"]))
        status.tap()
        let turnOff = app.buttons["planning.onlineTurnOff"]
        XCTAssertTrue(turnOff.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(turnOff, in: app, above: app.buttons["composer.submit"]))
        turnOff.tap()
        XCTAssertTrue(element("planning.onlineConsent", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel("Allow & plan route", on: app.buttons["composer.submit"]))
    }

    @MainActor
    private func closeComposer(_ prompt: XCUIElement, in app: XCUIApplication) {
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(prompt.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testOnboardingCanSkipPersonalization() {
        let app = launch(.onboarding)
        let skip = app.buttons["onboarding.skipPersonalization"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(skip.frame.width, 44, "Skip needs a 44 pt tap target.")
        XCTAssertGreaterThanOrEqual(skip.frame.height, 44, "Skip needs a 44 pt tap target.")
        XCTAssertTrue(tap(skip, until: app.staticTexts["Where to?"]),
                      "Skip should go straight to the first route.")

        // Location was never asked, so Near me promises the question rather than saying it is off.
        let nearMe = app.buttons["onboarding.firstRoute.start.near-me"]
        XCTAssertTrue(waitUntilHittable(nearMe, in: app))
        nearMe.tap()
        let note = element("onboarding.firstRoute.locationNote", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "Wanderful will ask for location access when you plan.")

        let later = app.buttons["onboarding.firstRoute.later"]
        XCTAssertTrue(waitUntilHittable(later, in: app))
        XCTAssertTrue(tap(later, until: app.buttons["home.typeInstead"]))
    }

    @MainActor
    func testOnboardingSupportsPageToPageSwiping() {
        let app = launch(.onboarding)
        XCTAssertTrue(app.staticTexts["Say what you feel like. We’ll find the way."].waitForExistence(timeout: 5))
        let pager = app.descendants(matching: .any)["onboarding.pager"].firstMatch
        XCTAssertTrue(pager.waitForExistence(timeout: 5))

        let origin = app.coordinate(withNormalizedOffset: .zero)
        let inset = app.frame.width * 0.12
        let midY = pager.frame.midY
        let right = origin.withOffset(CGVector(dx: app.frame.width - inset, dy: midY))
        let left = origin.withOffset(CGVector(dx: inset, dy: midY))

        // Cross the page midpoint cleanly even when the simulator coalesces touch events.
        right.press(forDuration: 0.15, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.15)
        XCTAssertTrue(app.staticTexts["How often do you head outside?"].waitForExistence(timeout: 5))

        right.press(forDuration: 0.15, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.15)
        XCTAssertTrue(app.staticTexts["What feels like a comfortable day?"].waitForExistence(timeout: 5))

        // Swiping right returns to the previous step cleanly.
        left.press(forDuration: 0.15, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.15)
        XCTAssertTrue(app.staticTexts["How often do you head outside?"].waitForExistence(timeout: 5))
    }

    /// The consent page and the location page ask for a decision, so no swipe may skip them.
    @MainActor
    func testOnboardingSwipesCannotSkipConsentOrLocation() {
        let app = launch(.onboarding)
        let continueButton = app.buttons["onboarding.continue"]
        let consent = app.staticTexts["Allow once, then just plan."]
        let location = app.staticTexts["Start right from your door"]
        XCTAssertTrue(app.staticTexts["Say what you feel like. We’ll find the way."].waitForExistence(timeout: 5))
        for title in [
            "How often do you head outside?", "What feels like a comfortable day?", "Who usually comes along?",
            "What makes a day outside feel worth it?", "Choose your Buddy", "Routed options. Honest guidance.", "Allow once, then just plan."
        ] {
            XCTAssertTrue(tap(continueButton, until: app.staticTexts[title]), title)
        }
        XCTAssertTrue(waitForLabel("Allow online planning", on: continueButton))

        let pager = app.descendants(matching: .any)["onboarding.pager"].firstMatch
        XCTAssertTrue(pager.waitForExistence(timeout: 5))
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let inset = app.frame.width * 0.12
        let midY = pager.frame.midY
        let right = origin.withOffset(CGVector(dx: app.frame.width - inset, dy: midY))
        let left = origin.withOffset(CGVector(dx: inset, dy: midY))

        func assertStays(on title: XCUIElement, label: String, _ swipe: String) {
            // Let the page settle: a bounce back takes a moment to finish.
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertTrue(title.exists, "\(swipe) left the page.")
            XCTAssertTrue(app.frame.contains(title.frame), "\(swipe) left the page off screen at \(title.frame).")
            XCTAssertEqual(continueButton.label, label, swipe)
        }

        right.press(forDuration: 0.15, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.15)
        assertStays(on: consent, label: "Allow online planning", "A slow swipe on consent")
        right.press(forDuration: 0.02, thenDragTo: left, withVelocity: .fast, thenHoldForDuration: 0)
        assertStays(on: consent, label: "Allow online planning", "A quick swipe on consent")

        XCTAssertTrue(tap(app.buttons["onboarding.onlinePlanning.later"], until: location))
        Thread.sleep(forTimeInterval: 1)
        let locationLabel = continueButton.label
        right.press(forDuration: 0.15, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.15)
        assertStays(on: location, label: locationLabel, "A slow swipe on location")
        right.press(forDuration: 0.02, thenDragTo: left, withVelocity: .fast, thenHoldForDuration: 0)
        assertStays(on: location, label: locationLabel, "A quick swipe on location")
        left.press(forDuration: 0.15, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.15)
        assertStays(on: location, label: locationLabel, "A swipe back on location")
        captureScreen(named: "onboarding-location-after-swipes")
    }

    @MainActor
    func testSwipingBackAfterSkipReturnsToWelcome() {
        let app = launch(.onboarding)
        let welcome = app.staticTexts["Say what you feel like. We’ll find the way."]
        let firstRoute = app.staticTexts["Where to?"]
        XCTAssertTrue(tap(app.buttons["onboarding.skipPersonalization"], until: firstRoute))
        Thread.sleep(forTimeInterval: 1)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let y = firstRoute.frame.midY
        origin.withOffset(CGVector(dx: app.frame.width * 0.12, dy: y)).press(
            forDuration: 0.02,
            thenDragTo: origin.withOffset(CGVector(dx: app.frame.width * 0.88, dy: y)),
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        XCTAssertTrue(welcome.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding.skipPersonalization"].waitForExistence(timeout: 5))
        XCTAssertTrue(welcome.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor
    func testMissingLocationClarificationContinuesWithoutNetwork() {
        let app = launch(.core)
        let prompt = openComposer(in: app)
        prompt.tap()
        prompt.typeText("Plan a 12 km loop")
        dismissKeyboardIfPresent(in: app)

        let submit = app.buttons["composer.submit"]
        allowOnlinePlanning(in: app)
        XCTAssertTrue(waitUntilHittable(submit, in: app))
        XCTAssertTrue(
            tap(
                submit,
                until: element("planning.clarification.question", in: app),
                timeout: 8
            )
        )
        let answer = element("planning.clarification.answer", in: app)
        XCTAssertTrue(answer.exists)
        answer.tap()
        answer.typeText("Ilsenburg")
        dismissKeyboardIfPresent(in: app)

        let continueButton = app.buttons["planning.clarification.continue"]
        XCTAssertTrue(waitUntilHittable(continueButton, in: app))
        XCTAssertTrue(
            tap(continueButton, until: element("planning.suggestions", in: app), timeout: 8)
        )
        XCTAssertTrue(routeAction(titled: "Ilsenburg North Loop", in: app).exists)
    }

    @MainActor
    func testRecoverableFailureRetriesToSuccess() {
        let app = launch(.failOnce)

        tapHomeExample(
            "home.example.pointToPoint",
            in: app,
            until: element("planning.error", in: app)
        )

        let retry = app.buttons["planning.retry"]
        XCTAssertTrue(retry.exists)
        XCTAssertTrue(
            tap(retry, until: element("planning.suggestions", in: app), timeout: 8)
        )
        XCTAssertTrue(routeAction(titled: "Ilsenburg to Schierke Route", in: app).exists)
    }

    @MainActor
    func testRevokingOnlinePlanningBlocksRetryUntilAllowedAgain() {
        let app = launch(.failOnce)
        tapHomeExample("home.example.pointToPoint", in: app, until: element("planning.error", in: app))
        tabButton(.profile, in: app).tap()
        let setting = onlinePlanningSetting(in: app)
        XCTAssertEqual(setting.value as? String, "1")
        setting.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(setting.value as? String, "0")
        tabButton(.plan, in: app).tap()

        let retry = app.buttons["planning.retry"]
        let allow = app.buttons["planning.permission.allow"]
        retry.tap()
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        app.buttons["planning.permission.later"].tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertFalse(element("planning.suggestions", in: app).exists)

        retry.tap()
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(allow, until: element("planning.suggestions", in: app), timeout: 8))
    }

    @MainActor
    func testStartFromHereActivityChoicesInDarkMode() {
        let app = launch(.core, language: "de", extraArguments: [
            "--trailmind-ui-from-here", "--trailmind-ui-dark-mode"
        ])
        let start = app.buttons["home.fromHere"]
        XCTAssertTrue(waitUntilHittable(start, in: app))
        let submit = app.buttons["composer.submit"]
        XCTAssertTrue(tap(start, until: submit))
        // "Von hier" opens with the length, and needs no other answer.
        XCTAssertTrue(element("plan.length", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(submit.isEnabled)

        let activities = ["Hiking", "Biking", "Trail running"]
        let choices = activities.map { app.buttons["home.fromHere.activity.\($0)"] }
        XCTAssertTrue(tap(app.buttons["plan.token.activity"], until: choices[0]))
        for choice in choices {
            XCTAssertTrue(choice.wait(for: \.isHittable, toEqual: true, timeout: 5))
        }
        captureScreen(named: "from-here-activities-dark")
        for index in [1, 2, 0] {
            choices[index].tap()
            XCTAssertTrue(choices[index].wait(for: \.isSelected, toEqual: true, timeout: 5), activities[index])
            XCTAssertEqual(choices.filter(\.isSelected).count, 1)
            XCTAssertTrue(submit.isEnabled)
        }
    }

    @MainActor
    func testStartFromHereUsesOnlineConsentAndShowsLoopSuggestions() {
        let app = launch(.core, extraArguments: ["--trailmind-ui-from-here"])
        let fromHere = app.buttons["home.fromHere"]
        XCTAssertTrue(waitUntilHittable(fromHere, in: app))
        fromHere.tap()
        let submit = app.buttons["composer.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel("Allow & plan route", on: submit))
        XCTAssertTrue(tap(submit, until: element("planning.suggestions", in: app), timeout: 12))
    }

    @MainActor
    func testStartFromHereTakesAWishByTapAndInOwnWords() {
        let app = launch(.core, extraArguments: ["--trailmind-ui-from-here", "--trailmind-ui-online-planning-allowed"])
        let fromHere = app.buttons["home.fromHere"]
        XCTAssertTrue(waitUntilHittable(fromHere, in: app))
        fromHere.tap()

        let submit = app.buttons["composer.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        let woods = app.buttons["composer.wish.forest"]
        XCTAssertTrue(waitUntilHittable(woods, in: app, above: submit))
        XCTAssertFalse(woods.isSelected)
        woods.tap()
        XCTAssertTrue(woods.isSelected)
        XCTAssertTrue(app.buttons["plan.token.wish.forest"].waitForExistence(timeout: 5), "The wish joins the sentence.")

        let wish = element("home.fromHere.wishText", in: app)
        XCTAssertTrue(tap(app.buttons["plan.token.more"], until: wish))
        XCTAssertTrue(waitUntilHittable(wish, in: app, above: submit))
        wish.tap()
        wish.typeText("along the river\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Return ends the wish.")
        XCTAssertEqual(wish.value as? String, "along the river")

        XCTAssertTrue(tap(submit, until: element("planning.suggestions", in: app), timeout: 12))
        let request = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "through the woods. along the river"))
        XCTAssertTrue(request.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testClosingStartFromHereIgnoresLateLocationAndLeavesHomeUsable() {
        let app = launch(.core, extraArguments: [
            "--trailmind-ui-from-here", "--trailmind-ui-from-here-late-result"
        ])
        let fromHere = app.buttons["home.fromHere"]
        XCTAssertTrue(waitUntilHittable(fromHere, in: app))
        fromHere.tap()
        let submit = app.buttons["composer.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        submit.tap()
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == false"), object: submit)
        XCTAssertEqual(XCTWaiter.wait(for: [disabled], timeout: 5), .completed)
        app.buttons["home.fromHere.close"].tap()
        XCTAssertTrue(submit.waitForNonExistence(timeout: 5))
        let unexpectedSuggestions = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true"), object: element("planning.suggestions", in: app)
        )
        unexpectedSuggestions.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [unexpectedSuggestions], timeout: 2), .completed)
        XCTAssertTrue(fromHere.isHittable)
    }

    @MainActor
    func testNoRouteRecoveryOffersRetryAndEdit() {
        let app = launch(.noRoutes)

        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.noRoutes", in: app)
        )
        XCTAssertTrue(app.buttons["planning.retry"].exists)
        XCTAssertTrue(app.buttons["planning.editPrompt"].exists)
    }

    @MainActor
    func testSaveReopenAndDeleteUsesOnlyInMemoryUITestStore() {
        let app = launch(.core)
        openPointToPointRoute(in: app)

        let saveButton = app.buttons["route.saveToggle"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(saveButton, untilLabel: "Remove from saved routes"))

        let savedTab = tabButton(.saved, in: app)
        returnHome(in: app)
        XCTAssertTrue(savedTab.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(savedTab, until: element("saved.populatedState", in: app), timeout: 8)
        )

        let savedRoute = app.buttons["saved.route.\(pointToPointRouteID)"]
        XCTAssertTrue(savedRoute.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(savedRoute, in: app, above: app.tabBars.firstMatch))
        XCTAssertTrue(
            tap(savedRoute, until: element("route.detail", in: app)),
            "The saved route row should reopen its route detail."
        )

        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(backButton, until: element("saved.populatedState", in: app))
        )

        let remove = app.buttons["saved.remove.\(pointToPointRouteID)"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(remove, in: app, above: app.tabBars.firstMatch))
        XCTAssertTrue(
            tap(remove, until: element("saved.emptyState", in: app), timeout: 8)
        )
    }

    @MainActor
    func testGPXExportPresentsSystemHandoff() {
        let app = launch(.core)
        openPointToPointRoute(in: app)

        let export = app.buttons["route.exportGPX"]
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(export, in: app, maximumSwipes: 14))

        let shareSheet = element("route.gpxShareSheet", in: app)
        XCTAssertTrue(
            tap(export, until: shareSheet, timeout: 10),
            "Export should hand the generated GPX file to the system share sheet."
        )
    }

    @MainActor
    func testRouteGuidanceStartPermissionPauseResumeAndEnd() {
        let app = launch(.guidance)
        openPointToPointRoute(in: app)

        let purpose = element("route.guidancePermissionPurpose", in: app)
        XCTAssertTrue(purpose.waitForExistence(timeout: 5))
        XCTAssertTrue(purpose.label.contains("screen is locked or you use another app"))
        XCTAssertTrue(purpose.label.contains("Pause or end guidance to stop location updates"))

        let start = app.buttons["route.startGuidance"]
        XCTAssertTrue(waitUntilHittable(start, in: app, maximumSwipes: 12))
        XCTAssertTrue(
            tap(start, until: element("guidance.screen", in: app), timeout: 8)
        )

        let pause = app.buttons["guidance.pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        let map = element("guidance.mapSummary", in: app)
        XCTAssertTrue(map.exists)
        let preparation = app.buttons["guidance.offline.prepare"]
        XCTAssertTrue(preparation.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(map.frame.maxY, preparation.frame.minY,
                                 "The card must leave MapKit attribution unobstructed.")
        XCTAssertTrue(element("guidance.safety", in: app).exists)
        captureScreen(named: "route-guidance-normal")

        let resume = app.buttons["guidance.resume"]
        XCTAssertTrue(
            tap(pause, until: resume, timeout: 5),
            "Pausing guidance should expose the resume control."
        )
        XCTAssertTrue(
            tap(resume, until: app.buttons["guidance.pause"], timeout: 5),
            "Resuming guidance should restore the pause control."
        )

        app.buttons["guidance.end"].tap()
        // iOS 26 can expose the SwiftUI destructive alert action through both
        // its legacy and modern accessibility representations.
        let confirmation = app.alerts.buttons["End Route"].firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        XCTAssertTrue(element("guidance.ended", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testRouteGuidanceShowsAndCapturesOffRouteWarning() {
        let app = launch(.guidanceOffRoute)
        openPointToPointRoute(in: app)
        startRouteGuidance(in: app)

        let warning = element("guidance.offRouteWarning", in: app)
        XCTAssertTrue(warning.waitForExistence(timeout: 8))
        XCTAssertTrue(warning.label.contains("may be off route"))
        XCTAssertTrue(warning.label.contains("Progress is paused"))
        captureScreen(named: "route-guidance-off-route")
    }

    @MainActor
    func testRouteGuidanceShowsExplicitCompletion() {
        let app = launch(.guidanceComplete)
        openPointToPointRoute(in: app)
        startRouteGuidance(in: app)

        let completion = element("guidance.completion", in: app)
        XCTAssertTrue(completion.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Route complete"].exists)
        XCTAssertTrue(app.buttons["guidance.done"].exists)
        captureScreen(named: "route-guidance-completion")
    }

    @MainActor
    func testGermanRouteGuidanceCompletionAndOffRouteUseGermanCopy() {
        let complete = launch(.guidanceComplete, language: "de")
        openPointToPointRoute(in: complete)
        let purpose = element("route.guidancePermissionPurpose", in: complete)
        XCTAssertTrue(purpose.waitForExistence(timeout: 5))
        XCTAssertTrue(purpose.label.contains("gesperrtem Bildschirm"))
        XCTAssertTrue(purpose.label.contains("Pausiere oder beende"))
        startRouteGuidance(in: complete)
        XCTAssertTrue(element("guidance.completion", in: complete).waitForExistence(timeout: 8))
        XCTAssertTrue(complete.staticTexts["Route abgeschlossen"].exists)
        XCTAssertFalse(complete.staticTexts["Route complete"].exists)
        complete.terminate()

        let offRoute = launch(.guidanceOffRoute, language: "de")
        openPointToPointRoute(in: offRoute)
        startRouteGuidance(in: offRoute)
        let warning = element("guidance.offRouteWarning", in: offRoute)
        XCTAssertTrue(warning.waitForExistence(timeout: 8))
        XCTAssertTrue(warning.label.contains("von der Route abgekommen"), warning.label)
        XCTAssertTrue(warning.label.contains("Der Fortschritt ist pausiert"), warning.label)
        XCTAssertFalse(warning.label.contains("Progress is paused"), warning.label)
        let safety = element("guidance.safety", in: offRoute)
        XCTAssertTrue(safety.waitForExistence(timeout: 5))
        XCTAssertTrue(safety.label.contains("Orientierungshilfe"), safety.label)
        let map = element("guidance.mapSummary", in: offRoute)
        XCTAssertGreaterThan(map.frame.height, offRoute.frame.height * 0.2,
                             "The warning must leave room for the route and current position.")
        XCTAssertTrue(offRoute.buttons["guidance.recenter"].isHittable)
        captureScreen(named: "route-guidance-de-off-route")
    }

    @MainActor
    func testGermanDeniedGuidanceExplainsSettingsInGerman() {
        let app = launch(.guidanceDenied, language: "de")
        let blockedTitle = app.staticTexts["guidance.blocked"].firstMatch
        XCTAssertTrue(blockedTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(blockedTitle.label.contains("Standortzugriff ist deaktiviert"), blockedTitle.label)
        XCTAssertEqual(app.buttons["guidance.openSettings"].label, "Einstellungen öffnen")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "keinen Standortverlauf")).firstMatch.exists)
    }

    @MainActor
    func testLocalReportCheckRequestsPermissionAfterDecliningInBothLanguages() {
        for language in ["en", "de"] {
            let app = launch(.core, language: language, extraArguments: [
                "--trailmind-ui-evidence", "--trailmind-ui-card-photo"
            ])
            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            XCTAssertTrue(route.waitForExistence(timeout: 8))
            XCTAssertTrue(waitUntilHittable(route, in: app))
            route.tap()
            XCTAssertTrue(app.scrollViews["route.detail"].waitForExistence(timeout: 8))
            let reports = app.buttons["route.conditions.open"]
            XCTAssertTrue(waitUntilHittable(reports, in: app, maximumSwipes: 12, above: app.buttons["route.startGuidance"]))
            reports.tap()
            let check = app.buttons["route.conditions.recheck"]
            XCTAssertTrue(check.waitForExistence(timeout: 5))
            XCTAssertEqual(check.label, language == "de" ? "Lokale Meldungen erneut prüfen" : "Check local reports again")
            let path = language == "de" ? "Routenverlauf" : "route path"
            XCTAssertTrue(element("route.conditions.disclosure", in: app).label.contains(path))
            let allow = app.buttons["planning.permission.allow"]
            XCTAssertFalse(allow.exists)
            for attempt in 0..<2 {
                XCTAssertTrue(waitUntilHittable(check, in: app))
                check.tap()
                XCTAssertTrue(allow.waitForExistence(timeout: 5))
                XCTAssertEqual(allow.label, language == "de" ? "Erlauben & Meldungen prüfen" : "Allow & check reports")
                let info = element("planning.permission.reports", in: app)
                XCTAssertTrue(info.label.contains("Google Gemini") && info.label.contains(path), info.label)
                if attempt == 0 {
                    let screenshot = XCTAttachment(screenshot: app.screenshot())
                    screenshot.name = "local-reports-permission-" + language
                    screenshot.lifetime = .keepAlways
                    add(screenshot)
                }
                app.buttons["planning.permission.later"].tap()
                XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
                XCTAssertTrue(check.isEnabled)
            }
            app.terminate()
        }
    }

    @MainActor
    func testRouteGuidanceDeniedPermissionSurfaceRemainsUsable() {
        let deniedApp = launch(.guidanceDenied)
        let blockedTitle = deniedApp.staticTexts["guidance.blocked"].firstMatch
        XCTAssertTrue(
            blockedTitle.waitForExistence(timeout: 5)
        )
        XCTAssertTrue(deniedApp.buttons["guidance.openSettings"].exists)
    }

    @MainActor
    func testRouteGuidanceReducedAccuracyExplainsPreciseLocationRecovery() {
        let app = launch(.guidanceReducedAccuracy)

        let blocked = app.staticTexts["guidance.blocked"].firstMatch
        XCTAssertTrue(blocked.waitForExistence(timeout: 5))
        XCTAssertTrue(blocked.label.contains("Precise Location is off"))
        XCTAssertTrue(app.buttons["guidance.openSettings"].exists)
        XCTAssertTrue(app.buttons["guidance.done"].exists)
    }

    @MainActor
    func testRouteGuidanceRestrictedExplainsRestrictionWithoutFalseRecovery() {
        let app = launch(.guidanceRestricted)

        let blocked = app.staticTexts["guidance.blocked"].firstMatch
        XCTAssertTrue(blocked.waitForExistence(timeout: 5))
        XCTAssertTrue(blocked.label.contains("Location access is restricted"))
        XCTAssertFalse(app.buttons["guidance.openSettings"].exists)
        XCTAssertTrue(app.buttons["guidance.done"].exists)
    }

    @MainActor
    func testTrailBuddyGuidanceInLightAndDark() {
        for (name, arguments) in [("light", [String]()), ("dark", ["--trailmind-ui-dark-mode"])] {
            let app = launch(.guidanceDirect, extraArguments: arguments)
            XCTAssertTrue(element("guidance.progress", in: app).waitForExistence(timeout: 8))
            XCTAssertTrue(element("guidance.nextInstruction", in: app).exists)
            XCTAssertFalse(app.staticTexts["0 m"].exists)
            XCTAssertTrue(app.buttons["guidance.pause"].exists)
            captureScreen(named: "trailbuddy-" + name + "-guidance")
            let keep = app.alerts.buttons["Keep Guiding"].firstMatch
            XCTAssertTrue(tap(app.buttons["guidance.end"], until: keep, timeout: 8))
            keep.tap()
            XCTAssertTrue(app.buttons["guidance.pause"].exists)
            app.terminate()
        }
    }

    @MainActor
    func testRouteGuidanceAccessibilitySurfacesRemainUsable() {
        let accessibleApp = launch(
            .guidanceDirect,
            extraArguments: accessibilityStressArguments
        )

        let pause = accessibleApp.buttons["guidance.pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        captureScreen(named: "route-guidance-accessibility-xxxl-dark")
        XCTAssertTrue(waitUntilHittable(pause, in: accessibleApp, maximumSwipes: 12))
        XCTAssertGreaterThanOrEqual(pause.frame.height, 44)
        XCTAssertTrue(element("guidance.mapSummary", in: accessibleApp).exists)
        XCTAssertTrue(
            element("guidance.safety", in: accessibleApp)
                .waitForExistence(timeout: 5)
        )
        captureScreen(named: "route-guidance-accessibility-controls-xxxl-dark")
    }

    @MainActor
    private func launch(
        _ scenario: Scenario,
        language: String = "en",
        extraArguments: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--trailmind-ui-testing",
            "--trailmind-ui-scenario",
            scenario.rawValue,
            "-wanderful.interfaceLanguage", language
        ] + extraArguments
        if scenario == .onboarding {
            // The onboarding location step always meets an undecided permission.
            app.resetAuthorizationStatus(for: .location)
        }
        app.launch()
        return app
    }

    @MainActor
    private func exerciseAppStoreVisualPath(
        label: String,
        extraArguments: [String]
    ) {
        let app = launch(.core, extraArguments: extraArguments)
        XCTAssertTrue(app.buttons["home.example.loop"].waitForExistence(timeout: 5))
        captureScreen(named: "\(label)-home")

        let suggestions = element("planning.suggestions", in: app)
        tapHomeExample("home.example.loop", in: app, until: suggestions)
        XCTAssertTrue(routeAction(titled: "Ilsenburg North Loop", in: app).waitForExistence(timeout: 5))
        captureScreen(named: "\(label)-route-suggestions")

        openRoute(titled: "Ilsenburg North Loop", in: app)
        // Wait for the loop marker, which comes from the route even without network tiles.
        let start = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Start/Finish"))
            .firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        captureScreen(named: "\(label)-route-detail")

        returnHome(in: app)
        let profile = tabButton(.profile, in: app)
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        captureScreen(named: "\(label)-profile")

        let privacy = element("about.destination.privacyAndData", in: app)
        XCTAssertTrue(waitUntilHittable(privacy, in: app, maximumSwipes: 16, above: profile))
        privacy.tap()
        XCTAssertTrue(app.navigationBars["Privacy & data"].waitForExistence(timeout: 5))
        captureScreen(named: "\(label)-privacy-and-data")

        app.navigationBars.buttons["Profile"].tap()
        let help = element("about.destination.helpAndSafety", in: app)
        XCTAssertTrue(waitUntilHittable(help, in: app, maximumSwipes: 16, above: profile))
        help.tap()
        XCTAssertTrue(app.navigationBars["Help & safety"].waitForExistence(timeout: 5))
        captureScreen(named: "\(label)-help-and-safety")
    }

    @MainActor
    private func captureScreen(named name: String) {
        let app = XCUIApplication()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        // Native navigation animations can outlive accessibility existence by a few frames.
        Thread.sleep(forTimeInterval: 0.6)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func tapHomeExample(
        _ identifier: String,
        in app: XCUIApplication,
        until destination: XCUIElement,
        expectedConfirmation: String? = nil
    ) {
        let example = app.buttons[identifier]
        XCTAssertTrue(example.waitForExistence(timeout: 5))
        if !example.isHittable {
            let homeScroll = app.scrollViews.containing(.button, identifier: identifier).firstMatch
            let scrollTarget = homeScroll.exists ? homeScroll : app
            for _ in 0..<12 {
                if example.isHittable { break }
                if example.frame.midY < scrollTarget.frame.midY {
                    scrollTarget.swipeDown(velocity: .slow)
                } else {
                    scrollTarget.swipeUp(velocity: .slow)
                }
            }
        }
        XCTAssertTrue(example.isHittable, "The selected route idea should be reachable on Home.")
        let start = app.textFields["plan.start"]
        XCTAssertTrue(tap(example, until: start, timeout: 8))
        let submit = app.buttons["composer.submit"]
        XCTAssertTrue(waitUntilHittable(start, in: app))
        start.tap()
        start.typeText("Ilsenburg")
        if identifier == "home.example.pointToPoint" || identifier == "home.example.bike" {
            dismissKeyboardIfPresent(in: app)
            let end = app.textFields["plan.destination"], word = app.buttons["plan.token.destination"]
            XCTAssertTrue(waitUntilHittable(word, in: app))
            XCTAssertTrue(tap(word, until: end))
            XCTAssertTrue(waitUntilHittable(end, in: app))
            end.tap()
            end.typeText("Schierke")
        }
        dismissKeyboardIfPresent(in: app)
        let permission = element("planning.onlineConsent", in: app)
        for _ in 0..<8 {
            if permission.exists { break }
            app.swipeUp(velocity: .slow)
        }
        allowOnlinePlanning(in: app)
        XCTAssertTrue(waitUntilHittable(submit, in: app))
        let disclosure = element("home.example.disclosure", in: app)
        XCTAssertTrue(disclosure.exists)
        XCTAssertTrue(disclosure.label.contains("18"))
        XCTAssertTrue(disclosure.label.contains("Google Gemini"))
        XCTAssertLessThanOrEqual(disclosure.frame.maxY, submit.frame.minY + 1)
        if let expectedConfirmation {
            XCTAssertEqual(submit.label, expectedConfirmation)
            XCTAssertTrue(disclosure.label.contains("mindestens 18"))
            captureScreen(named: "example-consent-largest-de")
        }
        // A single confirmation must be enough, even during a slow navigation transition.
        XCTAssertTrue(submit.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(submit.wait(for: \.isHittable, toEqual: true, timeout: 5))
        submit.press(forDuration: 0.15)
        let arrived = destination.waitForExistence(timeout: 30)
        if !arrived { captureScreen(named: "example-did-not-arrive") }
        XCTAssertTrue(arrived, "The selected places should enter the expected planning state.")
    }

    /// Permission is given by the build button itself ("Allow & plan route"),
    /// so this only checks that the request is explicit before the tap.
    @MainActor
    private func allowOnlinePlanning(in app: XCUIApplication) {
        XCTAssertTrue(element("planning.onlineConsent", in: app).waitForExistence(timeout: 5))
    }

    /// The location step's only button opens the system prompt; the test declines it,
    /// so the first route asks for a typed start place.
    @MainActor
    private func passLocationStep(in app: XCUIApplication) {
        let continueButton = app.buttons["onboarding.continue"]
        XCTAssertTrue(app.staticTexts["Start right from your door"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(continueButton, in: app, maximumSwipes: 12))
        continueButton.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let decline = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Don")).firstMatch
        if decline.waitForExistence(timeout: 5) { decline.tap() }
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 8))
    }

    @MainActor
    private func skipOnlinePlanningStep(in app: XCUIApplication) {
        let later = app.buttons["onboarding.onlinePlanning.later"]
        XCTAssertTrue(later.waitForExistence(timeout: 5), "Onboarding should ask for online planning once.")
        XCTAssertTrue(waitUntilHittable(later, in: app, maximumSwipes: 12))
        later.tap()
    }

    @MainActor
    private func openComposer(in app: XCUIApplication) -> XCUIElement {
        let typeInstead = app.buttons["home.typeInstead"]
        XCTAssertTrue(typeInstead.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(typeInstead, in: app, maximumSwipes: 3))

        let prompt = app.textViews["composer.prompt"]
        XCTAssertTrue(
            tap(typeInstead, until: prompt),
            "Type instead should present the prompt composer."
        )
        return prompt
    }

    @MainActor
    private func openPointToPointRoute(in app: XCUIApplication) {
        tapHomeExample(
            "home.example.pointToPoint",
            in: app,
            until: element("planning.suggestions", in: app)
        )

        let routeLink = routeAction(
            titled: "Ilsenburg to Schierke Route",
            in: app
        )
        XCTAssertTrue(routeLink.waitForExistence(timeout: 5))
        // At the largest text sizes the card can start below the visible area.
        XCTAssertTrue(waitUntilHittable(routeLink, in: app))
        XCTAssertTrue(
            tap(routeLink, until: element("route.detail", in: app), timeout: 8),
            "The suggestion card should open its route detail."
        )
    }

    @MainActor
    private func startRouteGuidance(in app: XCUIApplication) {
        let start = app.buttons["route.startGuidance"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(start, in: app, maximumSwipes: 12))
        XCTAssertTrue(
            tap(start, until: element("guidance.screen", in: app), timeout: 8)
        )
    }

    @MainActor
    private func openLoopResearchRoute(in app: XCUIApplication) {
        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.suggestions", in: app)
        )
        let routeLink = routeAction(titled: "Ilsenburg North Loop", in: app)
        XCTAssertTrue(routeLink.waitForExistence(timeout: 5))
        XCTAssertTrue(
            routeLink.label.contains("Verified evidence:")
                || routeLink.label.contains("Important limitation:")
        )
        openRoute(titled: "Ilsenburg North Loop", in: app)
        openDetailsAndSources(in: app)
    }

    @MainActor
    @discardableResult
    private func openDetailsAndSources(
        in app: XCUIApplication,
        title: String = "Details & sources"
    ) -> XCUIElement {
        let button = app.buttons["route.detailsSources"]
        XCTAssertTrue(waitUntilHittable(
            button, in: app, maximumSwipes: 18, above: app.buttons["route.startGuidance"]
        ))
        let sheet = app.navigationBars[title]
        XCTAssertTrue(tap(button, until: sheet, timeout: 8), "Route evidence should open from Details & sources")
        return sheet
    }

    @MainActor
    private func checkResearchLimitations(
        in app: XCUIApplication,
        heading: String = "What to check",
        accessMessage: String = "Official access information wasn’t available."
    ) {
        let sectionHeading = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", heading))
            .firstMatch
        XCTAssertTrue(waitUntilHittable(sectionHeading, in: app, maximumSwipes: 24))
        let access = element("research.detail.limitation.access", in: app)
        XCTAssertTrue(access.exists)
        XCTAssertTrue(access.label.contains(accessMessage), access.label)
    }

    @MainActor
    private func expandResearchLimitations(in app: XCUIApplication, mappedPresenceMessage: String) {
        let mappedPresence = element("research.detail.limitation.mappedPresenceOnly", in: app)
        XCTAssertFalse(mappedPresence.exists, "The mapped-presence limitation should start collapsed")
        let showAll = app.buttons["research.detail.limitations.showAll"]
        XCTAssertTrue(waitUntilHittable(showAll, in: app, maximumSwipes: 14))
        XCTAssertTrue(tap(showAll, until: mappedPresence))
        XCTAssertTrue(mappedPresence.label.contains(mappedPresenceMessage), mappedPresence.label)
    }

    @MainActor
    private func openRoute(
        titled title: String,
        in app: XCUIApplication
    ) {
        let routeLink = routeAction(titled: title, in: app)
        XCTAssertTrue(routeLink.waitForExistence(timeout: 5))
        // At the largest text sizes the card can start below the visible area.
        XCTAssertTrue(waitUntilHittable(routeLink, in: app))
        XCTAssertTrue(
            tap(
                routeLink,
                until: element("route.detail", in: app),
                timeout: 8
            ),
            "The research route card should open its route detail."
        )
    }

    /// The yellow button of the compare screen. It opens the chosen route and describes it.
    @MainActor
    private func routeAction(
        titled title: String,
        in app: XCUIApplication
    ) -> XCUIElement {
        app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'route.open.' AND label CONTAINS %@", title))
            .firstMatch
    }

    /// Pulls the compare panel up to its cards, notes and "Plan something different".
    @MainActor
    private func openPanel(in app: XCUIApplication) {
        let toggle = app.buttons["planning.panel.toggle"]
        guard toggle.waitForExistence(timeout: 5) else { return } // One long page at the largest text sizes.
        XCTAssertTrue(tap(toggle, until: app.buttons["planning.startOver"], timeout: 5))
    }

    /// Leaves the detail page and the finished routes; Home and the tab bar come back.
    @MainActor
    private func returnHome(in app: XCUIApplication) {
        let leave = app.buttons["planning.leave"]
        XCTAssertTrue(tap(app.navigationBars.buttons.element(boundBy: 0), until: leave, timeout: 6))
        XCTAssertTrue(leave.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(tap(leave, until: app.buttons["home.typeInstead"], timeout: 6))
        XCTAssertTrue(app.buttons["home.readyRoutes"].exists, "The finished routes stay within reach.")
        XCTAssertTrue(tabButton(.profile, in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    @MainActor
    private func waitForLabel(
        _ label: String,
        on element: XCUIElement,
        timeout: TimeInterval = 5
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", label),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func onlinePlanningSetting(in app: XCUIApplication) -> XCUIElement {
        let setting = app.switches["profile.onlinePlanning"]
        // A full swipe on iPhone SE jumps past the switch into the privacy text.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34))
        for _ in 0..<6 {
            if setting.exists && setting.isHittable { return setting }
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        XCTAssertTrue(setting.exists && setting.isHittable, "Profile should expose the online planning switch.")
        return setting
    }

    @MainActor
    private func waitUntilHittable(
        _ element: XCUIElement,
        in app: XCUIApplication,
        maximumSwipes: Int = 8,
        above overlay: XCUIElement? = nil
    ) -> Bool {
        func isRevealed() -> Bool {
            guard element.exists, element.isHittable else { return false }
            guard let overlay, overlay.exists else { return true }
            // XCUITest can return a hit point behind the fixed route actions.
            return element.frame.maxY <= overlay.frame.minY
        }

        if isRevealed() { return true }

        for _ in 0..<maximumSwipes {
            if let overlay, overlay.exists, element.exists, element.frame.intersects(app.frame),
               element.frame.maxY > overlay.frame.minY {
                // Keep both ends inside the scrolling content. At AX5 on the SE,
                // even 70% down the screen can land on the fixed Start Route button.
                let viewport = app.frame
                let bottom = overlay.frame.minY - viewport.minY
                let startY = min(viewport.height * 0.7, bottom - 44)
                guard startY > 88 else { return false }
                let offset = min(startY - 88, viewport.height * 0.4, element.frame.maxY - overlay.frame.minY + 24)
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY / viewport.height))
                let end = start.withOffset(CGVector(dx: 0, dy: -offset))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
            } else if element.exists, element.frame.maxY < app.frame.height * 0.25 {
                // A swipe on a small phone can pass the element.
                app.swipeDown(velocity: .slow)
            } else {
                app.swipeUp()
            }
            if isRevealed() { return true }
        }
        return false
    }

    @MainActor
    private func tap(
        _ control: XCUIElement,
        until destination: XCUIElement,
        attempts: Int = 2,
        timeout: TimeInterval = 4
    ) -> Bool {
        if destination.exists { return true }

        for _ in 0..<attempts {
            guard control.exists, control.isHittable else { return false }
            control.tap()
            if destination.waitForExistence(timeout: timeout) { return true }
        }
        return false
    }

    @MainActor
    private func tap(
        _ control: XCUIElement,
        untilLabel label: String,
        attempts: Int = 2,
        timeout: TimeInterval = 4
    ) -> Bool {
        if control.label == label { return true }

        for _ in 0..<attempts {
            guard control.exists, control.isHittable else { return false }
            control.tap()
            if waitForLabel(label, on: control, timeout: timeout) { return true }
        }
        return false
    }

    @MainActor
    private func dismissKeyboardIfPresent(in app: XCUIApplication) {
        guard app.keyboards.firstMatch.exists else { return }

        // A fresh simulator can put the system's QuickPath tutorial over
        // the keyboard toolbar. Dismiss only that introduction.
        let introduction = app.otherElements["UIContinuousPathIntroductionView"]
        if introduction.exists {
            let next = introduction.buttons.firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 3))
            next.tap()
            XCTAssertTrue(introduction.waitForNonExistence(timeout: 5))
        }

        let semanticDone = app.buttons["composer.keyboardDone"].firstMatch
        if semanticDone.waitForExistence(timeout: 5) {
            XCTAssertTrue(semanticDone.wait(for: \.isHittable, toEqual: true, timeout: 5))
            semanticDone.tap()
            XCTAssertTrue(
                app.keyboards.firstMatch.waitForNonExistence(timeout: 6),
                "The semantic Done action should dismiss the keyboard."
            )
            return
        }

        let hideKeyboard = app.keyboards.buttons["Hide keyboard"]
        if hideKeyboard.exists {
            hideKeyboard.tap()
            return
        }

        XCTFail("No deterministic keyboard-dismiss action was available.")
    }
}
