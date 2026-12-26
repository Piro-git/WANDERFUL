import Foundation
import XCTest
@testable import TrailMind

@MainActor
final class PublicAppLinksTests: XCTestCase {
    func testMissingAndEmptyValuesRemainUnavailable() {
        XCTAssertEqual(WanderfulPublicLinks.configuration(value: nil), .unavailable)
        XCTAssertEqual(WanderfulPublicLinks.configuration(value: ""), .unavailable)
    }

    func testCanonicalPublicHTTPSURLsAreAccepted() {
        XCTAssertEqual(
            WanderfulPublicLinks.configuration(
                value: "https://wanderful.app/privacy"
            ),
            .configured(URL(string: "https://wanderful.app/privacy")!)
        )
        XCTAssertEqual(
            WanderfulPublicLinks.configuration(
                value: "https://support.wanderful.app/help/"
            ),
            .configured(URL(string: "https://support.wanderful.app/help/")!)
        )
    }

    func testUnsafeMalformedAndPlaceholderValuesFailClosed() {
        let rejected: [Any] = [
            42,
            " https://wanderful.app/privacy",
            "http://wanderful.app/privacy",
            "https://localhost/privacy",
            "https://127.0.0.1/privacy",
            "https://[::1]/privacy",
            "https://user@wanderful.app/privacy",
            "https://wanderful.app:443/privacy",
            "https://wanderful.app/privacy?source=app",
            "https://wanderful.app/privacy#section",
            "https://example.com/privacy",
            "https://support.placeholder.test/help",
            "$(PRODUCTION_PRIVACY_POLICY_URL)",
            "not a URL"
        ]

        for value in rejected {
            XCTAssertEqual(
                WanderfulPublicLinks.configuration(value: value),
                .invalid,
                "Unexpectedly accepted \(value)"
            )
        }
    }

    func testEachConfiguredDestinationResolvesIndependently() {
        let links = WanderfulPublicLinks.resolve(
            infoDictionary: [
                PublicAppLinkKind.privacyPolicy.rawValue:
                    "https://wanderful.app/privacy",
                PublicAppLinkKind.support.rawValue: "",
                PublicAppLinkKind.termsOfUse.rawValue:
                    "https://wanderful.app/terms"
            ]
        )

        XCTAssertEqual(
            links.privacyPolicy.url,
            URL(string: "https://wanderful.app/privacy")
        )
        XCTAssertEqual(links.support, .unavailable)
        XCTAssertEqual(
            links.termsOfUse.url,
            URL(string: "https://wanderful.app/terms")
        )
    }

    func testPrivacyPolicyFollowsTheInterfaceLanguage() {
        let links = WanderfulPublicLinks.resolve(
            infoDictionary: [
                PublicAppLinkKind.privacyPolicy.rawValue:
                    "https://getwanderful.app/datenschutz",
                PublicAppLinkKind.englishPrivacyPolicy.rawValue:
                    "https://getwanderful.app/privacy"
            ]
        )

        XCTAssertEqual(
            links.privacyPolicyURL(for: .german),
            URL(string: "https://getwanderful.app/datenschutz")
        )
        XCTAssertEqual(
            links.privacyPolicyURL(for: .english),
            URL(string: "https://getwanderful.app/privacy")
        )
    }

    func testSupportFollowsTheInterfaceLanguageOnTheBilingualPageOnly() {
        func links(_ url: String) -> WanderfulPublicLinks {
            WanderfulPublicLinks.resolve(infoDictionary: [PublicAppLinkKind.support.rawValue: url])
        }

        let publicURL = "https://getwanderful.app/support"
        XCTAssertEqual(links(publicURL).supportURL(for: .english)?.absoluteString, publicURL)
        XCTAssertEqual(links(publicURL).supportURL(for: .german)?.absoluteString, publicURL + "#de")
        for other in ["https://getwanderful.app/help", "https://wanderful.app/support"] {
            XCTAssertEqual(links(other).supportURL(for: .german)?.absoluteString, other)
        }
        XCTAssertNil(links("").supportURL(for: .german))
        XCTAssertNil(links(publicURL + "#custom").supportURL(for: .german))
    }

    func testPrivacyPolicyFallsBackToTheOnlyValidVersion() {
        let germanOnly = WanderfulPublicLinks.resolve(
            infoDictionary: [
                PublicAppLinkKind.privacyPolicy.rawValue:
                    "https://getwanderful.app/datenschutz",
                PublicAppLinkKind.englishPrivacyPolicy.rawValue: ""
            ]
        )
        let englishOnly = WanderfulPublicLinks.resolve(
            infoDictionary: [
                PublicAppLinkKind.privacyPolicy.rawValue:
                    "http://getwanderful.app/datenschutz",
                PublicAppLinkKind.englishPrivacyPolicy.rawValue:
                    "https://getwanderful.app/privacy"
            ]
        )
        let neither = WanderfulPublicLinks.resolve(infoDictionary: [:])

        XCTAssertEqual(
            germanOnly.privacyPolicyURL(for: .english),
            URL(string: "https://getwanderful.app/datenschutz")
        )
        XCTAssertEqual(englishOnly.privacyPolicy, .invalid)
        XCTAssertEqual(
            englishOnly.privacyPolicyURL(for: .german),
            URL(string: "https://getwanderful.app/privacy")
        )
        XCTAssertNil(neither.privacyPolicyURL(for: .german))
        XCTAssertNil(neither.privacyPolicyURL(for: .english))
    }

    func testInterfaceLocaleMapsToTheAppLanguage() {
        XCTAssertEqual(AppLanguage(interfaceLocale: Locale(identifier: "de")), .german)
        XCTAssertEqual(AppLanguage(interfaceLocale: Locale(identifier: "de_AT")), .german)
        XCTAssertEqual(AppLanguage(interfaceLocale: Locale(identifier: "en")), .english)
        XCTAssertEqual(AppLanguage(interfaceLocale: Locale(identifier: "fr_FR")), .english)
    }
}
