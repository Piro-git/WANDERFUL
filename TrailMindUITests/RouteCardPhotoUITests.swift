import XCTest
import UIKit

final class RouteCardPhotoUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testSourceActionIsSeparateFromNavigationInBothLanguages() {
        for (language, sourceTitle, caption) in [
            ("en", "Photo source", "Photo of a route stop:"),
            ("de", "Fotoquelle", "Foto eines Routenstopps:")
        ] {
            let app = launch(language: language)
            let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch
            XCTAssertTrue(source.waitForExistence(timeout: 10))
            for _ in 0..<5 where !source.isHittable { app.swipeUp() }
            XCTAssertTrue(source.isHittable)
            XCTAssertGreaterThanOrEqual(source.frame.height, 44)
            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            XCTAssertTrue(route.label.contains(caption))
            XCTAssertTrue(source.label.contains("Synthetic fixture author"))
            capture(app, "Card photo · " + language)
            source.tap()
            XCTAssertTrue(app.navigationBars[sourceTitle].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Synthetic stop · offline image fixture"].exists)
            XCTAssertTrue(app.staticTexts["route.commons.credit"].label.contains("Synthetic fixture author"))
            capture(app, "Card source · " + language)
            app.buttons[language == "de" ? "Fertig" : "Done"].tap()
            for _ in 0..<5 where !route.isHittable { app.swipeDown() }
            route.tap()
            XCTAssertTrue(app.scrollViews["route.detail"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["route.detail.photoSource"].waitForExistence(timeout: 5),
                          "The card photos stay browsable in route detail, with their source.")
            capture(app, "Detail photos · " + language)
            app.buttons["route.detail.photoSource"].tap()
            XCTAssertTrue(app.navigationBars[sourceTitle].waitForExistence(timeout: 5))
            app.buttons[language == "de" ? "Fertig" : "Done"].tap()
            let stopSource = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.stop.photoSource.")).firstMatch
            for _ in 0..<18 where !stopSource.isHittable { app.swipeUp() }
            XCTAssertTrue(stopSource.isHittable)
            stopSource.tap()
            XCTAssertTrue(app.navigationBars[sourceTitle].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["route.commons.credit"].label.contains("Synthetic fixture author"))
            app.terminate()
        }
    }

    @MainActor
    func testRouteCopyAndStatisticsUseSelectedLanguage() {
        for (language, distance, climb, duration, limitation) in [
            ("de", "Strecke", "Aufstieg", "Zeit", "Technische Wegschwierigkeit unbekannt"),
            ("en", "distance", "climb", "Time", "Technical trail difficulty data unavailable")
        ] {
            let app = launch(language: language)
            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            XCTAssertTrue(route.waitForExistence(timeout: 10))
            XCTAssertTrue(route.label.contains(distance))
            XCTAssertTrue(route.label.contains(climb))
            XCTAssertTrue(route.label.contains(limitation))
            XCTAssertFalse(route.label.contains("GraphHopper"))
            route.tap()
            XCTAssertTrue(app.scrollViews["route.detail"].waitForExistence(timeout: 5))
            let summary = app.staticTexts["route.quality.summary"]
            for _ in 0..<5 where !summary.isHittable { app.swipeUp() }
            XCTAssertTrue(summary.exists)
            XCTAssertTrue(summary.label.contains(language == "de" ? "Route berechnet:" : "Route calculated:"))
            XCTAssertFalse(summary.label.contains("GraphHopper"))
            XCTAssertTrue(app.staticTexts[duration].exists)
            capture(app, "Localized route detail · " + language)
            app.terminate()
        }
    }

    @MainActor
    func testFallbacksAndPendingImageKeepRouteNavigable() {
        for mode in ["none", "invalid", "offline", "corrupt", "slow"] {
            let app = launch(extra: ["--card-photo-" + mode])
            let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            XCTAssertTrue(route.waitForExistence(timeout: 8))
            XCTAssertFalse(route.label.contains("Photo of a route stop:"))
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch.exists)
            capture(app, "Map fallback · " + mode)
            route.tap()
            XCTAssertTrue(app.scrollViews["route.detail"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor
    func testPhotosSwipeToTheLastMapPageWithoutOpeningTheRoute() {
        let app = launch()
        let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        let page = app.descendants(matching: .any)["route.media.pageControl"]
        XCTAssertTrue(page.exists)
        swipeCardToMap(in: app, source: source, page: page)
        XCTAssertTrue(NSPredicate(format: "value CONTAINS %@", "Route map").evaluate(with: page)
                      || waitForMap(page))
        XCTAssertFalse(source.exists, "The map must not claim attribution for a photo that is not showing.")
        XCTAssertFalse(app.scrollViews["route.detail"].exists)
        capture(app, "Last page · Apple Maps route")
        let route = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
        route.tap()
        XCTAssertTrue(app.scrollViews["route.detail"].waitForExistence(timeout: 8))
    }

    @MainActor
    private func swipeCardToMap(in app: XCUIApplication, source: XCUIElement, page: XCUIElement) {
        // Swipe across the image between the comparison badge and photo
        // credit, clear of the screen edges and the row's source button.
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        XCTAssertTrue(source.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let y = source.frame.midY + (page.frame.midY - source.frame.midY) * 0.25
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let inset = app.frame.width * 0.14
        let start = origin.withOffset(CGVector(dx: app.frame.width - inset, dy: y))
        let end = origin.withOffset(CGVector(dx: inset, dy: y))
        // Cross the page midpoint even when the simulator coalesces touch events.
        start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
    }

    @MainActor
    private func waitForMap(_ page: XCUIElement) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "Route map"), object: page)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    @MainActor
    func testLargestGermanTextKeepsSourceReachable() {
        let app = launch(language: "de", extra: ["--trailmind-ui-accessibility-xxxl", "-UIAccessibilityReduceMotionEnabled", "YES"])
        let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch
        for _ in 0..<12 where !source.isHittable { app.swipeUp() }
        XCTAssertTrue(source.waitForExistence(timeout: 8))
        XCTAssertTrue(source.isHittable)
        capture(app, "Card photo · de largest type")
        source.tap()
        XCTAssertTrue(app.navigationBars["Fotoquelle"].waitForExistence(timeout: 5))
        let credit = app.staticTexts["route.commons.credit"]
        for _ in 0..<6 where !credit.isHittable { app.swipeUp() }
        XCTAssertTrue(credit.isHittable)
        XCTAssertGreaterThan(credit.frame.height, 100, "The sheet must retain the requested accessibility text size.")
        capture(app, "Card source · de largest type")
    }

    @MainActor
    func testStageOpensMapWithOptionalTrails() {
        let app = launch(language: "de", extra: ["--card-photo-map-stops", "--card-photo-point-to-point", "--card-photo-stages"])
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        let stage = app.buttons["route.stage.1"]
        for _ in 0..<15 where !stage.exists || !stage.isHittable { app.swipeUp() }
        XCTAssertTrue(stage.isHittable)
        XCTAssertTrue(stage.label.contains("Bis Testdorf"))
        let night = app.buttons["route.night.1"]
        XCTAssertTrue(night.waitForExistence(timeout: 5))
        XCTAssertTrue(night.label.contains("Testdorf"))
        XCTAssertTrue(night.label.contains("21 Unterkünfte"), "The places to stay belong to the night, not to the day's walk.")
        capture(app, "Stage list · de")
        stage.tap()
        let toggle = app.switches["route.map.trails"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        let initial = toggle.value as? String
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertNotEqual(toggle.value as? String, initial)
    }

    @MainActor
    func testStopListOpensSourcedMapMarkersForLoopAndPointToPoint() {
        for (mode, language) in [("loop", "en"), ("point", "de"), ("largest", "de")] {
            let app = launch(language: language, extra: ["--card-photo-map-stops"] + (mode == "point" ? ["--card-photo-point-to-point", "--trailmind-ui-dark-mode"] : mode == "largest" ? ["--trailmind-ui-accessibility-xxxl", "-UIAccessibilityReduceMotionEnabled", "YES"] : []))
            let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 10)); card.tap()
            let stop = app.buttons["route.stop.open.3"]
            for _ in 0..<45 where !stop.isHittable { app.swipeUp() }
            XCTAssertTrue(stop.isHittable)
            XCTAssertFalse(app.buttons["route.stop.open.2"].exists, "Missing coordinates must not open an invented map position.")
            capture(app, "Stop list · " + mode)
            stop.tap()
            let marker = app.buttons["route.stop.marker.3"]
            XCTAssertTrue(marker.waitForExistence(timeout: 8))
            XCTAssertTrue(marker.label.contains("Synthetic stop · no photo"))
            XCTAssertTrue(app.descendants(matching: .any)["route.stop.selected"].firstMatch.label.contains("3."))
            XCTAssertFalse(app.buttons["route.stop.marker.2"].exists)
            capture(app, "Selected stop map · " + mode)
            let done = app.buttons[language == "de" ? "Fertig" : "Done"]
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 8))
            let openMap = app.buttons["route.map.open"]
            for _ in 0..<6 where !openMap.isHittable { app.swipeDown() }
            XCTAssertTrue(openMap.isHittable)
            openMap.tap()
            let first = app.buttons["route.stop.marker.1"]
            XCTAssertTrue(first.waitForExistence(timeout: 8))
            Thread.sleep(forTimeInterval: 1) // Allow MapKit camera/annotation layout to settle.
            XCTAssertTrue(first.isHittable)
            capture(app, "Stop map overview · " + mode)
            first.tap()
            capture(app, "Stop marker tapped · " + mode)
            XCTAssertTrue(app.descendants(matching: .any)["route.stop.selected"].firstMatch.label.contains("1."))
            capture(app, "Stop marker tapped · " + mode)
            if mode == "largest" {
                XCTAssertGreaterThan(app.descendants(matching: .any)["route.stop.selected"].firstMatch.frame.height, 80,
                    "The map sheet must retain the requested largest Dynamic Type size.")
                XCTAssertTrue(app.buttons["route.stop.marker.3"].isHittable)
                XCTAssertLessThanOrEqual(app.buttons["route.terrain.open"].frame.width, 70,
                    "Terrain preview must not cover the stops at the largest text size.")
            }
            app.terminate()
        }
    }

