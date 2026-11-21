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
            app.staticTexts["Your perfect day, mapped."]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(continueButton.exists)
        XCTAssertTrue(
            tap(continueButton, until: app.staticTexts["How do you want to move outside?"]),
            "The welcome action should advance to activity personalization."
        )

        XCTAssertTrue(app.buttons["onboarding.activity.unknown"].exists)
        app.buttons["onboarding.activity.hiking"].tap()
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["What feels like a comfortable hiking day?"]
                .waitForExistence(timeout: 5)
        )

        XCTAssertTrue(app.buttons["onboarding.distance.unknown"].exists)
        app.buttons["onboarding.distance.15"].tap()
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["How should the route come together?"]
                .waitForExistence(timeout: 5)
        )

        XCTAssertTrue(app.buttons["onboarding.route-shape.unknown"].exists)
        app.buttons["onboarding.route-shape.loop"].tap()
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["Your hiking day is taking shape."]
                .waitForExistence(timeout: 5)
        )

        XCTAssertTrue(app.buttons["onboarding.avoidance.unknown"].exists)
        app.buttons["onboarding.avoidance.steep-climbs"].tap()
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["What makes a day outside feel worth it?"]
                .waitForExistence(timeout: 5)
        )

        XCTAssertTrue(app.buttons["onboarding.interest.unknown"].exists)
        app.buttons["onboarding.interest.views"].tap()
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["Routed options. Honest guidance."].waitForExistence(timeout: 5),
            "Continue should advance to the planning-safety step."
        )

        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["Allow once, then just plan."].waitForExistence(timeout: 5),
            "Onboarding should ask for online planning once, before the recap."
        )
        XCTAssertTrue(waitForLabel("Allow online planning", on: continueButton))
        XCTAssertTrue(app.buttons["onboarding.onlinePlanning.later"].exists)
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["Meet the starting point for your adventures."]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(waitForLabel("Plan my first route", on: continueButton))
        XCTAssertTrue(
            tap(continueButton, until: app.buttons["home.typeInstead"]),
            "Plan my first route should finish onboarding at Home."
        )
    }

    @MainActor
    func testLanguageSelectionContinuesIntoLocalizedOnboarding() {
        for (language, welcome, activity) in [
            ("de", "Dein perfekter Tag auf der Karte.", "Wie möchtest du draußen unterwegs sein?"),
            ("en", "Your perfect day, mapped.", "How do you want to move outside?")
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "onboarding", "--trailmind-ui-language-onboarding", "-hasCompletedTrailMindOnboarding", "NO"]
            app.launch()
            let languageButton = app.buttons["languageSelection.\(language)"]
            XCTAssertTrue(languageButton.waitForExistence(timeout: 10), language)
            languageButton.tap()
            app.buttons["languageSelection.continue"].tap()
            XCTAssertTrue(app.staticTexts[welcome].waitForExistence(timeout: 10), language)
            app.buttons["onboarding.continue"].tap()
            XCTAssertTrue(app.staticTexts[activity].waitForExistence(timeout: 10), language)
            app.terminate()
        }
    }

    @MainActor
    func testGermanOnboardingShowsLocalizedChoicesAndSummary() {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "onboarding", "-wanderful.interfaceLanguage", "de"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Dein perfekter Tag auf der Karte."].waitForExistence(timeout: 10))
        let next = app.buttons["onboarding.continue"]
        next.tap()
        XCTAssertTrue(app.staticTexts["Wie möchtest du draußen unterwegs sein?"].waitForExistence(timeout: 5))
        let hiking = app.buttons["onboarding.activity.hiking"]
        XCTAssertEqual(hiking.value as? String, "Nicht ausgewählt")
        hiking.tap()
        XCTAssertEqual(hiking.value as? String, "Ausgewählt")
        XCTAssertEqual(app.buttons["onboarding.back"].label, "Vorheriger Schritt")
        next.tap()
        XCTAssertTrue(app.staticTexts["Was ist für dich ein angenehmer Wandertag?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Bisher: Wandern")).firstMatch.exists)
        // Each comfort option keeps its own description.
        XCTAssertEqual(
            app.buttons["onboarding.distance.25"].label,
            "15–25 km, Ein längerer Tag, wenn Route und Bedingungen passen"
        )
    }

    @MainActor
    func testOnboardingComfortCopyAdaptsAcrossEverySupportedActivity() {
        let app = launch(.onboarding)
        let continueButton = app.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(continueButton, until: app.buttons["onboarding.activity.hiking"])
        )

        let activityPaths = [
            ("hiking", "What feels like a comfortable hiking day?"),
            ("trail-running", "What feels like a comfortable trail-running day?"),
            ("biking", "What feels like a comfortable ride?")
        ]

        for (activityID, expectedTitle) in activityPaths {
            let activity = app.buttons["onboarding.activity.\(activityID)"]
            XCTAssertTrue(activity.waitForExistence(timeout: 5))
            activity.tap()
            continueButton.tap()
            XCTAssertTrue(app.staticTexts[expectedTitle].waitForExistence(timeout: 5))

            let backButton = app.buttons["onboarding.back"]
            XCTAssertTrue(backButton.waitForExistence(timeout: 5))
            backButton.tap()
            XCTAssertTrue(
                app.staticTexts["How do you want to move outside?"]
                    .waitForExistence(timeout: 5)
            )
        }

        app.buttons["onboarding.activity.unknown"].tap()
        continueButton.tap()
        XCTAssertTrue(
            app.staticTexts["What feels like a comfortable day?"]
                .waitForExistence(timeout: 5)
        )
    }

    @MainActor
    func testOnboardingUnknownPathKeepsEveryPlanningDefaultOpen() {
        let app = launch(.onboarding)
        let continueButton = app.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(continueButton, until: app.buttons["onboarding.activity.unknown"])
        )

        let unknownSteps = [
            "onboarding.activity.unknown",
            "onboarding.distance.unknown",
            "onboarding.route-shape.unknown",
            "onboarding.avoidance.unknown",
            "onboarding.interest.unknown"
        ]

        for unknownID in unknownSteps {
            let unknown = app.buttons[unknownID]
            XCTAssertTrue(unknown.waitForExistence(timeout: 5), "Missing \(unknownID)")
            unknown.tap()
            continueButton.tap()
        }

        XCTAssertTrue(app.staticTexts["Routed options. Honest guidance."].waitForExistence(timeout: 5))
        continueButton.tap()
        skipOnlinePlanningStep(in: app)
        XCTAssertTrue(
            app.staticTexts["Open by default, ready for your request"]
                .waitForExistence(timeout: 5)
        )
        let unsetValueCount = app.staticTexts.allElementsBoundByIndex
            .filter { $0.label == "Not set" }
            .count
        XCTAssertGreaterThanOrEqual(unsetValueCount, 5)
    }

    @MainActor
    func testOnboardingExplicitNoneRemainsDistinctFromUnknownInRecap() {
        let app = launch(.onboarding)
        let continueButton = app.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(continueButton, until: app.buttons["onboarding.activity.unknown"])
        )

        for unknownID in [
            "onboarding.activity.unknown",
            "onboarding.distance.unknown",
            "onboarding.route-shape.unknown"
        ] {
            let unknown = app.buttons[unknownID]
            XCTAssertTrue(unknown.waitForExistence(timeout: 5))
            unknown.tap()
            continueButton.tap()
        }

        let noAvoidances = app.buttons["onboarding.avoidance.none"]
        XCTAssertTrue(noAvoidances.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(noAvoidances, in: app))
        noAvoidances.tap()
        continueButton.tap()

        let noExperiences = app.buttons["onboarding.interest.none"]
        XCTAssertTrue(noExperiences.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(noExperiences, in: app))
        noExperiences.tap()
        continueButton.tap()

        XCTAssertTrue(app.staticTexts["Routed options. Honest guidance."].waitForExistence(timeout: 5))
        continueButton.tap()
        skipOnlinePlanningStep(in: app)
        XCTAssertTrue(
            app.staticTexts["Meet the starting point for your adventures."]
                .waitForExistence(timeout: 5)
        )
        let explicitNoneCount = app.staticTexts.allElementsBoundByIndex
            .filter { $0.label == "None selected" }
            .count
        XCTAssertGreaterThanOrEqual(explicitNoneCount, 2)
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
        XCTAssertTrue(
            tap(continueButton, until: app.buttons["onboarding.activity.unknown"])
        )

        for unknownID in [
            "onboarding.activity.unknown",
            "onboarding.distance.unknown",
            "onboarding.route-shape.unknown",
            "onboarding.avoidance.unknown",
            "onboarding.interest.unknown"
        ] {
            let unknown = app.buttons[unknownID]
            XCTAssertTrue(unknown.waitForExistence(timeout: 5), "Missing \(unknownID)")
            XCTAssertTrue(waitUntilHittable(unknown, in: app, maximumSwipes: 12))
            unknown.tap()
            XCTAssertTrue(waitUntilHittable(continueButton, in: app, maximumSwipes: 12))
            continueButton.tap()
        }

        XCTAssertTrue(app.staticTexts["Routed options. Honest guidance."].waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(continueButton, in: app, maximumSwipes: 12))
        continueButton.tap()
        skipOnlinePlanningStep(in: app)
        XCTAssertTrue(
            app.staticTexts["Open by default, ready for your request"]
                .waitForExistence(timeout: 5)
        )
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

        // Round 1 intentionally hides the tab bar inside route detail.
        let backToResults = app.navigationBars.buttons["Your routes"]
        XCTAssertTrue(backToResults.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(backToResults, until: app.buttons["tab.profile"]))
        let profile = app.buttons["tab.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        XCTAssertFalse(element("premium.profile.status", in: app).exists)
        XCTAssertFalse(app.buttons["premium.profile.restore"].exists)
        XCTAssertFalse(app.buttons["premium.profile.manage"].exists)
    }

    @MainActor
    func testGermanProfileRowsSpeakGermanToVoiceOver() {
        let app = launch(.core, language: "de")
        let profile = app.buttons["tab.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()

        let privacy = element("about.destination.privacyAndData", in: app)
        XCTAssertTrue(waitUntilHittable(privacy, in: app, maximumSwipes: 12))
        XCTAssertEqual(
            privacy.label,
            "Datenschutz. Prüfe die aktuelle Datennutzung und die lokalen Kontrollen."
        )
        XCTAssertTrue(
            app.staticTexts[
                "Wanderful hat derzeit keine Nutzerkonten, keine Cloud-Synchronisation, keine Werbung und keine Analysedienste."
            ].exists
        )
        privacy.tap()
        XCTAssertTrue(app.navigationBars["Datenschutz"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(waitUntilHittable(app.buttons["premium.subscribe.annual"], in: app))
        XCTAssertTrue(app.staticTexts["Wanderful Premium Annual"].exists)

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
            let firstStats = element("route.measuredStats.22222222-2222-4222-8222-222222222221", in: app)
            XCTAssertTrue(firstStats.waitForExistence(timeout: 5))
            let planTop = app.buttons["tab.plan"].frame.minY
            XCTAssertLessThanOrEqual(firstStats.frame.maxY, planTop - 8, "All first-card measurements must clear the raised Plan button without scrolling.")
            XCTAssertGreaterThanOrEqual(firstStats.frame.minX, 0)
            XCTAssertLessThanOrEqual(firstStats.frame.maxX, app.frame.width)
            captureScreen(named: "trailbuddy-" + name + "-results")
            XCTAssertTrue(waitUntilHittable(app.buttons["planning.startOver"], in: app, maximumSwipes: 8))
            let lastStats = element("route.measuredStats.22222222-2222-4222-8222-222222222223", in: app)
            XCTAssertTrue(lastStats.exists)
            XCTAssertLessThanOrEqual(lastStats.frame.maxY, planTop - 8, "The last card must scroll completely above the tab bar.")
            captureScreen(named: "trailbuddy-" + name + "-results-last")
            for _ in 0..<8 {
                if firstStats.exists && firstStats.frame.minY > 100 && firstStats.frame.maxY < planTop { break }
                app.swipeDown()
            }
            openRoute(titled: "Ilsenburg North Loop", in: app)
            XCTAssertTrue(app.buttons["route.exportGPX"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["tab.plan"].exists, "Detail uses its own bottom actions.")
            captureScreen(named: "trailbuddy-" + name + "-detail")
            app.buttons["route.map.open"].tap()
            XCTAssertTrue(app.navigationBars["Route map"].waitForExistence(timeout: 5))
            app.buttons["Done"].tap()
            let preparation = app.buttons["route.preparation"]
            XCTAssertTrue(waitUntilHittable(preparation, in: app, maximumSwipes: 14))
            preparation.tap()
            XCTAssertTrue(app.navigationBars["Pack & prepare"].waitForExistence(timeout: 5))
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
    func testHomeKeepsMainRouteShapeSelectionAcrossTabs() {
        let app = launch(.core)
        let pointToPoint = app.buttons["home.routeShape.pointToPoint"]
        XCTAssertTrue(pointToPoint.waitForExistence(timeout: 5))
        pointToPoint.tap()
        XCTAssertTrue(pointToPoint.isSelected)
        app.buttons["tab.saved"].tap()
        app.buttons["tab.plan"].tap()
        XCTAssertTrue(pointToPoint.isSelected)
        pointToPoint.tap()
        XCTAssertFalse(pointToPoint.isSelected)
        XCTAssertTrue(app.buttons["home.routeShape.multiDay"].exists)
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
            ("de", "Wohin soll's gehen?", "Routenanfrage", "Erlauben & Route bauen"),
            ("en", "Where to?", "Route request", "Allow & build route")
        ] {
            let app = launch(.core, language: language)
            let prompt = openComposer(in: app)
            let greeting = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", heading))
                .firstMatch
            XCTAssertTrue(greeting.waitForExistence(timeout: 5), language)
            XCTAssertEqual(prompt.label, inputLabel, language)
            XCTAssertEqual(app.buttons["composer.submit"].label, submitTitle, language)
            app.terminate()
        }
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
        for title in [
            "Ilsenburg North Loop",
            "Ilsenburg South Loop",
            "Ilsenburg Ridge Loop"
        ] {
            XCTAssertTrue(routeAction(titled: title, in: app).waitForExistence(timeout: 5))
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

        let requestSummary = app.staticTexts[
            "Built around “Plan a 15 km hiking loop around Ilsenburg”"
        ]
        XCTAssertTrue(requestSummary.waitForExistence(timeout: 5))
        XCTAssertEqual(
            requestSummary.identifier,
            "planning.requestSummary"
        )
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
        let profile = app.buttons["tab.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()

        let privacy = element("about.destination.privacyAndData", in: app)
        XCTAssertTrue(waitUntilHittable(privacy, in: app, maximumSwipes: 16))
        privacy.tap()
        XCTAssertTrue(app.navigationBars["Privacy & data"].waitForExistence(timeout: 5))
        XCTAssertFalse(element("about.link.privacyPolicy", in: app).exists)

        app.navigationBars.buttons["Profile"].tap()
        let help = element("about.destination.helpAndSafety", in: app)
        XCTAssertTrue(waitUntilHittable(help, in: app, maximumSwipes: 16))
        help.tap()
        XCTAssertTrue(app.navigationBars["Help & safety"].waitForExistence(timeout: 5))
        XCTAssertFalse(element("about.link.supportWebsite", in: app).exists)
    }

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
        let welcome = onboardingApp.staticTexts["Your perfect day, mapped."]
        XCTAssertTrue(welcome.waitForExistence(timeout: 5))
        captureScreen(named: "native-onboarding-accessibility-stress")

        let continueButton = onboardingApp.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(
                continueButton,
                until: onboardingApp.staticTexts["How do you want to move outside?"]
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
        XCTAssertEqual(save.label, "Route speichern")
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
        let planningNotes = app.buttons["Planning notes"]
        XCTAssertTrue(planningNotes.waitForExistence(timeout: 5))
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
        XCTAssertTrue(waitForLabel("Allow & build route", on: app.buttons["composer.submit"]))
        closeComposer(prompt, in: app)
        XCTAssertFalse(element("planning.suggestions", in: app).exists)
        prompt = openComposer(in: app)
        XCTAssertTrue(element("planning.onlineConsent", in: app).waitForExistence(timeout: 5))
        closeComposer(prompt, in: app)

        // Allowing it once in Profile is remembered for the next request.
        let profileTab = app.buttons["tab.profile"]
        XCTAssertTrue(profileTab.waitForExistence(timeout: 5))
        profileTab.tap()
        let setting = app.switches["profile.onlinePlanning"]
        XCTAssertTrue(waitUntilHittable(setting, in: app, maximumSwipes: 6))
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
        XCTAssertTrue(waitForLabel("Build route", on: app.buttons["composer.submit"]))

        // Turning it off asks again.
        let status = element("planning.onlineStatus", in: app)
        XCTAssertTrue(waitUntilHittable(status, in: app))
        status.tap()
        let turnOff = app.buttons["planning.onlineTurnOff"]
        XCTAssertTrue(turnOff.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilHittable(turnOff, in: app))
        turnOff.tap()
        XCTAssertTrue(element("planning.onlineConsent", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel("Allow & build route", on: app.buttons["composer.submit"]))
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
        XCTAssertTrue(tap(app.buttons["onboarding.skipPersonalization"], until: app.buttons["home.typeInstead"]))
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
        app.buttons["tab.profile"].tap()
        let setting = app.switches["profile.onlinePlanning"]
        XCTAssertTrue(waitUntilHittable(setting, in: app, maximumSwipes: 6))
        XCTAssertEqual(setting.value as? String, "1")
        setting.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(setting.value as? String, "0")
        app.buttons["tab.plan"].tap()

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
    func testStartFromHereUsesOnlineConsentAndShowsLoopSuggestions() {
        let app = launch(.core, extraArguments: ["--trailmind-ui-from-here"])
        let fromHere = app.buttons["home.fromHere"]
        XCTAssertTrue(waitUntilHittable(fromHere, in: app))
        fromHere.tap()
        let submit = app.buttons["home.fromHere.submit"]
        XCTAssertTrue(waitForLabel("Allow & build route", on: submit))
        XCTAssertTrue(tap(submit, until: element("planning.suggestions", in: app), timeout: 12))
    }

    @MainActor
    func testClosingStartFromHereIgnoresLateLocationAndLeavesHomeUsable() {
        let app = launch(.core, extraArguments: [
            "--trailmind-ui-from-here", "--trailmind-ui-from-here-late-result"
        ])
        let fromHere = app.buttons["home.fromHere"]
        XCTAssertTrue(waitUntilHittable(fromHere, in: app))
        fromHere.tap()
        let submit = app.buttons["home.fromHere.submit"]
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

        let savedTab = app.buttons["tab.saved"]
        let backToResults = app.navigationBars.buttons["Your routes"]
        XCTAssertTrue(backToResults.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(backToResults, until: savedTab))
        XCTAssertTrue(savedTab.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(savedTab, until: element("saved.populatedState", in: app), timeout: 8)
        )

        let savedRoute = app.buttons["saved.route.\(pointToPointRouteID)"]
        XCTAssertTrue(savedRoute.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(savedRoute, until: element("route.detail", in: app)),
            "The saved route row should reopen its route detail."
        )

        let backButton = app.navigationBars.buttons["Saved"]
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            tap(backButton, until: element("saved.populatedState", in: app))
        )

        let remove = app.buttons["saved.remove.\(pointToPointRouteID)"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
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
        XCTAssertTrue(
            purpose.label.contains("only while the guidance screen is open")
        )

        let start = app.buttons["route.startGuidance"]
        XCTAssertTrue(waitUntilHittable(start, in: app, maximumSwipes: 12))
        XCTAssertTrue(
            tap(start, until: element("guidance.screen", in: app), timeout: 8)
        )

        let pause = app.buttons["guidance.pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        XCTAssertTrue(element("guidance.mapSummary", in: app).exists)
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

        tapHomeExample(
            "home.example.loop",
            in: app,
            until: element("planning.suggestions", in: app)
        )
        XCTAssertTrue(
            routeAction(titled: "Ilsenburg North Loop", in: app)
                .waitForExistence(timeout: 5)
        )
        captureScreen(named: "\(label)-route-suggestions")

        openRoute(titled: "Ilsenburg North Loop", in: app)
        captureScreen(named: "\(label)-route-detail")

        // Route detail intentionally hides the tab bar; return to results first.
        let backToResults = app.navigationBars.buttons["Your routes"]
        XCTAssertTrue(backToResults.waitForExistence(timeout: 5))
        XCTAssertTrue(tap(backToResults, until: app.buttons["tab.profile"]))
        let profile = app.buttons["tab.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        captureScreen(named: "\(label)-profile")

        let privacy = element("about.destination.privacyAndData", in: app)
        // At the largest text size the profile needs about 24 swipes to reach it.
        XCTAssertTrue(waitUntilHittable(privacy, in: app, maximumSwipes: 32))
        privacy.tap()
        XCTAssertTrue(app.navigationBars["Privacy & data"].waitForExistence(timeout: 5))
        captureScreen(named: "\(label)-privacy-and-data")

        app.navigationBars.buttons["Profile"].tap()
        let help = element("about.destination.helpAndSafety", in: app)
        XCTAssertTrue(waitUntilHittable(help, in: app, maximumSwipes: 20))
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
        until destination: XCUIElement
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
        let start = app.textFields["home.example.start"]
        XCTAssertTrue(tap(example, until: start, timeout: 8))
        let submit = app.buttons["home.example.submit"]
        XCTAssertFalse(submit.isEnabled, "An example must not submit a preset place")
        start.tap()
        start.typeText("Ilsenburg")
        let end = app.textFields["home.example.destination"]
        if end.exists {
            XCTAssertFalse(submit.isEnabled, "Point-to-point examples need a destination")
            end.tap()
            end.typeText("Schierke")
        }
        dismissKeyboardIfPresent(in: app)
        allowOnlinePlanning(in: app)
        XCTAssertTrue(
            tap(submit, until: destination, timeout: 8),
            "The selected places should enter the expected planning state."
        )
    }

    /// Permission is given by the build button itself ("Allow & build route"),
    /// so this only checks that the request is explicit before the tap.
    @MainActor
    private func allowOnlinePlanning(in app: XCUIApplication) {
        XCTAssertTrue(element("planning.onlineConsent", in: app).waitForExistence(timeout: 5))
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

    @MainActor
    private func routeAction(
        titled title: String,
        in app: XCUIApplication
    ) -> XCUIElement {
        app.buttons
            .matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@",
                    "route.open."
                )
            )
            .matching(NSPredicate(format: "label BEGINSWITH %@", title))
            .firstMatch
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
            app.swipeUp()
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

        let exampleDone = app.buttons["home.example.keyboardDone"]
        let semanticDone = exampleDone.exists ? exampleDone : app.buttons["composer.keyboardDone"]
        if semanticDone.waitForExistence(timeout: 2) {
            semanticDone.tap()
            XCTAssertTrue(
                app.keyboards.firstMatch.waitForNonExistence(timeout: 2),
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
