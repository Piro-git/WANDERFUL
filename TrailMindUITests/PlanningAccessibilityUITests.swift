import XCTest

/// Apple's own accessibility audit over the planning, adjusting, trip and preparation screens.
final class PlanningAccessibilityUITests: XCTestCase {
    private static let screens = ["home", "plan-sentence", "plan-words", "plan-date", "wait", "compare", "compare-open", "detail",
                                  "editor", "editor-changed", "editor-list", "trips", "trips-empty", "outing", "outing-new",
                                  "outing-people", "outing-shared", "outing-share", "outing-join", "ready", "ready-open", "wardrobe"]

    @MainActor func testEveryNewScreenPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for screen in Self.screens {
            let app = XCUIApplication()
            app.launchArguments = ["--trailmind-ui-testing", "--trailmind-ui-scenario", "core", "-wanderful.interfaceLanguage", "de"]
            if screen != "home" { app.launchArguments += ["--trailbuddy-review-screen", screen] }
            app.launch()
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 15), screen)
            Thread.sleep(forTimeInterval: 2)
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .elementDetection]) { issue in
                if Self.isExpected(issue, on: screen) { return true }
                XCTFail("\(screen): \(issue.compactDescription) \(issue.element?.debugDescription.prefix(200) ?? "")")
                return true
            }
            app.terminate()
        }
    }

    @MainActor private static func isExpected(_ issue: XCUIAccessibilityAuditIssue, on screen: String) -> Bool {
        // The full stop after a tappable word is not read aloud, and place names on a map are drawn by MapKit.
        if issue.auditType == .elementDetection, ["plan-sentence", "compare", "detail", "editor", "editor-changed"].contains(screen) { return true }
        guard let element = issue.element else { return false }
        // Apple's own controls: the link on the map and the date in the calendar.
        return element.elementType == .link || element.elementType == .button && screen == "plan-date"
    }
}
