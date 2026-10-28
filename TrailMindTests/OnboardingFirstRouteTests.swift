import XCTest
@testable import TrailMind

@MainActor
final class OnboardingFirstRouteTests: XCTestCase {
    private typealias Draft = OnboardingView.Draft

    func testPreparedWishRestatesTheAnswers() {
        var draft = Draft(
            comfortRange: .init(minimum: 8, maximum: 15, unit: .kilometers),
            requestedExperiences: [.waterfalls, .viewpoints, .huts]
        )
        draft.persona.experience = .beginner
        draft.persona.companions = [.dog, .children]

        XCTAssertEqual(
            OnboardingView.suggestedWish(for: draft, german: true),
            "Leichte Rundwanderung, etwa 8–15 km, mit Hund, mit Kindern, mit Aussicht, Wasserfall und Hütteneinkehr"
        )
        XCTAssertEqual(
            OnboardingView.suggestedWish(for: Draft(), german: false),
            "Scenic loop hike"
        )
    }

    func testFinalPromptAddsTheStartAndNeedsAPlace() {
        XCTAssertEqual(
            OnboardingView.firstRoutePrompt(wish: " Rundwanderung ", start: .nearMe, place: "", german: true),
            "Rundwanderung in meiner Nähe"
        )
        XCTAssertEqual(
            OnboardingView.firstRoutePrompt(wish: "Loop hike", start: .place, place: "Garmisch", german: false),
            "Loop hike from Garmisch"
        )
        XCTAssertNil(OnboardingView.firstRoutePrompt(wish: "Loop hike", start: .place, place: "  ", german: false))
        XCTAssertNil(OnboardingView.firstRoutePrompt(wish: "\n", start: .nearMe, place: "", german: false))
    }

    func testDeniedLocationStartsFromAPlace() {
        XCTAssertEqual(OnboardingView.startChoice(for: .authorized), .nearMe)
        XCTAssertEqual(OnboardingView.startChoice(for: .reducedAccuracy), .nearMe)
        XCTAssertEqual(OnboardingView.startChoice(for: .denied), .place)
        XCTAssertEqual(OnboardingView.startChoice(for: nil), .place)
    }

    func testPersonaRoundTripsAndCleansTheName() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "OnboardingFirstRouteTests"))
        defaults.removePersistentDomain(forName: "OnboardingFirstRouteTests")
        XCTAssertEqual(TrailPersonaStore.load(from: defaults), TrailPersona())

        let persona = TrailPersona(avatarID: "fuchs", displayName: TrailPersona.cleanedName("  Piro\nB "),
                                   goals: [.travel], experience: .regular, companions: [.dog])
        TrailPersonaStore.save(persona, to: defaults)
        XCTAssertEqual(TrailPersonaStore.load(from: defaults), persona)
        XCTAssertEqual(persona.displayName, "Piro B")
        XCTAssertNil(TrailPersona.cleanedName("   "))
        XCTAssertEqual(TrailPersona.cleanedName(String(repeating: "a", count: 50))?.count, 30)
    }

    func testEveryAvatarIsUniqueAndHasArtworkSlot() {
        XCTAssertEqual(TrailAvatar.all.count, 10)
        XCTAssertEqual(Set(TrailAvatar.all.map(\.id)).count, 10)
        XCTAssertEqual(TrailAvatar.all.map(\.assetName), (1...10).map { String(format: "Avatar%02d", $0) })
    }
}

@MainActor
final class CurrentLocationResolutionTests: XCTestCase {
    private final class FixedPlace: CurrentPlaceProviding {
        func currentPlace() async throws -> LocationCandidate {
            LocationCandidate(id: "current", name: "Garmisch", displayName: "Garmisch",
                              coordinate: Coordinate(latitude: 47.49, longitude: 11.09),
                              semanticKind: .settlement, provider: .appleGeocoder)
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
        let resolver = CurrentLocationAwareResolver(base: base, currentPlace: FixedPlace())
        for query in ["me", "Me", "near me", "in meiner Nähe", "mir", "my location", "aktueller Standort"] {
            let result = try await resolver.resolve(context(query))
            guard case let .resolved(candidate) = result else { return XCTFail("\(query) was geocoded") }
            XCTAssertEqual(candidate.name, "Garmisch")
        }
        XCTAssertTrue(base.queries.isEmpty)
    }

    func testRealPlacesAndDestinationsStillGeocode() async throws {
        let base = RecordingResolver()
        let resolver = CurrentLocationAwareResolver(base: base, currentPlace: FixedPlace())
        _ = try await resolver.resolve(context("Montenegro"))
        _ = try await resolver.resolve(context("Mehring"))
        _ = try await resolver.resolve(context("me", field: .endLocationQuery))
        XCTAssertEqual(base.queries, ["Montenegro", "Mehring", "me"])
    }
}
