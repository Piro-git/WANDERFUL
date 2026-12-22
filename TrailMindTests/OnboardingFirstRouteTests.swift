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

        let persona = TrailPersona(experience: .regular, companions: [.dog])
        TrailPersonaStore.save(persona, to: defaults)
        XCTAssertEqual(TrailPersonaStore.load(from: defaults), persona)
        TrailPersonaStore.clear(from: defaults)
        XCTAssertEqual(TrailPersonaStore.load(from: defaults), TrailPersona())
        defaults.removePersistentDomain(forName: suite)
    }

    func testPersonaSavedWithRetiredGoalsStillLoadsAndDropsThem() throws {
        let suite = "OnboardingFirstRouteTests.legacyPersona"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let legacy = Data(#"{"goals":["travel","fitness"],"experience":"regular","companions":["dog","future-friend"]}"#.utf8)
        defaults.set(legacy, forKey: TrailPersonaStore.key)

        XCTAssertEqual(
            TrailPersonaStore.load(from: defaults),
            TrailPersona(experience: .regular, companions: [.dog])
        )
        let rewritten = try XCTUnwrap(defaults.data(forKey: TrailPersonaStore.key))
        let stored = try XCTUnwrap(JSONSerialization.jsonObject(with: rewritten) as? [String: Any])
        XCTAssertNil(stored["goals"], "Retired goal answers must not stay on the device.")
        XCTAssertNil(String(data: try JSONEncoder().encode(TrailPersona(experience: .beginner)), encoding: .utf8)?.range(of: "goals"))
        defaults.removePersistentDomain(forName: suite)
    }

    func testDraftSavedWithRetiredGoalsStillDecodes() throws {
        let json = #"{"persona":{"goals":["weekend-tours"],"experience":"beginner","companions":[]}}"#
        let draft = try JSONDecoder().decode(Draft.self, from: Data(json.utf8))
        XCTAssertEqual(draft.persona, TrailPersona(experience: .beginner))
    }

    func testResumedGoalStepContinuesWithTheNextQuestion() {
        XCTAssertFalse(OnboardingView.Step.allCases.map(\.rawValue).contains("goal"))
        XCTAssertEqual(OnboardingProfileBridgeV1.step(from: "goal"), .experience)
        XCTAssertEqual(OnboardingProfileBridgeV1.step(from: "future-step"), .welcome)
    }

    func testPreparedWishFollowsChangedAnswersUntilEdited() {
        // First appearance prepares the wish.
        XCTAssertEqual(OnboardingView.refreshedWish(current: "", prepared: nil, suggested: "Easy loop hike"), "Easy loop hike")
        // Back, a changed answer, and forward again: the untouched wish follows.
        XCTAssertEqual(
            OnboardingView.refreshedWish(current: "Easy loop hike", prepared: "Easy loop hike", suggested: "Easy loop hike, with my dog"),
            "Easy loop hike, with my dog"
        )
        // Unchanged answers keep it as is.
        XCTAssertNil(OnboardingView.refreshedWish(current: "Easy loop hike", prepared: "Easy loop hike", suggested: "Easy loop hike"))
        // An edited wish stays the person's own, including an emptied one.
        XCTAssertNil(OnboardingView.refreshedWish(current: "Loop to the lake", prepared: "Easy loop hike", suggested: "Scenic loop hike"))
        XCTAssertNil(OnboardingView.refreshedWish(current: "", prepared: "Easy loop hike", suggested: "Scenic loop hike"))
    }

    func testFirstRouteLocationNoteSeparatesNotAskedFromOff() {
        XCTAssertNil(OnboardingView.firstRouteLocationNote(for: .authorized, startChoice: .nearMe))
        XCTAssertNil(OnboardingView.firstRouteLocationNote(for: .authorized, startChoice: .place))
        // Skipped before the location question: nothing is off yet.
        for unasked in [RouteLocationAuthorization.notDetermined, nil] {
            XCTAssertNil(OnboardingView.firstRouteLocationNote(for: unasked, startChoice: .place))
            XCTAssertEqual(
                OnboardingView.firstRouteLocationNote(for: unasked, startChoice: .nearMe),
                "Wanderful will ask for location access when you plan."
            )
        }
        for off in [RouteLocationAuthorization.denied, .restricted, .servicesDisabled] {
            XCTAssertEqual(
                OnboardingView.firstRouteLocationNote(for: off, startChoice: .place),
                "Location access is off, so type a place to start."
            )
            XCTAssertEqual(
                OnboardingView.firstRouteLocationNote(for: off, startChoice: .nearMe),
                "Location access is off, so Wanderful will ask where to start."
            )
        }
        XCTAssertEqual(
            OnboardingView.firstRouteLocationNote(for: .reducedAccuracy, startChoice: .place),
            "Precise Location is off, so type a place to start."
        )
    }

    func testFirstRouteLocationNotesHaveGermanTranslations() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        var notes: [String] = []
        for authorization in [RouteLocationAuthorization.notDetermined, .reducedAccuracy, .denied] {
            for choice in [StartChoice.nearMe, .place] {
                if let note = OnboardingView.firstRouteLocationNote(for: authorization, startChoice: choice) {
                    notes.append(note)
                }
            }
        }
        XCTAssertEqual(notes.count, 5)
        for note in notes {
            let translated: String = german.localizedString(forKey: note, value: nil, table: nil)
            XCTAssertNotEqual(translated, note, "Missing German for \(note)")
        }
    }

    private typealias StartChoice = OnboardingView.StartChoice

    func testSignInWithAppleStepStaysHiddenWithoutAccounts() {
        XCTAssertFalse(OnboardingView.steps(includingAccount: false).contains(.account))
        XCTAssertFalse(WanderfulAccountAccess.isEnabled(info: Bundle.main.infoDictionary ?? [:]))
        XCTAssertNil(WanderfulAccountAccess.make())
        XCTAssertEqual(OnboardingView.steps(includingAccount: true).last, .firstRoute)
    }

    func testPersonaCopyHasGermanTranslations() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        let keys = TrailPersona.ExperienceLevel.allCases.flatMap {
            [OnboardingPersonaCopy.title($0), OnboardingPersonaCopy.subtitle($0), OnboardingPersonaCopy.shortLabel($0)]
        }
            + TrailPersona.Companion.allCases.flatMap { [OnboardingPersonaCopy.title($0), OnboardingPersonaCopy.subtitle($0)] }
            + OnboardingView.Draft.RequestedExperience.allCases.flatMap { [$0.title, $0.subtitle] }
            + OnboardingView.pages.flatMap { [$0.eyebrow, $0.title, $0.body] }
            + [
                "Your pace", "Your taste", "First route",
                "Your Trail Profile", "Your Trail Profile is ready", "Ready when you are",
                "Saved on this iPhone to shape your first route.",
                "Tell me where to start — you can tune preferences anytime.",
                "Pick a distance to preview", "Pick a time window",
                "Real paths, honest estimates — you stay the guide outside.",
                "Sign in with one tap, or skip and head straight to your first route.",
                "Your profile stays on this iPhone", "The account stores no routes or answers"
            ]
        for key in keys {
            XCTAssertNotEqual(german.localizedString(forKey: key, value: nil, table: nil), key, "Missing German for \(key)")
        }
    }

    func testOnboardingSwipeResolutionRespectsBoundariesAndVelocity() {
        // Left drag moves forward when allowed, stays put when locked (e.g. consent/pre-alert).
        XCTAssertEqual(
            OnboardingView.resolveSwipe(translationWidth: -80, predictedEndWidth: -100, canSwipeForward: true, canSwipeBack: true),
            .forward
        )
        XCTAssertEqual(
            OnboardingView.resolveSwipe(translationWidth: -80, predictedEndWidth: -180, canSwipeForward: false, canSwipeBack: true),
            .none
        )
        // Quick flicks trigger even with shorter translation.
        XCTAssertEqual(
            OnboardingView.resolveSwipe(translationWidth: -36, predictedEndWidth: -145, canSwipeForward: true, canSwipeBack: true),
            .forward
        )
        // Right drag moves back when allowed, stays put on welcome or location pre-alert.
        XCTAssertEqual(
            OnboardingView.resolveSwipe(translationWidth: 75, predictedEndWidth: 110, canSwipeForward: true, canSwipeBack: true),
            .back
        )
        XCTAssertEqual(
            OnboardingView.resolveSwipe(translationWidth: 95, predictedEndWidth: 160, canSwipeForward: false, canSwipeBack: false),
            .none
        )
        // Small accidental horizontal jitter does not change pages.
        XCTAssertEqual(
            OnboardingView.resolveSwipe(translationWidth: -24, predictedEndWidth: -40, canSwipeForward: true, canSwipeBack: true),
            .none
        )
    }

    func testValidatedSwipeDestinationRespectsConsentAndLocationPreAlertGates() {
        let steps = OnboardingView.steps(includingAccount: false)
        // Welcome -> experience swipes forward freely.
        XCTAssertEqual(
            OnboardingView.validatedSwipeDestination(
                from: 0, to: 1, steps: steps,
                allowsOnlinePlanning: false, locationAuthorization: .notDetermined, didSkipToFirstRoute: false
            ),
            1
        )
        // Swiping forward past undecided online-planning bounces back; swiping back to trust works.
        XCTAssertEqual(
            OnboardingView.validatedSwipeDestination(
                from: 6, to: 7, steps: steps,
                allowsOnlinePlanning: false, locationAuthorization: .notDetermined, didSkipToFirstRoute: false
            ),
            6
        )
        XCTAssertEqual(
            OnboardingView.validatedSwipeDestination(
                from: 6, to: 5, steps: steps,
                allowsOnlinePlanning: false, locationAuthorization: .notDetermined, didSkipToFirstRoute: false
            ),
            5
        )
        // Location pre-alert locks both forward and backward swipes.
        XCTAssertEqual(
            OnboardingView.validatedSwipeDestination(
                from: 7, to: 8, steps: steps,
                allowsOnlinePlanning: true, locationAuthorization: .notDetermined, didSkipToFirstRoute: false
            ),
            7
        )
        XCTAssertEqual(
            OnboardingView.validatedSwipeDestination(
                from: 7, to: 6, steps: steps,
                allowsOnlinePlanning: true, locationAuthorization: .notDetermined, didSkipToFirstRoute: false
            ),
            7
        )
        // After Skip on Welcome, swiping right from firstRoute returns straight to Welcome.
        XCTAssertEqual(
            OnboardingView.validatedSwipeDestination(
                from: 8, to: 7, steps: steps,
                allowsOnlinePlanning: false, locationAuthorization: .notDetermined, didSkipToFirstRoute: true
            ),
            0
        )
    }

    func testLocationPurposeHasGermanTranslation() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        let purpose = german.localizedString(forKey: "NSLocationWhenInUseUsageDescription", value: nil, table: "InfoPlist")
        XCTAssertTrue(purpose.hasPrefix("Wanderful verwendet deinen Standort einmalig"), purpose)
        XCTAssertTrue(purpose.contains("in deiner Nähe"))
        XCTAssertTrue(TrailMindPermissionCopy.locationWhenInUse.contains("near you or from where you are"))
    }

    func testMicrophoneAndSpeechPurposesHaveGermanTranslations() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(
            german.localizedString(forKey: "NSMicrophoneUsageDescription", value: nil, table: "InfoPlist"),
            "Wanderful nutzt das Mikrofon, um deine gesprochene Routenanfrage in Text umzuwandeln."
        )
        XCTAssertEqual(
            german.localizedString(forKey: "NSSpeechRecognitionUsageDescription", value: nil, table: "InfoPlist"),
            "Apple Speech kann aufgenommenes Audio zur Verarbeitung an Apple-Server senden. Wanderful speichert kein Rohaudio und sendet es nicht an das eigene Backend."
        )
        // The German purpose strings translate the shipped English copy, which must stay unchanged.
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(info["NSMicrophoneUsageDescription"] as? String, TrailMindPermissionCopy.microphone)
        XCTAssertEqual(info["NSSpeechRecognitionUsageDescription"] as? String, TrailMindPermissionCopy.speechRecognition)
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