    @MainActor
    func testNumberedSnapshotAcrossAppearances() {
        for (variant, arguments) in [("light", ["--trailmind-ui-light-mode"]), ("dark", ["--trailmind-ui-dark-mode"]),
            ("xxxl", ["--trailmind-ui-dark-mode", "--trailmind-ui-accessibility-xxxl", "-UIAccessibilityReduceMotionEnabled", "YES"])] {
            let app = launch(extra: ["--card-photo-map-stops"] + arguments)
            let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch
            XCTAssertTrue(source.waitForExistence(timeout: 10))
            let page = app.descendants(matching: .any)["route.media.pageControl"]
            swipeCardToMap(in: app, source: source, page: page)
            XCTAssertTrue(waitForMap(page))
            // The static map stays hidden from VoiceOver to avoid duplicate
            // route actions. Verify the rendered berry pins in the screenshot.
            var rendered = false
            for _ in 0..<12 {
                if Self.containsStopColour(app.screenshot().image) { rendered = true; break }
                Thread.sleep(forTimeInterval: 0.5)
            }
            XCTAssertTrue(rendered, "Wait for the numbered static map to render.")
            capture(app, "round2-numbered-snapshot-" + variant)
            app.terminate()
        }
    }

    private static func containsStopColour(_ image: UIImage) -> Bool {
        guard let source = image.cgImage else { return false }
        let width = source.width, height = source.height
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
            return true
        }
        guard drawn else { return false }
        var count = 0
        for index in stride(from: 0, to: rgba.count, by: 4) {
            let r = Int(rgba[index]), g = Int(rgba[index + 1]), b = Int(rgba[index + 2])
            if (80...160).contains(r), (35...100).contains(g), (70...155).contains(b),
               r - g > 25, b - g > 20 { count += 1 }
        }
        return count > 150
    }

    @MainActor
    func testVisibleCardRendersWhileDuplicateRequestsAreHeld() {
        let app = launch(extra: ["--card-photo-contention"])
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let began = Date()
        let status = app.staticTexts["fixture.transport"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("waiters=4"), status.label)
        let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch
        var rendered = false
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if source.exists && Self.containsFixtureColour(app.screenshot().image) { rendered = true; break }
            Thread.sleep(forTimeInterval: 0.2)
        }
        let elapsed = Date().timeIntervalSince(began)
        print("PHOTO_VISIBLE_FIXTURE before-release=\(rendered) elapsed=\(elapsed) status=\(status.label)")
        if rendered {
            XCTAssertTrue(status.label.contains("pending=1"), status.label)
            XCTAssertTrue(status.label.contains("responses=1"), status.label)
        }
        capture(app, "contention-before-release")
        app.buttons["fixture.release"].tap()
        if !rendered {
            XCTAssertTrue(source.waitForExistence(timeout: 10))
            print("PHOTO_VISIBLE_FIXTURE after-release=\(Date().timeIntervalSince(began))")
        }
        XCTAssertTrue(rendered, "First visible card should render its own image while duplicate requests wait")
        app.terminate()
    }

    private static func containsFixtureColour(_ image: UIImage) -> Bool {
        guard let source = image.cgImage else { return false }
        let width = source.width, height = source.height
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
            return true
        }
        guard drawn else { return false }
        var count = 0
        for index in stride(from: 0, to: rgba.count, by: 4) {
            if rgba[index] < 50 && rgba[index + 1] > 140 && rgba[index + 2] > 140 { count += 1 }
        }
        return count > 3_000
    }

    @MainActor
    func testGatedPhotoAfterEarlyMarkerInteraction() {
        for zoom in [false, true] {
            let start = Date()
            let app = launch(extra: ["--card-photo-map-stops", "--card-photo-gated"])
            let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 10))
            let transport = app.staticTexts["fixture.transport"]
            XCTAssertTrue(transport.waitForExistence(timeout: 5))
            let requested = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "pending=1"), object: transport)
            XCTAssertEqual(XCTWaiter.wait(for: [requested], timeout: 10), .completed, transport.label)
            print("PHOTO_PHASE first-card-and-request \(Date().timeIntervalSince(start)) \(transport.label)")
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch.exists)
            card.tap()
            let marker = app.buttons["route.stop.marker.1"]
            XCTAssertTrue(marker.waitForExistence(timeout: 8))
            let map = app.descendants(matching: .any)["route.detail.photos"]
            if zoom { map.pinch(withScale: 1.3, velocity: 1) }
            XCTAssertTrue(marker.waitForExistence(timeout: 5))
            marker.tap()
            let selected = app.descendants(matching: .any)["route.stop.selected"].firstMatch
            XCTAssertTrue(selected.label.contains("1."))
            let markerBefore = marker.frame
            capture(app, "gated-before-release-map")
            let release = app.buttons["fixture.release"]
            XCTAssertTrue(release.isHittable)
            let releasedAt = Date()
            release.tap()
            let response = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "responses=1"), object: transport)
            XCTAssertEqual(XCTWaiter.wait(for: [response], timeout: 10), .completed, transport.label)
            print("PHOTO_PHASE response \(Date().timeIntervalSince(releasedAt)) \(transport.label)")
            let page = app.descendants(matching: .any)["route.media.pageControl"]
            XCTAssertTrue(page.waitForExistence(timeout: 10), "Successful image must enter the gallery")
            print("PHOTO_PHASE gallery \(Date().timeIntervalSince(releasedAt)) value=\(String(describing: page.value))")
            XCTAssertTrue(String(describing: page.value).contains("Route map"), "The interacted map must stay selected")
            XCTAssertTrue(selected.label.contains("1."))
            XCTAssertTrue(marker.exists)
            XCTAssertEqual(marker.frame.midX, markerBefore.midX, accuracy: 5)
            XCTAssertEqual(marker.frame.midY, markerBefore.midY, accuracy: 5)
            capture(app, "gated-after-release-map")
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let y = marker.frame.midY
            origin.withOffset(CGVector(dx: 35, dy: y)).press(forDuration: 0.1,
                thenDragTo: origin.withOffset(CGVector(dx: 350, dy: y)))
            let source = app.buttons["route.detail.photoSource"]
            XCTAssertTrue(source.waitForExistence(timeout: 8), "The arrived photo must be selectable")
            XCTAssertTrue(source.label.contains("Synthetic fixture author"))
            print("PHOTO_PHASE photo-selected \(Date().timeIntervalSince(releasedAt))")
            capture(app, "gated-selected-photo")
            source.tap()
            XCTAssertTrue(app.navigationBars["Photo source"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["route.commons.credit"].label.contains("Synthetic fixture author"))
            app.buttons["Done"].tap()
            origin.withOffset(CGVector(dx: 350, dy: y)).press(forDuration: 0.1,
                thenDragTo: origin.withOffset(CGVector(dx: 35, dy: y)))
            XCTAssertTrue(marker.waitForExistence(timeout: 8))
            XCTAssertTrue(selected.label.contains("1."))
            XCTAssertEqual(marker.frame.midX, markerBefore.midX, accuracy: 5)
            XCTAssertEqual(marker.frame.midY, markerBefore.midY, accuracy: 5)
            capture(app, "gated-returned-map")
            app.terminate()
        }
    }

    @MainActor
    func testDetailPagerMapHasInteractiveStopMarkers() {
        let app = launch(extra: ["--card-photo-map-stops"])
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.open.")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let cardSource = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "route.card.photoSource.")).firstMatch
        XCTAssertTrue(cardSource.waitForExistence(timeout: 10))
        let page = app.descendants(matching: .any)["route.media.pageControl"]
        swipeCardToMap(in: app, source: cardSource, page: page)
        XCTAssertTrue(waitForMap(page))
        XCTAssertFalse(app.buttons["route.stop.marker.1"].exists, "Result cards use a static snapshot.")
        capture(app, "Result card · numbered stop snapshot")
        card.tap()
        let source = app.buttons["route.detail.photoSource"]
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        // The source button sits at the bottom of the photo on standard text
        // sizes. Swipe within the pager and verify the actual page transition.
        let pager = app.descendants(matching: .any)["route.detail.photos"].firstMatch
        let left = pager.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5))
        let right = pager.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5))
        right.press(forDuration: 0.1, thenDragTo: left)
        XCTAssertTrue(waitForMap(page))
        let marker = app.buttons["route.stop.marker.1"]
        XCTAssertTrue(marker.waitForExistence(timeout: 8))
        XCTAssertTrue(marker.isHittable)
        marker.tap()
        let selected = app.descendants(matching: .any)["route.stop.selected"].firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
        XCTAssertTrue(selected.label.contains("1."))
        capture(app, "Detail pager · interactive stop map")
        // The map remains alive while swiping to a photo and back.
        left.press(forDuration: 0.1, thenDragTo: right)
        XCTAssertTrue(source.waitForExistence(timeout: 8))
        right.press(forDuration: 0.1, thenDragTo: left)
        XCTAssertTrue(waitForMap(page))
        XCTAssertTrue(marker.waitForExistence(timeout: 8))
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
        XCTAssertTrue(selected.label.contains("1."))
        app.terminate()
    }

    @MainActor
    private func launch(language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core",
            "--trailmind-ui-evidence", "--trailmind-ui-card-photo", "--trailmind-ui-online-planning-allowed",
            "-wanderful.interfaceLanguage", language] + extra
        app.launch()
        return app
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
