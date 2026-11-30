import XCTest
@testable import TrailMind

@MainActor
final class OnboardingFirstRouteTests: XCTestCase {
    private typealias Draft = OnboardingView.Draft

    func testPreparedWishRestatesOnlyTheAnswers() {
        var draft = Draft(
            comfortRange: .init(minimum: 10, maximum: 15, unit: .kilometers),
            requestedExperiences: [.waterfalls, .viewpoints, .huts]
        )
        draft.persona.experience = .beginner
        draft.persona.companions = [.dog, .children]

        XCTAssertEqual(
            OnboardingView.suggestedWish(for: draft, language: .german),
            "Leichte Rundwanderung, etwa 10–15 km, mit Hund, mit Kindern, mit Aussicht, Wasserfall und Hütteneinkehr"
        )
        XCTAssertEqual(
            OnboardingView.suggestedWish(for: draft, language: .english),
            "Easy loop hike, about 10–15 km, with my dog, with kids, with views, a waterfall and a hut stop"
        )
        XCTAssertEqual(OnboardingView.suggestedWish(for: Draft(), language: .english), "Scenic loop hike")
        XCTAssertEqual(
            OnboardingView.suggestedWish(
                for: Draft(comfortRange: .init(minimum: 2, maximum: 4, unit: .hours)),
                language: .german
            ),
            "Schöne Rundwanderung, etwa 2–4 Stunden"
        )
    }

    func testStartPlaceGoesBeforeRequestedFeatures() {
        XCTAssertEqual(
            OnboardingFirstRoute.prompt(
                wish: "Leichte Rundwanderung, etwa 10–15 km, mit Hund, mit Aussicht",
                startName: "Wernigerode",
                language: .german
            ),
            "Leichte Rundwanderung, etwa 10–15 km ab Wernigerode, mit Hund, mit Aussicht"
        )
        XCTAssertEqual(
            OnboardingFirstRoute.prompt(wish: "Scenic loop hike with views", startName: "Innsbruck", language: .english),
            "Scenic loop hike from Innsbruck with views"
        )
        XCTAssertEqual(
            OnboardingFirstRoute.prompt(wish: "Scenic loop hike", startName: "Innsbruck", language: .english),
            "Scenic loop hike from Innsbruck"
        )
    }

    func testFirstRouteNeedsAWishAndATypedPlace() throws {
        XCTAssertNil(OnboardingFirstRoute(wish: " \n", start: .nearMe, language: .english))
        XCTAssertNil(OnboardingFirstRoute(wish: "Loop hike", start: .place("  "), language: .english))
        let nearMe = try XCTUnwrap(OnboardingFirstRoute(wish: " Loop hike ", start: .nearMe, language: .english))
        XCTAssertEqual(nearMe.wish, "Loop hike")
        XCTAssertEqual(nearMe.start, .nearMe)
        let place = try XCTUnwrap(OnboardingFirstRoute(wish: "Loop hike", start: .place(" Lienz "), language: .english))
        XCTAssertEqual(place.start, .place("Lienz"))
        XCTAssertEqual(place.prompt(startName: "Lienz"), "Loop hike from Lienz")
    }

    func testNearMeNeedsPreciseLocation() {
        XCTAssertEqual(OnboardingView.startChoice(for: .authorized), .nearMe)
        for authorization in [RouteLocationAuthorization.reducedAccuracy, .denied, .restricted, .servicesDisabled, .notDetermined] {
            XCTAssertEqual(OnboardingView.startChoice(for: authorization), .place, "\(authorization)")
        }
        XCTAssertEqual(OnboardingView.startChoice(for: nil), .place)
    }

    func testPersonaStaysOnDeviceAndClears() throws {
        let suite = "OnboardingFirstRouteTests.persona"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        XCTAssertEqual(TrailPersonaStore.load(from: defaults), TrailPersona())

        let persona = TrailPersona(goals: [.travel], experience: .regular, companions: [.dog])
        TrailPersonaStore.save(persona, to: defaults)
        XCTAssertEqual(TrailPersonaStore.load(from: defaults), persona)
        TrailPersonaStore.clear(from: defaults)
        XCTAssertEqual(TrailPersonaStore.load(from: defaults), TrailPersona())
        defaults.removePersistentDomain(forName: suite)
    }

    func testSignInWithAppleStepStaysHiddenWithoutAccounts() {
        XCTAssertFalse(OnboardingView.steps(includingAccount: false).contains(.account))
        XCTAssertFalse(WanderfulAccountAccess.isEnabled(info: Bundle.main.infoDictionary ?? [:]))
        XCTAssertNil(WanderfulAccountAccess.make())
        XCTAssertEqual(OnboardingView.steps(includingAccount: true).last, .firstRoute)
    }

