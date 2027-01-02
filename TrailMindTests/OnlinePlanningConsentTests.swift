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

    func testConsentFromBeforeTheAgeNoticeNeedsAnotherDecision() {
        XCTAssertFalse(OnlinePlanningConsent.isGranted(storedVersion: 1))
        XCTAssertFalse(OnlinePlanningConsent.isGranted(storedVersion: 2))
    }

    func testEveryPermissionSurfaceNamesTheRecipientsInBothLanguages() {
        for language in AppLanguage.allCases {
            let copy = OnlinePlanningConsentCopy(language: language)
            let disclosure = ([copy.askBody, copy.settingFooter] + copy.steps.map { $0.service + " " + $0.detail })
                .joined(separator: " ")
            for recipient in ["Google Gemini", "GraphHopper", "openrouteservice", "HeiGIT", "Geoapify", "Wikimedia"] {
                XCTAssertTrue(copy.askBody.contains(recipient), "\(language) ask")
                XCTAssertTrue(copy.settingFooter.contains(recipient), "\(language) setting")
                XCTAssertTrue(disclosure.contains(recipient))
                XCTAssertTrue(copy.sharedData.contains(recipient))
            }
            XCTAssertTrue(copy.sharedData.contains("Google Gemini"))
            XCTAssertTrue(copy.sharedData.contains("Wikimedia"))
            for place in ["OpenStreetMap", "Wikidata", "Buddy"] { XCTAssertTrue(copy.sharedData.contains(place) && copy.askBody.contains(place), "\(language) \(place)") }
            XCTAssertTrue(copy.permissionScope.contains("Buddy"))
            XCTAssertTrue(copy.askBody.contains(language == .german ? "gerundete Routenpunkte" : "rounded route points"))
            let privateReport = copy.recheckDisclosure(includesPlaceDetails: true)
            let publicReport = copy.recheckDisclosure(includesPlaceDetails: false)
            XCTAssertTrue(privateReport.contains("Google Gemini"))
            XCTAssertFalse(publicReport.contains("Google Gemini"))
            XCTAssertTrue(copy.packingDisclosure.contains("Google Gemini"))
            XCTAssertTrue(copy.packingDisclosure.contains(language == .german ? "Tourart" : "trip style"))
            XCTAssertTrue(copy.packingDisclosure.contains(language == .german ? "Dauer" : "duration"))
            for report in [privateReport, publicReport] {
                XCTAssertTrue(report.contains(language == .german ? "Routenverlauf" : "route path"))
                XCTAssertTrue(report.contains(language == .german ? "Startzeit" : "start time"))
            }
            for phrase in language == .german ? ["Stoppkoordinaten", "Quellenlinks"] : ["stop coordinates", "source links"] {
                XCTAssertTrue(privateReport.contains(phrase))
                XCTAssertFalse(publicReport.contains(phrase))
            }
            XCTAssertTrue(publicReport.contains(language == .german ? "regionale Quellen" : "regional sources"))
            XCTAssertTrue(copy.permissionScope.contains("18"))
            XCTAssertTrue(copy.permissionScope.contains("Profil"))
            XCTAssertTrue(copy.allowAndBuildHint.contains("18"))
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
