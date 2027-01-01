import XCTest

/// An outing from its first name to the shared list. Tours come from the checked-in example routes.
final class OutingUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func open(_ screen: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "--trailmind-ui-online-planning-allowed",
                               "--trailbuddy-review-screen", screen, "-AppleLanguages", "(de)", "-wanderful.interfaceLanguage", "de"] + extra
        app.launch()
        return app
    }

    @MainActor private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    @MainActor private func elements(_ app: XCUIApplication, startingWith id: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", id))
    }

    @MainActor func testFirstOutingIsCreatedWithPeople() {
        let app = open("trips-empty")
        let first = app.buttons["trips.first"]
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        first.tap()
        let name = app.textFields["outing.name"], save = app.buttons["outing.save"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Harz im Mai")
        save.tap()

        // The new outing opens itself and asks for its first tour.
        XCTAssertTrue(app.staticTexts["Harz im Mai"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["outing.planTour"].firstMatch.waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["outing.addThing"].exists, "Alone, there is nothing to share out.")

        app.buttons["outing.people"].tap()
        let person = app.textFields["outing.person.name"]
        XCTAssertTrue(person.waitForExistence(timeout: 5))
        person.tap()
        person.typeText("Anna")
        app.buttons["outing.person.add"].tap()
        XCTAssertTrue(app.buttons["Anna entfernen"].waitForExistence(timeout: 4))
        XCTAssertTrue(person.isHittable, "The next name can be typed right away.")
        capture("outing-people")
        app.buttons["Fertig"].firstMatch.tap()
        XCTAssertTrue(person.waitForNonExistence(timeout: 5))
        let add = app.buttons["outing.addThing"]
        reveal(add, in: app)
        app.swipeDown(velocity: .fast)

        // Planning starts for this day of this outing.
        let plan = app.buttons["outing.planTour"].firstMatch
        XCTAssertTrue(plan.wait(for: \.isHittable, toEqual: true, timeout: 4))
        plan.tap()
        XCTAssertTrue(element(app, "plan.outing").waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Harz im Mai'")).firstMatch.exists)
        capture("outing-plan")
    }

    @MainActor func testAThreeDayTripIsPlannedInOneGo() {
        let app = open("outing-trip")
        let whole = app.buttons["outing.planAll"]
        XCTAssertTrue(whole.waitForExistence(timeout: 12))
        XCTAssertTrue(whole.wait(for: \.isHittable, toEqual: true, timeout: 6))
        XCTAssertGreaterThanOrEqual(whole.frame.height, 43.5)
        capture("outing-trip")
        tap(whole, until: app.buttons["plan.token.start"])
        XCTAssertTrue(app.buttons["plan.token.start"].label.contains("Sächsische Schweiz"))
        XCTAssertTrue(app.buttons["plan.token.length"].label.contains("3 Tage"))
        XCTAssertTrue(app.buttons["home.routeShape.multiDay"].isSelected)
        XCTAssertTrue(element(app, "plan.outing").label.contains("alle 3 Tage"))
        XCTAssertTrue(app.buttons["composer.submit"].isEnabled, "Neither a start nor a destination has to be known.")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture("outing-trip-plan")
    }

    @MainActor func testTheNextDayGoesOnWhereTheLastOneEnded() {
        let app = open("outing-trip-next")
        XCTAssertTrue(app.staticTexts["Weiter ab Schmilka"].waitForExistence(timeout: 12))
        let plan = app.buttons["outing.planTour"].firstMatch
        reveal(plan, in: app)
        tap(plan, until: app.buttons["plan.token.start"])
        XCTAssertTrue(app.buttons["plan.token.start"].label.contains("Schmilka"))
        XCTAssertTrue(app.buttons["home.routeShape.pointToPoint"].isSelected)
        XCTAssertTrue(app.buttons["plan.token.destination"].label.contains("offen"))
        XCTAssertTrue(app.buttons["composer.submit"].isEnabled)
        capture("outing-next-day")
    }

    @MainActor func testATripShowsEveryDayWithItsVillages() {
        let app = open("outing-trip-planned")
        let last = element(app, "outing.stage.3")
        XCTAssertTrue(last.waitForExistence(timeout: 12))
        XCTAssertTrue(element(app, "outing.stage.1").label.contains("Wehlen bis Rathen"))
        XCTAssertTrue(last.label.contains("Hohnstein bis Schmilka"))
        XCTAssertFalse(app.buttons["outing.planTour"].exists, "Every day is covered.")
    }

    @MainActor func testGroupSettlesOnTourAndSharesOutTheList() {
        let app = open("outing")
        let vote = app.buttons["outing.vote"].firstMatch
        XCTAssertTrue(vote.waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["outing.prepare"].firstMatch.wait(for: \.isHittable, toEqual: true, timeout: 6))
        reveal(vote, in: app)
        XCTAssertGreaterThanOrEqual(vote.frame.height, 43.5)
        let before = vote.label
        vote.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'outing.vote' AND label != %@", before)).firstMatch.waitForExistence(timeout: 4))

        let add = app.buttons["outing.addThing"]
        reveal(add, in: app)
        add.tap()
        let own = app.textFields["outing.ownThing"]
        XCTAssertTrue(own.waitForExistence(timeout: 5))
        capture("outing-things")
        own.tap()
        own.typeText("Kuchen\n")
        XCTAssertTrue(app.staticTexts["Kuchen"].firstMatch.waitForExistence(timeout: 5))
        capture("outing-shared-list")
    }

    @MainActor func testReadyTourGoesIntoOutingAndPackingIsShared() {
        let app = open("outing")
        let ready = app.buttons["outing.prepare"].firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 12))
        XCTAssertTrue(ready.wait(for: \.isHittable, toEqual: true, timeout: 6))
        XCTAssertGreaterThanOrEqual(ready.frame.height, 43.5)

        // The tour's page knows its outing.
        elements(app, startingWith: "outing.tour.open.").firstMatch.tap()
        let inOuting = app.buttons["route.outing"]
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 6))
        reveal(inOuting, in: app)
        XCTAssertTrue(inOuting.label.contains("Im Ausflug"))
        inOuting.tap()
        XCTAssertTrue(app.buttons["outing.takeOut"].waitForExistence(timeout: 5))
        capture("outing-of-tour")
    }

    @MainActor func testHomeLeadsBackToTheNextOuting() {
        let app = open("home-outing")
        let row = element(app, "home.nextOuting")
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        reveal(row, in: app)
        row.tap()
        XCTAssertTrue(element(app, "outing.title").waitForExistence(timeout: 6))
    }

    /// The page may still be arriving when its button already exists.
    @MainActor private func tap(_ button: XCUIElement, until target: XCUIElement) {
        for _ in 0..<3 where !target.exists {
            button.tap()
            if target.waitForExistence(timeout: 4) { return }
        }
        XCTAssertTrue(target.exists)
    }

    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        // The tab bar floats over the page and takes the taps on what lies below it.
        let bar = app.tabBars.firstMatch, edge = bar.exists ? bar.frame.minY : app.frame.maxY
        for _ in 0..<8 where !(element.exists && element.isHittable && element.frame.maxY < edge) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists && element.isHittable)
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