    func testPersonaCopyHasGermanTranslations() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        let keys = TrailPersona.Goal.allCases.flatMap { [OnboardingPersonaCopy.title($0), OnboardingPersonaCopy.subtitle($0)] }
            + TrailPersona.ExperienceLevel.allCases.flatMap { [OnboardingPersonaCopy.title($0), OnboardingPersonaCopy.subtitle($0)] }
            + TrailPersona.Companion.allCases.flatMap { [OnboardingPersonaCopy.title($0), OnboardingPersonaCopy.subtitle($0)] }
            + OnboardingView.pages.flatMap { [$0.eyebrow, $0.title, $0.body] }
        for key in keys {
            XCTAssertNotEqual(german.localizedString(forKey: key, value: nil, table: nil), key, "Missing German for \(key)")
        }
    }

    func testLocationPurposeHasGermanTranslation() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        let purpose = german.localizedString(forKey: "NSLocationWhenInUseUsageDescription", value: nil, table: "InfoPlist")
        XCTAssertTrue(purpose.hasPrefix("Wanderful verwendet deinen Standort einmalig"), purpose)
        XCTAssertTrue(purpose.contains("in deiner Nähe"))
        XCTAssertTrue(TrailMindPermissionCopy.locationWhenInUse.contains("near you or from where you are"))
    }
}

@MainActor
final class CurrentLocationResolutionTests: XCTestCase {
    private final class FixedStart: CurrentLocationProviding {
        var calls = 0
        var error: CurrentLocationError?
        func currentStart() async throws -> LocationCandidate {
            calls += 1
            if let error { throw error }
            return LocationCandidate(
                id: "device:47.49,11.09", name: "Garmisch-Partenkirchen", displayName: "Garmisch-Partenkirchen",
                coordinate: Coordinate(latitude: 47.49, longitude: 11.09),
                semanticKind: .settlement, provider: .deviceLocation
            )
        }
    }

    private final class RecordingResolver: LocationResolving {
        var queries: [String] = []
        func resolve(_ context: LocationQueryContext) async throws -> LocationResolution {
            queries.append(context.originalQuery)
            return .noResults(query: context.originalQuery)
        }
    }

    private func context(_ query: String, field: IntentMissingField = .startLocationQuery) -> LocationQueryContext {
        LocationQueryContext(originalQuery: query, originalPrompt: "Loop hike near me",
                             routeType: .loop, activityType: .hiking, requestedField: field)
    }

    func testSelfReferencesStartFromTheDeviceInsteadOfGeocoding() async throws {
        let base = RecordingResolver()
        let start = FixedStart()
        let resolver = CurrentLocationAwareResolver(base: base, makeCurrentLocation: { start })
        for query in ["me", "Me", "near me", "in meiner Nähe", "mir", "my location", "aktueller Standort"] {
            let result = try await resolver.resolve(context(query))
            guard case let .resolved(candidate) = result else { return XCTFail("\(query) was geocoded") }
            XCTAssertEqual(candidate.provider, .deviceLocation)
        }
        XCTAssertTrue(base.queries.isEmpty)
        XCTAssertEqual(start.calls, 7)
    }

    func testRealPlacesAndDestinationsStillGeocode() async throws {
        let base = RecordingResolver()
        let start = FixedStart()
        let resolver = CurrentLocationAwareResolver(base: base, makeCurrentLocation: { start })
        _ = try await resolver.resolve(context("Montenegro"))
        _ = try await resolver.resolve(context("Mehring"))
        _ = try await resolver.resolve(context("me", field: .endLocationQuery))
        XCTAssertEqual(base.queries, ["Montenegro", "Mehring", "me"])
        XCTAssertEqual(start.calls, 0)
    }

    func testWithoutLocationThePlannerAsksForAStart() async throws {
        let start = FixedStart()
        start.error = .permissionDenied
        let resolver = CurrentLocationAwareResolver(base: RecordingResolver(), makeCurrentLocation: { start })
        let result = try await resolver.resolve(context("near me"))
        guard case let .needsClarification(clarification) = result else { return XCTFail("Expected a start question") }
        XCTAssertTrue(clarification.allowsFreeText)
        XCTAssertTrue(clarification.candidates.isEmpty)
        XCTAssertEqual(clarification.germanQuestion, "Wo soll die Route starten?")
    }
}
