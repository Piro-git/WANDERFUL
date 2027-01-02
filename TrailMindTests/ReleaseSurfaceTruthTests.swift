import Foundation
import UIKit
import XCTest
@testable import TrailMind

@MainActor
final class ReleaseSurfaceTruthTests: XCTestCase {
    @TaskLocal private static var inSynchronousScope = false

    // Older Swift runtimes can abort inside the implicit MainActor deallocator
    // when an object is released synchronously under a task-local binding.
    // Keep this test synchronous to exercise that path on iOS 26.0–26.2.
    func testPlanningStateCanBeReleasedInsideASynchronousTaskLocalScope() {
        Self.$inSynchronousScope.withValue(true) {
            weak var language: AppLanguageController?
            weak var packing: PreparationStore?
            weak var gate: RouteAccessGate?
            do {
                let controller = AppLanguageController()
                let store = PreparationStore()
                let access = RouteAccessGate.unenforced()
                language = controller
                packing = store
                gate = access
                XCTAssertFalse(access.isEnforced)
            }
            XCTAssertNil(language)
            XCTAssertNil(packing)
            XCTAssertNil(gate)
        }
    }

    func testReleaseCompositionExcludesMockAndDeveloperSurfaces() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let releaseCompositionFiles = [
            "TrailMind/App/TrailMindApp.swift",
            "TrailMind/Views/Home/HomeView.swift",
            "TrailMind/ViewModels/AppModels.swift",
            "TrailMind/Views/Onboarding/OnboardingView.swift",
            "TrailMind/Views/Profile/ProfilePreferencesView.swift",
            "TrailMind/Views/Route/RouteDetailView.swift",
            "TrailMind/Views/AIEdit/RouteEditAIView.swift",
            "TrailMind/Services/TrailServices.swift",
            "TrailMind/Services/VoicePlanningService.swift",
            "TrailMind/Data/MockRoutes.swift"
        ]
        let forbiddenReleaseTerms = [
            "MockRoutes",
            "MockAIPlannerService",
            "MockRoutingService",
            "FakeVoicePlanningService",
            "RouteEditAIView",
            "LIVE ROUTING DEMO",
            "generateHarzDemoRoute",
            "Continue outside",
            "Recent plans",
            "Near you",
            "Edit with AI",
            "Start route",
            "Prefer offline-ready routes",
            "Coming next"
        ]

