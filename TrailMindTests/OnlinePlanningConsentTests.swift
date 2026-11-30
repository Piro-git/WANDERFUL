import Foundation
import XCTest
@testable import TrailMind

@MainActor
final class OnlinePlanningConsentTests: XCTestCase {
    func testConsentIsMissingUntilTheCurrentVersionIsStored() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "OnlinePlanningConsentTests.\(UUID().uuidString)"))
        XCTAssertFalse(OnlinePlanningConsent.isGranted(in: defaults))
        defaults.set(OnlinePlanningConsent.currentVersion, forKey: OnlinePlanningConsent.storageKey)
        XCTAssertTrue(OnlinePlanningConsent.isGranted(in: defaults))
        defaults.set(0, forKey: OnlinePlanningConsent.storageKey)
        XCTAssertFalse(OnlinePlanningConsent.isGranted(in: defaults))
    }

    func testOnlyTheCurrentDisclosureVersionIsAccepted() {
        XCTAssertFalse(OnlinePlanningConsent.isGranted(storedVersion: OnlinePlanningConsent.currentVersion - 1))
        XCTAssertTrue(OnlinePlanningConsent.isGranted(storedVersion: OnlinePlanningConsent.currentVersion))
        XCTAssertFalse(OnlinePlanningConsent.isGranted(storedVersion: OnlinePlanningConsent.currentVersion + 1))
    }

    func testEveryPermissionSurfaceNamesTheRecipientsInBothLanguages() {
        for language in AppLanguage.allCases {
            let copy = OnlinePlanningConsentCopy(language: language)
            let disclosure = ([copy.askBody, copy.settingFooter] + copy.steps.map { $0.service + " " + $0.detail })
                .joined(separator: " ")
            for recipient in ["Google Gemini", "GraphHopper"] {
                XCTAssertTrue(copy.askBody.contains(recipient), "\(language) ask")
                XCTAssertTrue(copy.settingFooter.contains(recipient), "\(language) setting")
                XCTAssertTrue(disclosure.contains(recipient))
            }
            XCTAssertFalse(copy.sharedData.isEmpty)
        }
    }

    func testOnboardingAsksForOnlinePlanningAfterTheTrustStepAndBeforeTheFirstRoute() throws {
        let steps = OnboardingView.steps(includingAccount: false)
        let online = try XCTUnwrap(steps.firstIndex(of: .onlinePlanning))
        XCTAssertEqual(steps[online - 1], .trust)
        XCTAssertEqual(steps[online + 1], .location)
        XCTAssertLessThan(online, try XCTUnwrap(steps.firstIndex(of: .firstRoute)))
        XCTAssertEqual(OnboardingView.Step.onlinePlanning.rawValue, "online-planning")
    }
}
