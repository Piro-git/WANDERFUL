import Foundation
import Observation
import XCTest
@testable import TrailMind

@MainActor
final class AppLanguageTests: XCTestCase {
    func testSelectionPersistsAcrossControllers() throws {
        let suiteName = "AppLanguageTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = AppLanguageController(defaults: defaults)
        XCTAssertFalse(controller.hasChosenLanguage)

        controller.select(.german)

        XCTAssertEqual(controller.language, .german)
        XCTAssertTrue(controller.hasChosenLanguage)
        XCTAssertEqual(AppLanguageController(defaults: defaults).language, .german)
    }

    func testFirstSelectionNotifiesObserversEvenWhenLanguageMatchesDefault() throws {
        let suiteName = "AppLanguageTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let controller = AppLanguageController(defaults: defaults)
        let changed = expectation(description: "First language choice updates the root")
        withObservationTracking {
            _ = controller.hasChosenLanguage
        } onChange: {
            changed.fulfill()
        }
        controller.select(controller.language)
        wait(for: [changed], timeout: 1)
        XCTAssertTrue(controller.hasChosenLanguage)
        XCTAssertTrue(AppLanguageController(defaults: defaults).hasChosenLanguage)
    }

    func testStoredLanguageWinsOverSystemDefault() throws {
        let suiteName = "AppLanguageTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(AppLanguage.english.rawValue, forKey: AppLanguageController.storageKey)

        XCTAssertEqual(AppLanguageController(defaults: defaults).language, .english)
    }

    func testLanguageCanBeChangedAfterFirstSelection() throws {
        let suiteName = "AppLanguageTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let controller = AppLanguageController(defaults: defaults)

        controller.select(.german)
        controller.select(.english)

        XCTAssertTrue(controller.hasChosenLanguage)
        XCTAssertEqual(controller.language, .english)
        XCTAssertEqual(AppLanguageController(defaults: defaults).language, .english)
    }

    func testHomeIdeasFollowTheSelectedInterfaceLanguage() {
        let german = Dictionary(uniqueKeysWithValues: PlanIdea.standard(language: .german).map { ($0.id, $0.title) })
        XCTAssertEqual(german["loop"], "15-km-Rundweg")
        XCTAssertEqual(german["pointToPoint"], "Streckenwanderung")
        XCTAssertEqual(german["trailRun"], "2 Stunden Trailrun")
        XCTAssertEqual(german["bike"], "Radtour")
        XCTAssertEqual(PlanIdea.standard(language: .english).first?.title, "15 km loop")
    }
}