        for relativePath in releaseCompositionFiles {
            let fileURL = repositoryURL.appendingPathComponent(relativePath)
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            let releaseSource = sourceExcludingDebugBlocks(source)

            for term in forbiddenReleaseTerms {
                XCTAssertFalse(
                    releaseSource.contains(term),
                    "Release source \(relativePath) still contains \(term)."
                )
            }
        }
    }

    func testReleaseTabSetContainsOnlyTruthfulSurfaces() {
        XCTAssertEqual(AppTab.allCases, [.plan, .saved, .profile])
    }

    func testOnboardingEndsOnTheFirstRouteWithoutUnsupportedClaims() {
        // Sign in with Apple stays hidden while accounts are deferred.
        let launchSteps = OnboardingView.steps(includingAccount: false)
        XCTAssertEqual(launchSteps, [
            .welcome, .experience, .distance, .companions, .interests,
            .buddy, .trust, .onlinePlanning, .location, .firstRoute
        ])
        XCTAssertEqual(OnboardingView.steps(includingAccount: true).count, launchSteps.count + 1)
        XCTAssertEqual(OnboardingView.pages.map(\.step), OnboardingView.Step.allCases)
        XCTAssertEqual(OnboardingView.pages.first?.title, "Say what you feel like. We’ll find the way.")

        let copy = OnboardingView.pages
            .flatMap { [$0.title, $0.body] }
            .joined(separator: " ")
        let trustPage = OnboardingView.pages.first { $0.step == .trust }
        XCTAssertTrue(trustPage?.body.contains("AI-assisted planning with routed geometry and estimated stats") == true)
        XCTAssertTrue(trustPage?.body.contains("Review the route and current conditions before starting.") == true)
        XCTAssertTrue(copy.localizedCaseInsensitiveContains("routed option"))
        XCTAssertTrue(OnboardingView.pages.first?.body.localizedCaseInsensitiveContains(
            "distance, estimated time and elevation gain"
        ) == true)
        XCTAssertTrue(copy.localizedCaseInsensitiveContains("requested preferences"))
        XCTAssertTrue(copy.localizedCaseInsensitiveContains("optional"))
        let personaCopy = TrailPersona.ExperienceLevel.allCases.flatMap { [OnboardingPersonaCopy.title($0), OnboardingPersonaCopy.subtitle($0)] }
            + TrailPersona.Companion.allCases.flatMap { [OnboardingPersonaCopy.title($0), OnboardingPersonaCopy.subtitle($0)] }
        for text in [copy] + personaCopy {
            for forbidden in ["guaranteed safe", "offline maps", "sync", "free route", "water and shade", "best trails", "background tracking"] {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(forbidden), "\(forbidden) in \(text)")
            }
        }
    }

    func testOnboardingIllustrationsUseCatalogArtwork() {
        for step in OnboardingView.Step.allCases {
            XCTAssertNotNil(UIImage(named: step.illustrationAssetName), step.rawValue)
        }
    }

    func testV1OnboardingDoesNotConfigureOrPresentSuperwallBeforeProductValue() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appSource = try String(
            contentsOf: repositoryURL.appendingPathComponent("TrailMind/App/TrailMindApp.swift"),
            encoding: .utf8
        )
        let hostSource = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "TrailMind/Views/Onboarding/SuperwallOnboardingHost.swift"
            ),
            encoding: .utf8
        )

        XCTAssertFalse(appSource.contains("SuperwallOnboardingClient()"))
        XCTAssertFalse(hostSource.contains("presentOnboarding("))
        XCTAssertFalse(hostSource.contains("setPreferencesHandler("))
        XCTAssertTrue(hostSource.contains("startNativeOnboarding()"))
    }

    func testTrackedRemoteAndResearchFlagsRemainDisabled() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sharedConfiguration = try String(
            contentsOf: repositoryURL.appendingPathComponent("Configuration/Shared.xcconfig"),
            encoding: .utf8
        )

        for setting in [
            "SUPABASE_ONBOARDING_SYNC_ENABLED = false",
            "RESEARCH_GUIDED_PLANNING_ENABLED = false",
            "OUTDOOR_EVIDENCE_ENABLED = false",
            "ROUTE_WEATHER_ENABLED = false",
            "ROUTABLE_HIGHLIGHT_ACCESS_ENABLED = false",
            "REMOTE_INTENT_ENABLED = false",
            "DIRECT_GRAPHHOPPER_ENABLED = false",
            "INSECURE_LOCAL_BACKEND_AUTH_ENABLED = false",
            "IN_MEMORY_APP_ATTEST_ENABLED = false",
            "SUPERWALL_ENABLED = false",
            "MONETIZATION_ENABLED = false",
            "WANDERFUL_ACCOUNT_ENABLED = false",
            "WANDERFUL_APPLE_SIGN_IN_ENABLED = false"
        ] {
            XCTAssertTrue(sharedConfiguration.contains(setting), "Missing disabled setting: \(setting)")
        }
    }

    func testWeatherCardUsesValidatedReleaseGateAndTrackedPlistFlag() throws {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let view = try String(contentsOf: repository.appendingPathComponent("TrailMind/Views/Route/RouteDetailView.swift"), encoding: .utf8)
        // The weather tile and its forecast sheet are both behind the validated release gate.
        XCTAssertTrue(view.contains("showsWeather: TrailMindBackendConfiguration.routeWeatherEnabled(),"))
        XCTAssertTrue(view.contains("if TrailMindBackendConfiguration.routeWeatherEnabled() {\n                    RouteWeatherCard(route: route, start: $tripStart"))
        // The screen before the start asks for the forecast behind the same gate.
        let ready = try String(contentsOf: repository.appendingPathComponent("TrailMind/Views/Preparation/ReadyView.swift"), encoding: .utf8)
        XCTAssertTrue(ready.contains("showsWeather: Bool = TrailMindBackendConfiguration.routeWeatherEnabled(),"))
        XCTAssertTrue(ready.contains("private var requests: [ReadyWeather.Request?] {\n        guard showsWeather, !isSpread else { return [nil] }"))
        let security = try String(contentsOf: repository.appendingPathComponent("TrailMind/Services/AppAttestService.swift"), encoding: .utf8)
        // WeatherKit runs on the device: the gate is the signed flag alone.
        XCTAssertTrue(security.contains("configuration(bundle: bundle)?.routeWeatherAvailable == true"))
        let plist = try String(contentsOf: repository.appendingPathComponent("Configuration/TrailMind-Info.plist"), encoding: .utf8)
        XCTAssertTrue(plist.contains("<key>ROUTE_WEATHER_ENABLED</key>\n\t<string>$(ROUTE_WEATHER_ENABLED)</string>"))
        let development = try String(contentsOf: repository.appendingPathComponent("Configuration/Development.xcconfig"), encoding: .utf8)
        XCTAssertTrue(development.contains("ROUTE_WEATHER_ENABLED = false"))
        let entitlementData = try Data(contentsOf: repository.appendingPathComponent("TrailMind/TrailMindRelease.entitlements"))
        let entitlements = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: entitlementData, format: nil) as? [String: Any]
        )
        XCTAssertEqual(entitlements["com.apple.developer.applesignin"] as? [String], ["Default"])
        XCTAssertEqual(entitlements["com.apple.developer.weatherkit"] as? Bool, true)
        XCTAssertEqual(entitlements["com.apple.developer.devicecheck.appattest-environment"] as? String, "production")
        // While weather is off, About does not describe the WeatherKit request.
        XCTAssertFalse(TrailMindBackendConfiguration.routeWeatherEnabled())
        XCTAssertFalse(TrailMindAboutContent.dataFlowItems.contains { $0.id == TrailMindAboutContent.routeWeatherDataFlowID })
        XCTAssertTrue(TrailMindAboutContent.allDataFlowItems.contains { $0.id == TrailMindAboutContent.routeWeatherDataFlowID })
    }

    func testShippingIdentityUsesWanderfulPublicNameAndCurrentVersion() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let productionConfiguration = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "Configuration/Production.xcconfig"
            ),
            encoding: .utf8
        )
        let project = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "TrailMind.xcodeproj/project.pbxproj"
            ),
            encoding: .utf8
        )
        let contractData = try Data(
            contentsOf: repositoryURL.appendingPathComponent(
                "scripts/release-contract.json"
            )
        )
        let contract = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: contractData) as? [String: Any]
        )
        let product = try XCTUnwrap(contract["product"] as? [String: Any])

        XCTAssertTrue(productionConfiguration.contains("TRAILMIND_DISPLAY_NAME = Wanderful"))
        XCTAssertFalse(productionConfiguration.contains("TRAILMIND_DISPLAY_NAME = TrailMind"))
        XCTAssertEqual(product["display_name"] as? String, "Wanderful")
        let bundleID = try XCTUnwrap(product["bundle_identifier"] as? String)
        XCTAssertEqual(bundleID, "app.getwanderful.ios")
        XCTAssertTrue(productionConfiguration.components(separatedBy: "\n").contains(
            "TRAILMIND_PRODUCT_BUNDLE_IDENTIFIER = \(bundleID)"
        ))
        let backendExample = try String(
            contentsOf: repositoryURL.appendingPathComponent("backend/config.example.env"),
            encoding: .utf8
        )
        XCTAssertTrue(backendExample.components(separatedBy: "\n").contains("APP_ATTEST_BUNDLE_ID=\(bundleID)"))
        XCTAssertEqual(product["marketing_version"] as? String, "1.0")
        XCTAssertEqual(product["build_number"] as? String, "1")
        XCTAssertTrue(project.contains("MARKETING_VERSION = 1.0;"))
        XCTAssertTrue(project.contains("CURRENT_PROJECT_VERSION = 1;"))
    }

    func testReleaseUsesAdaptiveAppearanceAndApprovedPublicLinks() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appSource = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "TrailMind/App/TrailMindApp.swift"
            ),
            encoding: .utf8
        )
        let sharedConfiguration = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "Configuration/Shared.xcconfig"
            ),
            encoding: .utf8
        )

        let contractData = try Data(
            contentsOf: repositoryURL.appendingPathComponent("scripts/release-contract.json")
        )
        let contract = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: contractData) as? [String: Any]
        )
        let publicLinks = try XCTUnwrap(contract["public_link_configuration"] as? [String: String])
        let settings = Set(sharedConfiguration.components(separatedBy: .newlines))

        XCTAssertFalse(appSource.contains(".preferredColorScheme(.light)"))
        for emptySetting in [
            "LOCAL_PRIVACY_POLICY_URL =",
            "LOCAL_PRIVACY_POLICY_EN_URL =",
            "LOCAL_SUPPORT_URL =",
            "LOCAL_TERMS_OF_USE_URL =",
            "LOCAL_PREMIUM_WEEKLY_PRODUCT_ID =",
            "LOCAL_PREMIUM_ANNUAL_PRODUCT_ID =",
            "STAGING_PRIVACY_POLICY_URL =",
            "STAGING_PRIVACY_POLICY_EN_URL =",
            "STAGING_SUPPORT_URL =",
            "STAGING_TERMS_OF_USE_URL =",
            "STAGING_PREMIUM_WEEKLY_PRODUCT_ID =",
            "STAGING_PREMIUM_ANNUAL_PRODUCT_ID =",
            "PRODUCTION_PREMIUM_WEEKLY_PRODUCT_ID =",
            "PRODUCTION_PREMIUM_ANNUAL_PRODUCT_ID ="
        ] {
            XCTAssertTrue(
                settings.contains(emptySetting),
                "Missing empty-by-default public-link setting: \(emptySetting)"
            )
        }
        XCTAssertEqual(publicLinks, [
            "WANDERFUL_PRIVACY_POLICY_URL": "https://getwanderful.app/datenschutz",
            "WANDERFUL_PRIVACY_POLICY_EN_URL": "https://getwanderful.app/privacy",
            "WANDERFUL_SUPPORT_URL": "https://getwanderful.app/support",
            "WANDERFUL_TERMS_OF_USE_URL":
                "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
        ])
        XCTAssertEqual(
            Set(publicLinks.keys),
            Set(PublicAppLinkKind.allCases.map(\.rawValue))
        )
        for kind in PublicAppLinkKind.allCases {
            let value = try XCTUnwrap(publicLinks[kind.rawValue])
            let url = try XCTUnwrap(URL(string: value))
            let setting = kind.rawValue.replacingOccurrences(of: "WANDERFUL_", with: "PRODUCTION_")
            let escapedValue = value.replacingOccurrences(of: "https://", with: "https:/$()/")
            XCTAssertTrue(
                settings.contains("\(setting) = \(escapedValue)"),
                "Missing reviewed public-link setting: \(setting)"
            )
            XCTAssertEqual(WanderfulPublicLinks.configuration(value: value), .configured(url))
        }
    }

    func testPublicLinkXCConfigDocumentsEscapedHTTPSWithoutDestinations() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let localExample = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "Configuration/Local.xcconfig.example"
            ),
            encoding: .utf8
        )
        let sharedConfiguration = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "Configuration/Shared.xcconfig"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(localExample.contains("https:/$()/…"))
        XCTAssertTrue(sharedConfiguration.contains("https:/$()/…"))
        XCTAssertFalse(localExample.contains("LOCAL_PRIVACY_POLICY_URL = https:"))
        XCTAssertFalse(localExample.contains("LOCAL_PRIVACY_POLICY_EN_URL = https:"))
        XCTAssertFalse(localExample.contains("LOCAL_SUPPORT_URL = https:"))
        XCTAssertFalse(localExample.contains("LOCAL_TERMS_OF_USE_URL = https:"))
    }

    func testProductionPremiumFoundationIsDisabledAndTestCatalogIsDebugOnly() async throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sharedConfiguration = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "Configuration/Shared.xcconfig"
            ),
            encoding: .utf8
        )
        let premiumSource = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "TrailMind/Services/PremiumAccess.swift"
            ),
            encoding: .utf8
        )
        let releasePremiumSource = sourceExcludingDebugBlocks(
            premiumSource.replacingOccurrences(
                of: "#if DEBUG && targetEnvironment(simulator)",
                with: "#if DEBUG"
            )
        )

        XCTAssertTrue(sharedConfiguration.contains("MONETIZATION_ENABLED = false"))
        XCTAssertFalse(releasePremiumSource.contains("test.app.wanderful.premium"))
        XCTAssertFalse(releasePremiumSource.contains("local.storekit.test"))

        let store = PremiumAccessFactory.makeProduction(appConfiguration: nil)
        await store.start()
        XCTAssertEqual(store.accessState, .disabled)
        XCTAssertFalse(store.isAvailable)
        XCTAssertTrue(store.products.isEmpty)
    }

    /// One button opens the chosen route, and it says everything that sets the route apart.
    func testRouteSuggestionsExposeOneCompleteOuterAccessibilityAction() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "TrailMind/Views/Planning/Compare/RouteSuggestionsView.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("RouteComparisonAccessibilitySummary("))
        XCTAssertTrue(source.contains("+ summary.label)"))
        XCTAssertTrue(source.contains(".accessibilityHint(summary.hint)"))
        XCTAssertEqual(source.components(separatedBy: "\"route.open.").count, 2)
        XCTAssertFalse(source.contains(".accessibilityLabel(\"Open "))
    }

    func testNativePrivacyAndHelpDestinationsRemainAvailableWithoutWebLinks() {
        XCTAssertFalse(TrailMindAboutContent.dataFlowItems.isEmpty)
        XCTAssertFalse(TrailMindAboutContent.privacyControlItems.isEmpty)
        XCTAssertFalse(TrailMindAboutContent.helpItems.isEmpty)
        XCTAssertFalse(TrailMindAboutContent.planningBoundaryItems.isEmpty)
    }

    func testOnboardingMovesAccessibilityFocusToEveryNewHeading() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "TrailMind/Views/Onboarding/OnboardingComponents.swift"
            ),
            encoding: .utf8
        )

        XCTAssertGreaterThanOrEqual(
            source.components(separatedBy: "@AccessibilityFocusState").count - 1,
            2
        )
        XCTAssertGreaterThanOrEqual(
            source.components(separatedBy: ".accessibilityFocused($isHeadingFocused)").count - 1,
            2
        )
        XCTAssertGreaterThanOrEqual(
            source.components(separatedBy: ".task(id: page.step)").count - 1,
            2
        )
    }

    func testOnboardingHonorsReduceMotionWithoutAnimatedPageChanges() throws {
        let repositoryURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: repositoryURL.appendingPathComponent(
                "TrailMind/Views/Onboarding/OnboardingView.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("@Environment(\\.accessibilityReduceMotion) private var reduceMotion"))
        XCTAssertTrue(source.contains(".animation(reduceMotion ? nil : .snappy, value: selectedPage)"))
        XCTAssertTrue(source.contains("guard !reduceMotion else { return .opacity }"))
        // Every page change goes through move(to:), which animates only without Reduce Motion.
        XCTAssertGreaterThanOrEqual(
            source.components(separatedBy: "withAnimation(reduceMotion ? nil : .snappy)").count - 1,
            1
        )
        XCTAssertFalse(source.contains("withAnimation(.snappy)"))
    }

    func testOnboardingDistanceChoicesAdaptToActivity() {
        XCTAssertEqual(OnboardingView.distanceOptions(for: .hiking), [5, 10, 15, 20])
        XCTAssertEqual(OnboardingView.distanceOptions(for: .trailRunning), [5, 8, 12, 18])
        XCTAssertEqual(OnboardingView.distanceOptions(for: .biking), [15, 25, 40, 60])
    }

    func testUnverifiedAndLegacyRoutesDoNotExposeProductionActions() {
        let demoPresentation = RouteDetailPresentation(route: MockRoutes.luneburgLoop)
        let legacyPresentation = RouteDetailPresentation(route: TestRouteFixtures.legacyRoute)

        XCTAssertFalse(demoPresentation.allowsProductionActions)
        XCTAssertEqual(demoPresentation.verificationTitle, "Demo route")
        XCTAssertFalse(legacyPresentation.allowsProductionActions)
        XCTAssertEqual(legacyPresentation.verificationTitle, "Unverified saved route")
        XCTAssertNotNil(legacyPresentation.verificationMessage)
    }

    func testVerifiedRouteExposesProductionActions() {
        let presentation = RouteDetailPresentation(route: TestRouteFixtures.luneburgLoop)

        XCTAssertTrue(presentation.allowsProductionActions)
        XCTAssertNil(presentation.verificationTitle)
        XCTAssertNil(presentation.verificationMessage)
    }

    func testRequestedDifficultyIsPresentedAsARequest() {
        let metadata = RoutePlanningMetadata(
            routeType: .loop,
            activityType: .hiking,
            targetDistanceKm: 12,
            targetDurationMinutes: nil,
            difficulty: .easy,
            desiredFeatures: [],
            avoidFeatures: []
        )
        let route = TestRouteFixtures.luneburgLoop.withPlanningMetadata(metadata)
        let presentation = RouteDetailPresentation(route: route)

        XCTAssertEqual(presentation.requestedDifficultyLabel, "Requested: Easy")
        XCTAssertNotEqual(presentation.requestedDifficultyLabel, "Easy")
    }

    private func sourceExcludingDebugBlocks(_ source: String) -> String {
        var debugDepth = 0
        var releaseLines: [Substring] = []

        for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let directive = String(line).trimmingCharacters(in: .whitespaces)
            if directive == "#if DEBUG" {
                debugDepth += 1
                continue
            }
            if debugDepth > 0, directive.hasPrefix("#if ") {
                debugDepth += 1
                continue
            }
            if debugDepth > 0, directive == "#endif" {
                debugDepth -= 1
                continue
            }
            if debugDepth == 0 {
                releaseLines.append(line)
            }
        }

        return releaseLines.joined(separator: "\n")
    }
}
