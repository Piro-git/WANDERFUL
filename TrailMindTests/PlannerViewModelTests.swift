import CoreLocation
import XCTest
@testable import TrailMind

@MainActor
private struct FixedIntentParsingProvider: IntentParsingProvider, IntentParsingDebugProviding {
    nonisolated let parserSource: IntentParserSource
    let intent: AdventureIntent
    let debugInfo: IntentParserDebugInfo?

    init(intent: AdventureIntent, debugInfo: IntentParserDebugInfo? = nil) {
        parserSource = intent.parserSource
        self.intent = intent
        self.debugInfo = debugInfo
    }

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent { intent }
    func intentParserDebugInfo() async -> IntentParserDebugInfo? { debugInfo }
}

#if DEBUG
private struct UnavailableIntentParsingProvider: IntentParsingProvider {
    let parserSource: IntentParserSource = .remoteAI

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        throw RemoteAIIntentParsingProvider.ProviderError.notConfigured
    }
}
#endif

private struct SlowIntentParsingProvider: IntentParsingProvider {
    let parserSource: IntentParserSource
    let intent: AdventureIntent
    let delay: Duration

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        try await Task.sleep(for: delay)
        return intent
    }
}

@MainActor
private final class ControlledIntentParsingProvider: IntentParsingProvider {
    nonisolated let parserSource: IntentParserSource = .localRuleBased
    private(set) var prompts: [String] = []
    private(set) var completedRequestIDs: Set<Int> = []
    private var continuations: [Int: CheckedContinuation<AdventureIntent, Error>] = [:]

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        let requestID = prompts.count
        prompts.append(rawPrompt)
        let intent = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<AdventureIntent, Error>) in
            continuations[requestID] = continuation
        }
        completedRequestIDs.insert(requestID)
        return intent
    }

    func succeed(requestID: Int, with intent: AdventureIntent) {
        continuations.removeValue(forKey: requestID)?.resume(returning: intent)
    }
}

@MainActor
private final class HangingDebugIntentParsingProvider: IntentParsingProvider, IntentParsingDebugProviding {
    nonisolated let parserSource: IntentParserSource
    let intent: AdventureIntent
    private(set) var debugRequestCount = 0
    private var debugContinuation: CheckedContinuation<IntentParserDebugInfo?, Never>?

    init(intent: AdventureIntent) {
        parserSource = intent.parserSource
        self.intent = intent
    }

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent { intent }

    func intentParserDebugInfo() async -> IntentParserDebugInfo? {
        debugRequestCount += 1
        return await withCheckedContinuation { continuation in
            debugContinuation = continuation
        }
    }

    func finishDebugInfo(_ debugInfo: IntentParserDebugInfo? = nil) {
        debugContinuation?.resume(returning: debugInfo)
        debugContinuation = nil
    }
}

@MainActor
private final class StubGeocodingService: GeocodingService {
    struct Request {
        let query: String
        let preferredCoordinate: Coordinate?
    }

    private var outcomes: [String: [Result<Coordinate, GeocodingServiceError>]]
    private(set) var requests: [Request] = []

    init(coordinates: [String: Coordinate]) {
        outcomes = coordinates.mapValues { [.success($0)] }
    }

    init(outcomes: [String: [Result<Coordinate, GeocodingServiceError>]]) {
        self.outcomes = outcomes
    }

    func geocodeLocation(_ query: String, near preferredCoordinate: Coordinate?) async throws -> Coordinate {
        requests.append(Request(query: query, preferredCoordinate: preferredCoordinate))
        guard var queryOutcomes = outcomes[query], !queryOutcomes.isEmpty else {
            throw GeocodingServiceError.noResults(query: query)
        }
        let outcome = queryOutcomes.removeFirst()
        outcomes[query] = queryOutcomes
        return try outcome.get()
    }
}

@MainActor
private final class ControlledGeocodingService: GeocodingService {
    struct Request {
        let query: String
        let preferredCoordinate: Coordinate?
    }

    private(set) var requests: [Request] = []
    private(set) var completedRequestIDs: Set<Int> = []
    private var continuations: [Int: CheckedContinuation<Coordinate, Error>] = [:]

    func geocodeLocation(_ query: String, near preferredCoordinate: Coordinate?) async throws -> Coordinate {
        let requestID = requests.count
        requests.append(Request(query: query, preferredCoordinate: preferredCoordinate))
        let coordinate = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Coordinate, Error>) in
            continuations[requestID] = continuation
        }
        completedRequestIDs.insert(requestID)
        return coordinate
    }

    func succeed(requestID: Int, with coordinate: Coordinate) {
        continuations.removeValue(forKey: requestID)?.resume(returning: coordinate)
    }
}

@MainActor
private final class PolicyLocationResolver: LocationResolving {
    private let candidatesByQuery: [String: [LocationCandidate]]
    private(set) var contexts: [LocationQueryContext] = []

    init(candidatesByQuery: [String: [LocationCandidate]]) {
        self.candidatesByQuery = candidatesByQuery
    }

    func resolve(_ context: LocationQueryContext) async throws -> LocationResolution {
        contexts.append(context)
        return LocationResolutionPolicy.resolve(
            context: context,
            candidates: candidatesByQuery[context.originalQuery] ?? []
        )
    }
}

@MainActor
private final class StubRoutingCoordinator: RoutingCoordinating {
    private var results: [Result<RoutingResult, Error>]
    private(set) var intents: [RouteIntent] = []

    init(results: [Result<RoutingResult, Error>]) {
        self.results = results
    }

    convenience init(routes: [TrailRoute], notice: String? = nil) {
        self.init(
            results: [
                .success(
                    RoutingResult(
                        suggestions: RouteSuggestionNormalizer.suggestions(from: routes),
                        notice: notice
                    )
                )
            ]
        )
    }

    convenience init(route: TrailRoute) {
        self.init(routes: [route])
    }

    func routeSuggestions(for intent: RouteIntent) async throws -> RoutingResult {
        intents.append(intent)
        guard !results.isEmpty else { throw GraphHopperError.noRouteFound }
        return try results.removeFirst().get()
    }
}

@MainActor
private final class ControlledRoutingCoordinator: RoutingCoordinating {
    private(set) var intents: [RouteIntent] = []
    private(set) var completedRequestIDs: Set<Int> = []
    private var continuations: [Int: CheckedContinuation<RoutingResult, Error>] = [:]

    func routeSuggestions(for intent: RouteIntent) async throws -> RoutingResult {
        let requestID = intents.count
        intents.append(intent)
        let result = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<RoutingResult, Error>) in
            continuations[requestID] = continuation
        }
        completedRequestIDs.insert(requestID)
        return result
    }

    func succeed(requestID: Int, routes: [TrailRoute]) {
        continuations.removeValue(forKey: requestID)?.resume(
            returning: RoutingResult(
                suggestions: RouteSuggestionNormalizer.suggestions(from: routes),
                notice: nil
            )
        )
    }
}

@MainActor
final class PlannerViewModelTests: XCTestCase {
    private let start = Coordinate(latitude: 51.8666, longitude: 10.6782)
    private let end = Coordinate(latitude: 51.7636, longitude: 10.6647)

    private func locationCandidate(
        id: String,
        name: String,
        displayName: String,
        coordinate: Coordinate,
        kind: LocationSemanticKind = .settlement,
        countryCode: String? = "DE",
        rank: Int = 0
    ) -> LocationCandidate {
        LocationCandidate(
            id: id,
            name: name,
            displayName: displayName,
            coordinate: coordinate,
            semanticKind: kind,
            countryCode: countryCode,
            provider: .appleGeocoder,
            providerRank: rank
        )
    }

    private func makeViewModel(
        geocodingService: any GeocodingService,
        routingCoordinator: any RoutingCoordinating,
        intentParsingProvider: any IntentParsingProvider = LocalIntentParsingProvider(),
        hikingProfileProvider:
            @escaping @MainActor @Sendable () -> HikingPreferenceProfileV1? = { nil },
        operationTimeouts: PlannerViewModel.OperationTimeouts = .production,
        attemptIDProvider: @escaping @MainActor () -> UUID = { UUID() }
    ) -> PlannerViewModel {
        PlannerViewModel(
            intentParsingProvider: intentParsingProvider,
            geocodingService: geocodingService,
            routingCoordinator: routingCoordinator,
            hikingProfileProvider: hikingProfileProvider,
            operationTimeouts: operationTimeouts,
            attemptIDProvider: attemptIDProvider
        )
    }

    private func makeIntent(
        rawPrompt: String,
        parserSource: IntentParserSource = .remoteAI,
        activity: ActivityType = .hiking,
        routeType: TrailRouteType = .pointToPoint,
        start: String? = "Ilsenburg",
        end: String? = "Schierke",
        region: String? = nil,
        distance: Double? = nil,
        duration: Int? = nil,
        difficulty: RouteDifficulty? = nil,
        desired: [DesiredFeature] = [],
        avoid: [AvoidFeature] = [],
        preferenceExplicitness: AdventureIntentPreferenceExplicitnessV1 = .allSpecified,
        understanding: IntentUnderstanding? = nil
    ) -> AdventureIntent {
        AdventureIntent(
            rawPrompt: rawPrompt,
            parserSource: parserSource,
            confidence: 0.82,
            activityType: activity,
            routeType: routeType,
            startLocationQuery: start,
            endLocationQuery: end,
            regionQuery: region,
            targetDistanceKm: distance,
            targetDurationMinutes: duration,
            difficulty: difficulty,
            desiredFeatures: desired,
            avoidFeatures: avoid,
            preferenceExplicitness: preferenceExplicitness,
            understanding: understanding
        )
    }

    private func verifiedRoute(
        basedOn base: TrailRoute = TestRouteFixtures.luneburgLoop,
        activity: ActivityType = .hiking,
        routeType: TrailRouteType
    ) -> TrailRoute {
        let difficulty = RouteDifficulty.estimated(
            distanceKilometers: base.distanceKilometers,
            elevationGainMeters: base.elevationGainMeters
        )
        let provenance = RouteProvenance.routingEngineOutput(
            provider: .graphHopper,
            strategy: .backend,
            activity: activity,
            routeType: routeType,
            distanceKilometers: base.distanceKilometers,
            elevationGainMeters: base.elevationGainMeters,
            elevationLossMeters: base.elevationLossMeters,
            durationHours: base.durationHours,
            difficulty: difficulty,
            path: base.path,
            verifiedCharacteristics: base.verifiedCharacteristics
        )
        return TrailRoute(
            id: base.id,
            provenance: provenance,
            title: base.title,
            location: base.location,
            activity: activity,
            distanceKilometers: base.distanceKilometers,
            elevationGainMeters: base.elevationGainMeters,
            elevationLossMeters: base.elevationLossMeters,
            durationHours: base.durationHours,
            difficulty: difficulty,
            routeType: routeType,
            summary: base.summary,
            whyItMatches: base.whyItMatches,
            highlights: base.highlights,
            waypoints: base.waypoints,
            days: base.days,
            safetyNotes: base.safetyNotes,
            elevationProfile: base.elevationProfile,
            path: base.path,
            routeInstructions: base.routeInstructions,
            planningMetadata: nil,
            intentDebugMetadata: nil,
            verifiedCharacteristics: base.verifiedCharacteristics
        )
    }

    private func waitUntil(
        _ description: String,
        iterations: Int = 2_000,
        condition: @escaping @MainActor () -> Bool
    ) async -> Bool {
        for _ in 0..<iterations {
            if condition() { return true }
            await Task.yield()
        }
        XCTFail("Timed out waiting for \(description)")
        return false
    }

    private func drainTasks(iterations: Int = 30) async {
        for _ in 0..<iterations { await Task.yield() }
    }

    func testRoutingRejectionsKeepTheirActualReason() {
        let distance = PlannerViewModel.userMessage(for: RoutingError.qualityRejected(.distanceOutsideEnvelope))
        XCTAssertTrue(distance.contains("requested distance"))
        XCTAssertFalse(distance.contains("loop"))
        let quality = PlannerViewModel.userMessage(for: RoutingError.routeQualityRejected)
        XCTAssertFalse(quality.contains("loop"))
        XCTAssertTrue(PlannerViewModel.userMessage(for: RoutingError.loopRouteNotFound).contains("loop"))
    }

    func testResearchLoopRejectsLocalParserFallbackBeforeGeocodingOrRouting() async {
        let prompts = [
            "I am starting in Ilsenburg and would love a walk of roughly fifteen kilometres that brings me back there, with a couple of viewpoints along the way.",
            "I'd like to stretch my legs above Ilsenburg and be back where I started after about 12 km.",
            "Von Ilsenburg aus möchte ich heute zu Aussichtspunkten wandern und nach ungefähr 15 km wieder dort ankommen."
        ]
        for prompt in prompts {
            let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
            let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
            let intent = makeIntent(rawPrompt: prompt, parserSource: .localRuleBased,
                routeType: .loop, end: nil, distance: 15)
            let viewModel = PlannerViewModel(
                intentParsingProvider: FixedIntentParsingProvider(intent: intent),
                geocodingService: geocoder,
                routingCoordinator: router,
                researchFeatureAvailable: { true }
            )
            viewModel.startPlanning(prompt: prompt)
            await viewModel.generate()
            guard case let .recoverableError(recovery) = viewModel.state else {
                return XCTFail("Local parsing must not become a successful AI itinerary.")
            }
            XCTAssertEqual(recovery.kind, .intentUnavailable)
            XCTAssertEqual(recovery.stage, .understanding)
            XCTAssertTrue(geocoder.requests.isEmpty)
            XCTAssertTrue(router.intents.isEmpty)
        }
    }

    func testAnAdjustedRouteTakesThePlaceOfItsSuggestion() async throws {
        let original = verifiedRoute(routeType: .pointToPoint)
        let viewModel = makeViewModel(geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
                                      routingCoordinator: StubRoutingCoordinator(route: original))
        viewModel.startPlanning(prompt: "Ilsenburg nach Schierke")
        await viewModel.generate()
        guard case let .suggestionsReady(before) = viewModel.state, let first = before.suggestions.first else { return XCTFail("A route must be ready.") }
        // Another date or another end for a day leaves the way, and the notes about it still hold.
        var dated = first.route
        dated.plannedStartAt = Date(timeIntervalSince1970: 1_800_000_000)
        viewModel.replaceRoute(of: first.id, with: dated)
        guard case let .suggestionsReady(same) = viewModel.state else { return XCTFail("The results must stay open.") }
        XCTAssertEqual(same.suggestions.map(\.id), [first.id])
        XCTAssertEqual(same.suggestions.map(\.route), [dated])
        XCTAssertEqual(same.suggestions.first?.explanation, first.explanation)

        var adjusted = verifiedRoute(basedOn: TestRouteFixtures.sunsetRidge, routeType: .pointToPoint).keepingID(first.route.id)
        adjusted.plannedStartAt = Date(timeIntervalSince1970: 1_800_000_000)
        for _ in 0..<2 {
            // Also a second change from the detail page, which still knows the first suggestion.
            viewModel.replaceRoute(of: first.id, with: adjusted)
            guard case let .suggestionsReady(after) = viewModel.state else { return XCTFail("The results must stay open.") }
            XCTAssertEqual(after.suggestions.map(\.route), [adjusted])
            XCTAssertNotEqual(after.suggestions.first?.id, first.id, "Notes about the old way must not stay with the new one.")
            XCTAssertEqual(after.originalPrompt, before.originalPrompt)
            adjusted.plannedStartAt = nil
        }
    }

    func testIdleSubmitGenerationProducesOneVerifiedSuggestion() async throws {
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = makeViewModel(geocodingService: geocoder, routingCoordinator: router)

        XCTAssertEqual(viewModel.state, .idle(prompt: ""))
        viewModel.startPlanning(prompt: "Ilsenburg nach Schierke")
        guard case let .understanding(attempt) = viewModel.state else {
            return XCTFail("Submission must synchronously enter understanding.")
        }
        XCTAssertEqual(attempt.originalPrompt, "Ilsenburg nach Schierke")

        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            return XCTFail("A verified single route must enter suggestionsReady.")
        }
        XCTAssertEqual(success.originalPrompt, "Ilsenburg nach Schierke")
        XCTAssertEqual(success.suggestions.count, 1)
        XCTAssertTrue(try XCTUnwrap(success.suggestions.first).route.isVerifiedRoutedResult)
        XCTAssertEqual(success.suggestions.first?.route.activity, .hiking)
        XCTAssertEqual(success.suggestions.first?.route.routeType, .pointToPoint)
        XCTAssertEqual(geocoder.requests.map(\.query), ["Ilsenburg", "Schierke"])
        XCTAssertNil(geocoder.requests.first?.preferredCoordinate)
        XCTAssertEqual(geocoder.requests.last?.preferredCoordinate, start)
        XCTAssertEqual(router.intents.first?.request.graphHopperProfile, "foot")
        XCTAssertEqual(router.intents.first?.parsedIntent?.rawPrompt, "Ilsenburg nach Schierke")
        XCTAssertEqual(success.suggestions.first?.route.intentDebugMetadata?.intent.rawPrompt, "Ilsenburg nach Schierke")
        XCTAssertEqual(success.suggestions.first?.route.intentDebugMetadata?.localFallbackUsed, true)
    }

    func testResolvedEndpointsBeyondBackendLimitNeverReachRouter() async {
        let geocoder = StubGeocodingService(coordinates: [
            "Ilsenburg": start,
            "Schierke": Coordinate(latitude: 48.1, longitude: 11.5)
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = makeViewModel(geocodingService: geocoder, routingCoordinator: router)
        viewModel.startPlanning(prompt: "Ilsenburg nach Schierke")
        await viewModel.generate()
        guard case .recoverableError = viewModel.state else {
            return XCTFail("An unsupported resolved distance must ask for corrected places before routing")
        }
        XCTAssertTrue(router.intents.isEmpty)
        XCTAssertTrue(PlannerViewModel.userMessage(for: GeocodingServiceError.endpointsTooFar).contains("200 km"))
    }

    func testBerlinContextAndManualDestinationSelectionRespectRouteLimit() async throws {
        let prompt = "Plan a hike from Brandenburger Tor, Berlin to Siegessäule, Berlin."
        let startQuery = "Brandenburger Tor, Berlin"
        let endQuery = "Siegessäule, Berlin"
        let origin = locationCandidate(id: "berlin-origin", name: "Brandenburger Tor",
            displayName: startQuery, coordinate: Coordinate(latitude: 52.5163, longitude: 13.3777), rank: 0)
        let far = locationCandidate(id: "synthetic-far", name: "Siegessäule",
            displayName: endQuery, coordinate: Coordinate(latitude: 48.1, longitude: 11.5), rank: 0)
        let near = locationCandidate(id: "synthetic-near", name: "Siegessäule",
            displayName: endQuery, coordinate: Coordinate(latitude: 52.5145, longitude: 13.3501), rank: 1)
        for selection in [far, near] {
            let resolver = PolicyLocationResolver(candidatesByQuery: [startQuery: [origin], endQuery: [far, near]])
            let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
            let model = PlannerViewModel(
                intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                    rawPrompt: prompt, routeType: .pointToPoint, start: startQuery, end: endQuery, distance: nil)),
                locationResolver: resolver, routingCoordinator: router)
            model.startPlanning(prompt: prompt)
            await model.generate()
            XCTAssertNotNil(model.currentClarification)
            XCTAssertEqual(resolver.contexts.map(\.originalQuery), [startQuery, endQuery])
            XCTAssertEqual(resolver.contexts.last?.originalPrompt, prompt)
            XCTAssertEqual(resolver.contexts.last?.preferredCoordinate, origin.coordinate)
            model.submitClarification(.locationCandidate(selection))
            await model.generate()
            if selection.id == far.id {
                XCTAssertTrue(router.intents.isEmpty, "Manual confirmation must not bypass the backend limit")
                guard case .recoverableError = model.state else { return XCTFail("Unsupported endpoint must remain recoverable") }
            } else {
                XCTAssertEqual(router.intents.count, 1)
                XCTAssertEqual(router.intents.first?.end, near.coordinate)
                guard case .suggestionsReady = model.state else { return XCTFail("Corrected Berlin selection must reach routing") }
            }
        }
    }

    func testProfileFillsOnlyRawPromptFieldsThatWereOmitted() async throws {
        let profile = HikingPreferenceProfileV1(
            defaultActivity: .biking,
            comfortableOuting: .distanceKilometers(minimum: 40, maximum: 50),
            preferredRouteShape: .pointToPoint,
            requestedExperiences: [.forest],
            softAvoidances: [.majorRoads]
        )
        let router = StubRoutingCoordinator(
            route: verifiedRoute(activity: .biking, routeType: .loop)
        )
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: router,
            hikingProfileProvider: { profile }
        )

        viewModel.startPlanning(prompt: "Loop around Ilsenburg")
        await viewModel.generate()

        let request = try XCTUnwrap(router.intents.first?.request)
        XCTAssertEqual(request.activityType, .biking)
        XCTAssertEqual(request.graphHopperProfile, "bike")
        XCTAssertEqual(request.routeType, .loop, "The current prompt explicitly requested a loop.")
        XCTAssertEqual(request.targetDistanceKm, 45)
        XCTAssertEqual(request.desiredFeatures, [.forest])
        XCTAssertEqual(request.avoidFeatures, [.majorRoads])
        XCTAssertEqual(router.intents.first?.parsedIntent?.activityType, .biking)
        XCTAssertEqual(router.intents.first?.parsedIntent?.transportMode, .cycling)
    }

    func testExplicitPromptWinsOverEveryConflictingProfileDefault() async throws {
        let profile = HikingPreferenceProfileV1(
            defaultActivity: .biking,
            comfortableOuting: .distanceKilometers(minimum: 40, maximum: 50),
            preferredRouteShape: .pointToPoint,
            requestedExperiences: [.forest],
            softAvoidances: [.majorRoads]
        )
        let router = StubRoutingCoordinator(
            route: verifiedRoute(activity: .hiking, routeType: .loop)
        )
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: router,
            hikingProfileProvider: { profile }
        )

        viewModel.startPlanning(
            prompt: "15 km hiking loop around Ilsenburg with views, not too steep"
        )
        await viewModel.generate()

        let request = try XCTUnwrap(router.intents.first?.request)
        XCTAssertEqual(request.activityType, .hiking)
        XCTAssertEqual(request.routeType, .loop)
        XCTAssertEqual(request.targetDistanceKm, 15)
        XCTAssertEqual(request.desiredFeatures, [.viewpoint])
        XCTAssertEqual(request.avoidFeatures, [.steepClimbs])
    }

    func testNoProfileRetainsShippingParserAndEngineDefaults() async throws {
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: "Loop around Ilsenburg")
        await viewModel.generate()

        let request = try XCTUnwrap(router.intents.first?.request)
        XCTAssertEqual(request.activityType, .hiking)
        XCTAssertEqual(request.graphHopperProfile, "foot")
        XCTAssertEqual(request.routeType, .loop)
        XCTAssertEqual(request.targetDistanceKm, 10)
        XCTAssertTrue(request.desiredFeatures.isEmpty)
        XCTAssertTrue(request.avoidFeatures.isEmpty)
    }

    func testOrdinaryPlanningPerformsNoOutdoorEvidenceRequestByDefault() async {
        XCTAssertTrue(
            OutdoorRouteEvidenceProviderFactory.makeDefault() is NoOpOutdoorRouteEvidenceProvider
        )
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(
                coordinates: ["Ilsenburg": start, "Schierke": end]
            ),
            routingCoordinator: StubRoutingCoordinator(
                route: verifiedRoute(routeType: .pointToPoint)
            )
        )

        viewModel.startPlanning(prompt: "Ilsenburg nach Schierke")
        await viewModel.generate()
        await drainTasks()

        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("Ordinary planning must still produce a route with collection disabled.")
        }
        XCTAssertTrue(viewModel.outdoorEvidenceBySuggestionID.isEmpty)
    }

    func testMultipleVerifiedSuggestionsRemainInOneSuccessState() async {
        let prompt = "15 km Rundwanderung um Ilsenburg"
        let intent = makeIntent(
            rawPrompt: prompt,
            routeType: .loop,
            start: "Ilsenburg",
            end: nil,
            distance: 15
        )
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: StubRoutingCoordinator(
                routes: [TestRouteFixtures.luneburgLoop, TestRouteFixtures.sunsetRidge]
            ),
            intentParsingProvider: FixedIntentParsingProvider(intent: intent)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            return XCTFail("Expected multiple suggestions.")
        }
        XCTAssertEqual(success.suggestions.map(\.route.id), [
            TestRouteFixtures.luneburgLoop.id,
            TestRouteFixtures.sunsetRidge.id
        ])
        XCTAssertTrue(success.suggestions.allSatisfy { $0.route.isVerifiedRoutedResult })
    }

    func testFromHereRoutesFromTheDevicePositionWithoutGeocodingThePlaceName() async {
        let request = PlanDraft(activity: .hiking, distanceKm: 12)
        let prompt = request.prompt(here: "Ilsenburg", language: .english)
        // The selected start and loop shape are authoritative even if parsing omits the start.
        let intent = makeIntent(rawPrompt: prompt, routeType: .pointToPoint, start: nil, end: nil, distance: 12)
        let devicePosition = Coordinate(latitude: 51.8702, longitude: 10.6911)
        let pinned = CoreLocationCurrentLocationService.candidate(
            for: CLLocation(latitude: devicePosition.latitude, longitude: devicePosition.longitude),
            placeName: "Ilsenburg"
        )
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
        let router = StubRoutingCoordinator(routes: [TestRouteFixtures.luneburgLoop, TestRouteFixtures.sunsetRidge])
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: intent),
            geocodingService: geocoder,
            routingCoordinator: router,
            dynamicResearchClient: nil,
            researchFeatureAvailable: { false }
        )

        viewModel.startPlanning(prompt: prompt, pinnedStart: pinned)
        await viewModel.generate()

        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("A From here request must reach suggestions.")
        }
        XCTAssertTrue(geocoder.requests.isEmpty, "The device position is the start; the town name is not geocoded.")
        XCTAssertEqual(router.intents.first?.start.latitude, devicePosition.latitude)
        XCTAssertEqual(router.intents.first?.start.longitude, devicePosition.longitude)
        XCTAssertEqual(router.intents.first?.request.targetDistanceKm, 12)
        XCTAssertEqual(router.intents.first?.request.routeType, .loop)
    }

    func testTypedRequestAfterFromHereGeocodesAgain() async {
        let prompt = "15 km Rundwanderung um Ilsenburg"
        let intent = makeIntent(rawPrompt: prompt, routeType: .loop, start: "Ilsenburg", end: nil, distance: 15)
        let pinned = CoreLocationCurrentLocationService.candidate(
            for: CLLocation(latitude: 48.1, longitude: 11.5),
            placeName: "Somewhere"
        )
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
        let result = RoutingResult(
            suggestions: RouteSuggestionNormalizer.suggestions(from: [TestRouteFixtures.luneburgLoop]),
            notice: nil
        )
        let router = StubRoutingCoordinator(results: [.success(result), .success(result)])
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: intent),
            geocodingService: geocoder,
            routingCoordinator: router,
            dynamicResearchClient: nil,
            researchFeatureAvailable: { false }
        )

        viewModel.startPlanning(prompt: prompt, pinnedStart: pinned)
        await viewModel.generate()
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        XCTAssertEqual(geocoder.requests.map(\.query), ["Ilsenburg"])
        XCTAssertEqual(router.intents.count, 2)
        XCTAssertEqual(router.intents.last?.start, start)
    }

    func testFromHereKeepsPinnedStartWhenResumingAfterConsent() async {
        @MainActor final class Consent {
            var granted = false
        }
        let consent = Consent()
        let pinned = CoreLocationCurrentLocationService.candidate(
            for: CLLocation(latitude: 51.8702, longitude: 10.6911), placeName: "Ilsenburg"
        )
        let prompt = PlanDraft(activity: .hiking, distanceKm: 12).prompt(here: pinned.name, language: .english)
        let intent = makeIntent(rawPrompt: prompt, routeType: .loop, start: pinned.name, end: nil, distance: 12)
        let geocoder = StubGeocodingService(coordinates: [:])
        let router = StubRoutingCoordinator(routes: [TestRouteFixtures.luneburgLoop])
        let model = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: intent),
            geocodingService: geocoder,
            routingCoordinator: router,
            dynamicResearchClient: nil,
            researchFeatureAvailable: { false },
            allowsOnlinePlanning: { consent.granted }
        )

        model.startPlanning(prompt: prompt, pinnedStart: pinned)
        XCTAssertTrue(model.needsOnlinePlanningConsent)
        await model.generate()
        XCTAssertTrue(router.intents.isEmpty)

        consent.granted = true
        model.resumeAfterOnlinePlanningConsent()
        await model.generate()
        XCTAssertTrue(geocoder.requests.isEmpty)
        XCTAssertEqual(router.intents.first?.start, pinned.coordinate)
    }

    func testMissingLoopStartClarifiesThenGeneratesWithoutChangingPrompt() async throws {
        let prompt = "Plan a 12 km loop"
        let intent = makeIntent(
            rawPrompt: prompt,
            activity: .trailRunning,
            routeType: .loop,
            start: nil,
            end: nil,
            region: nil,
            distance: 12
        )
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
        let router = StubRoutingCoordinator(
            route: verifiedRoute(activity: .trailRunning, routeType: .loop)
        )
        let viewModel = makeViewModel(
            geocodingService: geocoder,
            routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: intent)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        let clarification = try XCTUnwrap(viewModel.currentClarification)
        XCTAssertEqual(clarification.originalPrompt, prompt)
        XCTAssertEqual(clarification.kind, .location(.startLocationQuery))
        XCTAssertEqual(viewModel.prompt, prompt)

        viewModel.submitClarification(.text("  Ilsenburg  "))
        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            return XCTFail("Clarified loop must generate.")
        }
        XCTAssertEqual(success.originalPrompt, prompt)
        XCTAssertEqual(router.intents.first?.request.startQuery, "Ilsenburg")
        XCTAssertEqual(router.intents.first?.request.activityType, .trailRunning)
        XCTAssertEqual(router.intents.first?.request.targetDistanceKm, 12)
        XCTAssertEqual(success.suggestions.first?.route.intentDebugMetadata?.intent.rawPrompt, prompt)
    }

    func testPendingClarificationWaitsForRenewedConsentBeforeGeocoding() async throws {
        @MainActor final class Permission {
            var granted = false
        }
        let permission = Permission()
        let prompt = "Plan a 12 km loop"
        let intent = makeIntent(rawPrompt: prompt, activity: .trailRunning,
                                routeType: .loop, start: nil, end: nil, distance: 12)
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
        let router = StubRoutingCoordinator(route: verifiedRoute(activity: .trailRunning, routeType: .loop))
        let model = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: intent),
            geocodingService: geocoder,
            routingCoordinator: router,
            dynamicResearchClient: nil,
            researchFeatureAvailable: { false },
            allowsOnlinePlanning: { permission.granted }
        )

        model.startPlanning(prompt: prompt)
        XCTAssertTrue(model.needsOnlinePlanningConsent)
        XCTAssertNil(model.currentClarification)
        permission.granted = true
        model.resumeAfterOnlinePlanningConsent()
        await model.generate()
        let clarification = try XCTUnwrap(model.currentClarification)
        XCTAssertEqual(clarification.originalPrompt, prompt)

        permission.granted = false
        model.onlinePlanningConsentDidChange()
        model.submitClarification(.text("Ilsenburg"))
        model.resumeAfterOnlinePlanningConsent()
        await model.generate()
        XCTAssertTrue(model.needsOnlinePlanningConsent)
        XCTAssertEqual(model.currentClarification?.id, clarification.id)
        XCTAssertTrue(geocoder.requests.isEmpty)
        XCTAssertTrue(router.intents.isEmpty)

        permission.granted = true
        model.resumeAfterOnlinePlanningConsent()
        await model.generate()
        XCTAssertFalse(model.needsOnlinePlanningConsent)
        XCTAssertEqual(router.intents.count, 1)
    }

    func testPointToPointMissingOriginThenDestinationClarifiesInOrderAndGenerates() async throws {
        let prompt = "Plan a hiking route"
        let intent = makeIntent(rawPrompt: prompt, start: nil, end: nil)
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = makeViewModel(
            geocodingService: geocoder,
            routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: intent)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        XCTAssertEqual(try XCTUnwrap(viewModel.currentClarification).kind, .location(.startLocationQuery))

        viewModel.answerClarification(.text("Ilsenburg"))
        XCTAssertEqual(try XCTUnwrap(viewModel.currentClarification).kind, .location(.endLocationQuery))
        XCTAssertEqual(viewModel.prompt, prompt)

        viewModel.answerClarification(.text("Schierke"))
        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            return XCTFail("Both clarified endpoints must generate.")
        }
        XCTAssertEqual(success.originalPrompt, prompt)
        XCTAssertEqual(router.intents.first?.request.startQuery, "Ilsenburg")
        XCTAssertEqual(router.intents.first?.request.endQuery, "Schierke")
        XCTAssertEqual(success.suggestions.first?.route.intentDebugMetadata?.intent.rawPrompt, prompt)
    }

    func testClarificationPreservesIntentWhenHardExclusionsBlockStandardRouting() async throws {
        let prompt = "Bike 42 km from Ilsenburg with views and no major roads"
        let intent = makeIntent(
            rawPrompt: prompt,
            activity: .biking,
            start: "Ilsenburg",
            end: nil,
            distance: 42,
            duration: 180,
            difficulty: .challenging,
            desired: [.viewpoint, .forest],
            avoid: [.majorRoads, .repeatedPath]
        )
        let debugInfo = IntentParserDebugInfo(
            remoteAttempted: true,
            remoteSucceeded: true,
            remoteFailureReason: nil,
            remoteStatusCode: 200,
            remoteValidationError: nil,
            backendBaseURL: nil,
            parserMode: .remoteWithLocalFallback
        )
        let router = StubRoutingCoordinator(
            route: verifiedRoute(activity: .biking, routeType: .pointToPoint)
        )
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
            routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: intent, debugInfo: debugInfo)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        viewModel.submitClarification(.text("Schierke"))
        await viewModel.generate()

        // The baseline's hard-exclusion gate correctly refuses an unverified
        // standard route. Inspect the preserved clarified intent at that boundary.
        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Unverifiable hard exclusions must remain recoverable.")
        }
        let prepared = try XCTUnwrap(recovery.preparedAttempt)
        let clarifiedIntent = prepared.validatedIntent
        XCTAssertEqual(clarifiedIntent.rawPrompt, prompt)
        XCTAssertEqual(clarifiedIntent.activityType, .biking)
        XCTAssertEqual(clarifiedIntent.routeType, .pointToPoint)
        XCTAssertEqual(clarifiedIntent.startLocationQuery, "Ilsenburg")
        XCTAssertEqual(clarifiedIntent.endLocationQuery, "Schierke")
        XCTAssertNil(clarifiedIntent.regionQuery)
        XCTAssertEqual(clarifiedIntent.targetDistanceKm, 42)
        XCTAssertEqual(clarifiedIntent.targetDurationMinutes, 180)
        XCTAssertEqual(clarifiedIntent.difficulty, .challenging)
        XCTAssertEqual(clarifiedIntent.desiredFeatures, [.viewpoint, .forest])
        XCTAssertEqual(clarifiedIntent.avoidFeatures, [.majorRoads, .repeatedPath])
        XCTAssertEqual(clarifiedIntent.transportMode, .cycling)

        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertEqual(recovery.kind, .malformedIntent)
        XCTAssertEqual(prepared.parserDebugInfo, debugInfo)
        XCTAssertTrue(router.intents.isEmpty)
    }

    func testMalformedValidatedIntentIsRecoverableWithoutGeocodingOrRouting() async {
        let prompt = "1000 km loop around Ilsenburg"
        let intent = makeIntent(
            rawPrompt: prompt,
            routeType: .loop,
            start: "Ilsenburg",
            end: nil,
            distance: 1_000
        )
        let geocoder = StubGeocodingService(coordinates: [:])
        let router = StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop)
        let viewModel = makeViewModel(
            geocodingService: geocoder,
            routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: intent)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Invalid intent must be recoverable.")
        }
        XCTAssertEqual(recovery.kind, .malformedIntent)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(geocoder.requests.isEmpty)
        XCTAssertTrue(router.intents.isEmpty)
    }

    #if DEBUG
    func testUnavailableIntentProviderIsRecoverable() async {
        let prompt = "Ilsenburg nach Schierke"
        let geocoder = StubGeocodingService(coordinates: [:])
        let router = StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop)
        let viewModel = makeViewModel(
            geocodingService: geocoder,
            routingCoordinator: router,
            intentParsingProvider: UnavailableIntentParsingProvider()
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Unavailable provider must be recoverable.")
        }
        XCTAssertEqual(recovery.kind, .intentUnavailable)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(geocoder.requests.isEmpty)
        XCTAssertTrue(router.intents.isEmpty)
    }
    #endif

    func testExplicitEmptyRoutingResultEntersNoRoutes() async {
        let prompt = "Ilsenburg nach Schierke"
        let router = StubRoutingCoordinator(
            results: [.success(RoutingResult(suggestions: [], notice: nil))]
        )
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .noRoutes(recovery) = viewModel.state else {
            return XCTFail("An empty verified result must be an explicit no-routes state.")
        }
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertEqual(recovery.kind, .routing)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testUnverifiedRouteCannotReachSuccess() async {
        let prompt = "Ilsenburg nach Schierke"
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
            routingCoordinator: StubRoutingCoordinator(route: MockRoutes.luneburgLoop)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Unverified output must fail closed.")
        }
        XCTAssertEqual(recovery.kind, .unverified)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testVerifiedActivityMismatchCannotReachSuccessEvenBesideAValidSuggestion() async {
        let prompt = "Plan a biking loop around Ilsenburg"
        let intent = makeIntent(
            rawPrompt: prompt,
            activity: .biking,
            routeType: .loop,
            start: "Ilsenburg",
            end: nil
        )
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: StubRoutingCoordinator(
                routes: [
                    verifiedRoute(activity: .biking, routeType: .loop),
                    TestRouteFixtures.sunsetRidge
                ]
            ),
            intentParsingProvider: FixedIntentParsingProvider(intent: intent)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("A mixed-activity routed result must fail closed.")
        }
        XCTAssertEqual(recovery.kind, .unverified)
        XCTAssertEqual(recovery.stage, .preparation)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testVerifiedRouteTypeMismatchCannotReachSuccess() async {
        let prompt = "Ilsenburg nach Schierke"
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(
                coordinates: ["Ilsenburg": start, "Schierke": end]
            ),
            routingCoordinator: StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("A loop result must not satisfy a point-to-point request.")
        }
        XCTAssertEqual(recovery.kind, .unverified)
        XCTAssertEqual(recovery.stage, .preparation)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testGeocodingFailurePreservesPromptAndRetryUsesFreshAttemptThenSucceeds() async throws {
        let prompt = "12 km loop around Ilsenburg"
        let intent = makeIntent(
            rawPrompt: prompt,
            routeType: .loop,
            start: "Ilsenburg",
            end: nil,
            distance: 12
        )
        let geocoder = StubGeocodingService(
            outcomes: [
                "Ilsenburg": [
                    .failure(.network),
                    .success(start)
                ]
            ]
        )
        let router = StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop)
        let viewModel = makeViewModel(
            geocodingService: geocoder,
            routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: intent)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Geocoding failure must be recoverable.")
        }
        XCTAssertEqual(recovery.kind, .geocoding)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertEqual(viewModel.prompt, prompt)
        let failedAttemptID = try XCTUnwrap(recovery.preparedAttempt?.id)

        viewModel.retryGeneration()
        guard case let .resolvingLocations(retryAttempt) = viewModel.state else {
            return XCTFail("Retry must start a fresh prepared attempt.")
        }
        XCTAssertNotEqual(retryAttempt.id, failedAttemptID)
        XCTAssertEqual(retryAttempt.originalPrompt, prompt)

        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            return XCTFail("Fresh retry must be able to succeed.")
        }
        XCTAssertEqual(success.originalPrompt, prompt)
        XCTAssertEqual(viewModel.prompt, prompt)
        XCTAssertEqual(geocoder.requests.map(\.query), ["Ilsenburg", "Ilsenburg"])
        XCTAssertEqual(router.intents.count, 1)
    }

    func testRoutingUnavailableIsRecoverableWithoutSuccess() async {
        let prompt = "Ilsenburg nach Schierke"
        let router = StubRoutingCoordinator(results: [.failure(GraphHopperError.missingAPIKey)])
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Unavailable routing must be recoverable.")
        }
        XCTAssertEqual(recovery.kind, .routing)
        XCTAssertEqual(recovery.stage, .routing)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testSlowIntentOperationTimesOutWithPromptPreserved() async {
        let prompt = "Ilsenburg nach Schierke"
        let intent = makeIntent(rawPrompt: prompt)
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: [:]),
            routingCoordinator: StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop),
            intentParsingProvider: SlowIntentParsingProvider(
                parserSource: .localRuleBased,
                intent: intent,
                delay: .seconds(30)
            ),
            operationTimeouts: .init(
                parserSeconds: 0.005,
                geocodingSeconds: 1,
                routingSeconds: 1
            )
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Slow parsing must time out recoverably.")
        }
        XCTAssertEqual(recovery.kind, .timedOut)
        XCTAssertEqual(recovery.stage, .understanding)
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertEqual(viewModel.prompt, prompt)
    }

    func testCancellationIgnoringIntentOperationHardTimesOutAndLateResultIsIgnored() async {
        let prompt = "Ilsenburg nach Schierke"
        let parser = ControlledIntentParsingProvider()
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: [:]),
            routingCoordinator: StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop),
            intentParsingProvider: parser,
            operationTimeouts: .init(
                parserSeconds: 0.01,
                geocodingSeconds: 1,
                routingSeconds: 1
            )
        )

        viewModel.startPlanning(prompt: prompt)
        guard await waitUntil("cancellation-ignoring parser request", condition: { parser.prompts.count == 1 }) else {
            return
        }
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("A cancellation-ignoring parser must still time out.")
        }
        XCTAssertEqual(recovery.kind, .timedOut)
        XCTAssertEqual(recovery.originalPrompt, prompt)

        parser.succeed(requestID: 0, with: makeIntent(rawPrompt: prompt))
        guard await waitUntil(
            "late parser cleanup after timeout",
            condition: { parser.completedRequestIDs.contains(0) }
        ) else { return }
        await drainTasks()

        guard case let .recoverableError(finalRecovery) = viewModel.state else {
            return XCTFail("A late parser result overwrote the timeout recovery state.")
        }
        XCTAssertEqual(finalRecovery.kind, .timedOut)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testSlowParserDebugMetadataIsBestEffortAndCannotBlockPlanning() async {
        let prompt = "Ilsenburg nach Schierke"
        let parser = HangingDebugIntentParsingProvider(intent: makeIntent(rawPrompt: prompt))
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
            routingCoordinator: StubRoutingCoordinator(
                route: verifiedRoute(routeType: .pointToPoint)
            ),
            intentParsingProvider: parser,
            operationTimeouts: .init(
                parserSeconds: 0.01,
                geocodingSeconds: 1,
                routingSeconds: 1
            )
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            parser.finishDebugInfo()
            return XCTFail("Optional parser diagnostics must not gate verified suggestions.")
        }
        XCTAssertEqual(parser.debugRequestCount, 1)
        XCTAssertEqual(success.originalPrompt, prompt)

        parser.finishDebugInfo()
        await drainTasks()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("Late optional diagnostics changed planning state.")
        }
    }

    func testEmptyPromptIsAnExplicitRecoverableInvalidPrompt() {
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: [:]),
            routingCoordinator: StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop)
        )

        viewModel.startPlanning(prompt: "   ")

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("Empty prompt must not start an attempt.")
        }
        XCTAssertEqual(recovery.kind, .invalidPrompt)
        XCTAssertEqual(recovery.stage, .understanding)
        XCTAssertNil(viewModel.generationRequestID)
    }

    func testAllSupportedActivitiesReachRoutingWithTheirTruthfulProfiles() async {
        for activity in ActivityType.allCases {
            let prompt = "Plan a loop for \(activity.rawValue) around Ilsenburg"
            let intent = makeIntent(
                rawPrompt: prompt,
                activity: activity,
                routeType: .loop,
                start: "Ilsenburg",
                end: nil,
                distance: 10
            )
            let router = StubRoutingCoordinator(
                route: verifiedRoute(activity: activity, routeType: .loop)
            )
            let viewModel = makeViewModel(
                geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
                routingCoordinator: router,
                intentParsingProvider: FixedIntentParsingProvider(intent: intent)
            )

            viewModel.startPlanning(prompt: prompt)
            await viewModel.generate()

            guard case let .suggestionsReady(success) = viewModel.state else {
                XCTFail("\(activity.rawValue) did not reach suggestions.")
                continue
            }
            XCTAssertTrue(success.suggestions.allSatisfy { suggestion in
                suggestion.route.activity == activity && suggestion.route.routeType == .loop
            })
            XCTAssertEqual(router.intents.first?.request.activityType, activity)
            XCTAssertEqual(
                router.intents.first?.request.graphHopperProfile,
                activity == .biking ? "bike" : "foot"
            )
            XCTAssertEqual(
                router.intents.first?.parsedIntent?.transportMode,
                activity == .biking ? .cycling : .walking
            )
        }
    }

    func testRequestedPreferencesRemainExplicitlyRequestedOnSuccess() async throws {
        let prompt = "Easy 14 km loop near Ilsenburg with views, forest and quiet paths"
        let intent = makeIntent(
            rawPrompt: prompt,
            routeType: .loop,
            start: "Ilsenburg",
            end: nil,
            distance: 14,
            difficulty: .easy,
            desired: [.viewpoint, .forest, .quiet],
            avoid: [.steepClimbs]
        )
        let routeWithoutRequestMetadata = TestRouteFixtures.luneburgLoop.withPlanningMetadata(nil)
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: StubRoutingCoordinator(route: routeWithoutRequestMetadata),
            intentParsingProvider: FixedIntentParsingProvider(intent: intent)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            return XCTFail("Requested preferences must survive successful planning.")
        }
        let metadata = try XCTUnwrap(success.suggestions.first?.route.planningMetadata)
        XCTAssertEqual(metadata.desiredFeatures, [.viewpoint, .forest, .quiet])
        XCTAssertEqual(metadata.requestedFeatureSummary, "Preferences: Views, Forest, Quiet route")
        XCTAssertEqual(metadata.requestedDifficultySummary, "Requested: Easy")
        XCTAssertTrue(metadata.requestedFeatureSummary?.hasPrefix("Preferences:") == true)
        XCTAssertTrue(success.suggestions.first?.route.isVerifiedRoutedResult == true)
    }

    func testCancellationDuringParsingRejectsLateSuccess() async {
        let prompt = "Ilsenburg nach Schierke"
        let parser = ControlledIntentParsingProvider()
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
            routingCoordinator: StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop),
            intentParsingProvider: parser
        )

        viewModel.startPlanning(prompt: prompt)
        guard await waitUntil("controlled parser request", condition: { parser.prompts.count == 1 }) else { return }
        viewModel.cancelGeneration()
        guard case let .cancelled(recovery) = viewModel.state else {
            return XCTFail("Cancellation must be observable.")
        }
        XCTAssertEqual(recovery.originalPrompt, prompt)

        parser.succeed(requestID: 0, with: makeIntent(rawPrompt: prompt))
        guard await waitUntil(
            "cancelled parser completion",
            condition: { parser.completedRequestIDs.contains(0) }
        ) else { return }
        await drainTasks()

        guard case let .cancelled(finalRecovery) = viewModel.state else {
            return XCTFail("Late parser success overwrote cancellation.")
        }
        XCTAssertEqual(finalRecovery.originalPrompt, prompt)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testCancellationDuringGeocodingRejectsLateSuccess() async {
        let prompt = "Ilsenburg nach Schierke"
        let geocoder = ControlledGeocodingService()
        let viewModel = makeViewModel(
            geocodingService: geocoder,
            routingCoordinator: StubRoutingCoordinator(route: TestRouteFixtures.luneburgLoop),
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(rawPrompt: prompt))
        )

        viewModel.startPlanning(prompt: prompt)
        guard await waitUntil("controlled geocoder request", condition: { geocoder.requests.count == 1 }) else { return }
        viewModel.cancelGeneration()
        geocoder.succeed(requestID: 0, with: start)
        guard await waitUntil(
            "cancelled geocoder completion",
            condition: { geocoder.completedRequestIDs.contains(0) }
        ) else { return }
        await drainTasks()

        guard case let .cancelled(recovery) = viewModel.state else {
            return XCTFail("Late geocoding success overwrote cancellation.")
        }
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testCancellationDuringRoutingRejectsLateSuccess() async {
        let prompt = "Ilsenburg nach Schierke"
        let router = ControlledRoutingCoordinator()
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end]),
            routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(rawPrompt: prompt))
        )

        viewModel.startPlanning(prompt: prompt)
        guard await waitUntil("controlled routing request", condition: { router.intents.count == 1 }) else { return }
        viewModel.cancelGeneration()
        router.succeed(requestID: 0, routes: [TestRouteFixtures.luneburgLoop])
        guard await waitUntil(
            "cancelled routing completion",
            condition: { router.completedRequestIDs.contains(0) }
        ) else { return }
        await drainTasks()

        guard case let .cancelled(recovery) = viewModel.state else {
            return XCTFail("Late routing success overwrote cancellation.")
        }
        XCTAssertEqual(recovery.originalPrompt, prompt)
        XCTAssertTrue(viewModel.suggestions.isEmpty)
    }

    func testOlderRequestCompletingAfterNewerSuccessIsIgnored() async {
        let oldPrompt = "Old route from Ilsenburg to Schierke"
        let newPrompt = "New route from Lüneburg to Amelinghausen"
        let newStart = Coordinate(latitude: 53.2487, longitude: 10.4079)
        let newEnd = Coordinate(latitude: 53.1305, longitude: 10.2147)
        let parser = ControlledIntentParsingProvider()
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(
                coordinates: ["Lüneburg": newStart, "Amelinghausen": newEnd]
            ),
            routingCoordinator: router,
            intentParsingProvider: parser
        )

        viewModel.startPlanning(prompt: oldPrompt)
        guard await waitUntil("old parser request", condition: { parser.prompts.count == 1 }) else { return }

        viewModel.startPlanning(prompt: newPrompt)
        guard await waitUntil("new parser request", condition: { parser.prompts.count == 2 }) else { return }
        parser.succeed(
            requestID: 1,
            with: makeIntent(
                rawPrompt: newPrompt,
                start: "Lüneburg",
                end: "Amelinghausen"
            )
        )
        await viewModel.generate()

        guard case let .suggestionsReady(newSuccess) = viewModel.state else {
            return XCTFail("New request must finish first.")
        }
        XCTAssertEqual(newSuccess.originalPrompt, newPrompt)

        parser.succeed(requestID: 0, with: makeIntent(rawPrompt: oldPrompt))
        guard await waitUntil(
            "old parser late completion",
            condition: { parser.completedRequestIDs.contains(0) }
        ) else { return }
        await drainTasks()

        guard case let .suggestionsReady(finalSuccess) = viewModel.state else {
            return XCTFail("Old completion replaced the new result.")
        }
        XCTAssertEqual(finalSuccess.originalPrompt, newPrompt)
        XCTAssertEqual(router.intents.count, 1)
        XCTAssertEqual(router.intents.first?.parsedIntent?.rawPrompt, newPrompt)
    }

    func testBroadHikingRegionsClarifyBeforeRouting() async throws {
        let cases = [
            (
                "Ich möchte eine leichte Wanderung in den Alpen.",
                "Alpen",
                "Where in the Alps should the hike start?"
            ),
            (
                "15 km Rundwanderung im Harz.",
                "Harz",
                "Where in the Harz should the hike start?"
            )
        ]

        for (prompt, query, expectedQuestion) in cases {
            let resolver = PolicyLocationResolver(candidatesByQuery: [:])
            let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
            let viewModel = PlannerViewModel(
                intentParsingProvider: LocalIntentParsingProvider(),
                locationResolver: resolver,
                routingCoordinator: router
            )

            viewModel.startPlanning(prompt: prompt)
            await viewModel.generate()

            let clarification = try XCTUnwrap(viewModel.currentClarification)
            XCTAssertEqual(clarification.question, expectedQuestion)
            XCTAssertTrue(clarification.supportingText?.contains("town, valley or trailhead") == true)
            XCTAssertTrue(clarification.allowsFreeText)
            XCTAssertEqual(clarification.originalPrompt, prompt)
            XCTAssertEqual(router.intents.count, 0)
            XCTAssertEqual(resolver.contexts.count, 1)
            XCTAssertEqual(resolver.contexts.first?.originalQuery, query)
        }
    }

    func testQualifiedHikingSettlementResolvesWithoutGermanyBias() async {
        let prompt = "Easy hike near Innsbruck, Austria."
        let innsbruck = locationCandidate(
            id: "innsbruck-at",
            name: "Innsbruck",
            displayName: "Innsbruck, Tyrol, Austria",
            coordinate: Coordinate(latitude: 47.27, longitude: 11.40),
            countryCode: "AT"
        )
        let resolver = PolicyLocationResolver(candidatesByQuery: ["Innsbruck, Austria": [innsbruck]])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(
                intent: makeIntent(
                    rawPrompt: prompt,
                    routeType: .loop,
                    start: "Innsbruck, Austria",
                    end: nil,
                    distance: 10
                )
            ),
            locationResolver: resolver,
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        XCTAssertEqual(router.intents.count, 1)
        XCTAssertEqual(router.intents.first?.start, innsbruck.coordinate)
        XCTAssertEqual(resolver.contexts.first?.explicitCountryCode, "AT")
        XCTAssertNil(resolver.contexts.first?.preferredCoordinate)
    }

    func testConfirmedForestParkingIsTheOnlyCoordinateSentToTheRouter() async throws {
        let prompt = "5 km Rundwanderung im Tiergarten, Lüneburg"
        let provider = HikingStartFixture()
        provider.areas = [LocationCandidate(
            id: "area", name: "Tiergarten", displayName: "Tiergarten, Deutsch Evern",
            coordinate: Coordinate(latitude: 53.2075865, longitude: 10.4267127),
            semanticKind: .park, provider: .appleGeocoder
        )]
        let entry = LocationCandidate(
            id: "entry", name: "Waldparkplatz", displayName: "Waldparkplatz, Lüneburg",
            coordinate: Coordinate(latitude: 53.208614, longitude: 10.414929),
            semanticKind: .landmark, provider: .appleGeocoder
        )
        provider.entries = [entry]
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                rawPrompt: prompt, routeType: .loop, start: "Tiergarten, Lüneburg", end: nil, distance: 5
            )),
            locationResolver: LocationResolutionService(provider: provider),
            routingCoordinator: router
        )
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        XCTAssertTrue(router.intents.isEmpty)
        XCTAssertEqual(viewModel.currentClarification?.locationCandidates, [entry])
        viewModel.submitClarification(.locationCandidate(entry))
        await viewModel.generate()
        XCTAssertEqual(router.intents.map(\.start), [entry.coordinate])
        XCTAssertEqual(provider.checks, 1)
    }

    func testAmbiguousCandidateChoiceDeterministicallyResumesRouting() async throws {
        let prompt = "Wanderung bei Neustadt"
        let first = locationCandidate(
            id: "neustadt-one",
            name: "Neustadt",
            displayName: "Neustadt, Rhineland-Palatinate, Germany",
            coordinate: Coordinate(latitude: 49.35, longitude: 8.15),
            rank: 0
        )
        let selected = locationCandidate(
            id: "neustadt-two",
            name: "Neustadt",
            displayName: "Neustadt, Lower Saxony, Germany",
            coordinate: Coordinate(latitude: 52.50, longitude: 9.46),
            rank: 1
        )
        let resolver = PolicyLocationResolver(candidatesByQuery: ["Neustadt": [first, selected]])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(
                intent: makeIntent(
                    rawPrompt: prompt,
                    routeType: .loop,
                    start: "Neustadt",
                    end: nil,
                    distance: 10
                )
            ),
            locationResolver: resolver,
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        let clarification = try XCTUnwrap(viewModel.currentClarification)
        XCTAssertEqual(clarification.locationCandidates.map(\.id), [first.id, selected.id])
        XCTAssertEqual(router.intents.count, 0)

        viewModel.submitClarification(.locationCandidate(selected))
        await viewModel.generate()

        XCTAssertEqual(router.intents.count, 1)
        XCTAssertEqual(router.intents.first?.start, selected.coordinate)
        XCTAssertEqual(resolver.contexts.count, 1, "An explicit candidate must not be silently re-geocoded.")
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("Selected location should resume the existing routing pipeline.")
        }
    }

    func testDestinationResolutionUsesResolvedStartOnlyAsSoftHint() async {
        let prompt = "Plan a hike from Ilsenburg to Schierke."
        let ilsenburg = locationCandidate(
            id: "ilsenburg",
            name: "Ilsenburg",
            displayName: "Ilsenburg, Saxony-Anhalt, Germany",
            coordinate: start
        )
        let schierke = locationCandidate(
            id: "schierke",
            name: "Schierke",
            displayName: "Schierke, Saxony-Anhalt, Germany",
            coordinate: end
        )
        let resolver = PolicyLocationResolver(
            candidatesByQuery: ["Ilsenburg": [ilsenburg], "Schierke": [schierke]]
        )
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(rawPrompt: prompt)),
            locationResolver: resolver,
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        XCTAssertEqual(resolver.contexts.count, 2)
        XCTAssertNil(resolver.contexts[0].preferredCoordinate)
        XCTAssertEqual(resolver.contexts[1].requestedField, .endLocationQuery)
        XCTAssertEqual(resolver.contexts[1].preferredCoordinate, start)
        XCTAssertEqual(router.intents.first?.end, end)
    }

    func testRoutingRetryPreservesExplicitCandidateChoice() async throws {
        let prompt = "Wanderung bei Neustadt"
        let first = locationCandidate(
            id: "neustadt-one",
            name: "Neustadt",
            displayName: "Neustadt, Rhineland-Palatinate, Germany",
            coordinate: Coordinate(latitude: 49.35, longitude: 8.15),
            rank: 0
        )
        let selected = locationCandidate(
            id: "neustadt-two",
            name: "Neustadt",
            displayName: "Neustadt, Lower Saxony, Germany",
            coordinate: Coordinate(latitude: 52.50, longitude: 9.46),
            rank: 1
        )
        let resolver = PolicyLocationResolver(candidatesByQuery: ["Neustadt": [first, selected]])
        let router = StubRoutingCoordinator(
            results: [
                .failure(GraphHopperError.network(message: "offline")),
                .success(
                    RoutingResult(
                        suggestions: RouteSuggestionNormalizer.suggestions(
                            from: [verifiedRoute(routeType: .loop)]
                        ),
                        notice: nil
                    )
                )
            ]
        )
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(
                intent: makeIntent(
                    rawPrompt: prompt,
                    routeType: .loop,
                    start: "Neustadt",
                    end: nil
                )
            ),
            locationResolver: resolver,
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        viewModel.submitClarification(.locationCandidate(selected))
        await viewModel.generate()

        guard case let .recoverableError(recovery) = viewModel.state else {
            return XCTFail("First routing attempt should fail recoverably.")
        }
        XCTAssertEqual(recovery.preparedAttempt?.selectedLocations[.startLocationQuery], selected)

        viewModel.retryGeneration()
        await viewModel.generate()

        XCTAssertEqual(router.intents.count, 2)
        XCTAssertTrue(router.intents.allSatisfy { $0.start == selected.coordinate })
        XCTAssertEqual(resolver.contexts.count, 1, "Retry must reuse the explicit location choice.")
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("Retry should finish with the preserved location.")
        }
    }

    func testNoRoutesRetryPreservesExplicitCandidateChoice() async throws {
        let prompt = "Wanderung bei Neustadt"
        let first = locationCandidate(
            id: "neustadt-one",
            name: "Neustadt",
            displayName: "Neustadt, Rhineland-Palatinate, Germany",
            coordinate: Coordinate(latitude: 49.35, longitude: 8.15),
            rank: 0
        )
        let selected = locationCandidate(
            id: "neustadt-two",
            name: "Neustadt",
            displayName: "Neustadt, Lower Saxony, Germany",
            coordinate: Coordinate(latitude: 52.50, longitude: 9.46),
            rank: 1
        )
        let resolver = PolicyLocationResolver(candidatesByQuery: ["Neustadt": [first, selected]])
        let router = StubRoutingCoordinator(
            results: [
                .success(RoutingResult(suggestions: [], notice: nil)),
                .success(
                    RoutingResult(
                        suggestions: RouteSuggestionNormalizer.suggestions(
                            from: [verifiedRoute(routeType: .loop)]
                        ),
                        notice: nil
                    )
                )
            ]
        )
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(
                intent: makeIntent(
                    rawPrompt: prompt,
                    routeType: .loop,
                    start: "Neustadt",
                    end: nil
                )
            ),
            locationResolver: resolver,
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        viewModel.submitClarification(.locationCandidate(selected))
        await viewModel.generate()

        guard case let .noRoutes(recovery) = viewModel.state else {
            return XCTFail("The first routing result should expose no-route recovery.")
        }
        XCTAssertEqual(recovery.preparedAttempt?.selectedLocations[.startLocationQuery], selected)

        viewModel.retryGeneration()
        await viewModel.generate()

        XCTAssertEqual(router.intents.count, 2)
        XCTAssertTrue(router.intents.allSatisfy { $0.start == selected.coordinate })
        XCTAssertEqual(resolver.contexts.count, 1, "No-route retry must reuse the explicit location choice.")
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("No-route retry should finish with the preserved location.")
        }
    }

    func testPersonalIdeaKeepsChosenPlaceSeparateFromPreferences() async throws {
        let idea = try XCTUnwrap(PlanIdea.personal(profile: HikingPreferenceProfileV1(
            defaultActivity: .hiking, comfortableOuting: .distanceKilometers(minimum: 10, maximum: 14),
            preferredRouteShape: .loop, requestedExperiences: [.forest, .lakes]
        ), language: .german))
        var draft = idea.draft
        XCTAssertTrue(draft.needsPlace)
        draft.startPlace = "  Salzburg  "
        let parsed = try await LocalIntentParsingProvider().parseIntent(rawPrompt: draft.prompt(here: "", language: .german))
        XCTAssertEqual(parsed.startLocationQuery, "Salzburg")
        XCTAssertEqual(parsed.routeType, .loop)
        XCTAssertEqual(parsed.targetDistanceKm, 12)
        XCTAssertTrue(parsed.desiredFeatures.contains(.forest))
    }

    func testEveryHomeExampleUsesTheSameRealCoordinator() async {
        let coordinates = [
            "Ilsenburg": start,
            "Schierke": end,
            "Lüneburg": Coordinate(latitude: 53.2487, longitude: 10.4079),
            "Amelinghausen": Coordinate(latitude: 53.1305, longitude: 10.2147)
        ]

        for example in PlanIdea.standard(language: .english) where example.draft.shape != .multiDay {
            let matchingRoute: TrailRoute
            switch example.id {
            case "loop":
                matchingRoute = verifiedRoute(routeType: .loop)
            case "pointToPoint":
                matchingRoute = verifiedRoute(routeType: .pointToPoint)
            case "trailRun":
                matchingRoute = verifiedRoute(activity: .trailRunning, routeType: .loop)
            case "bike":
                matchingRoute = verifiedRoute(activity: .biking, routeType: .pointToPoint)
            default:
                XCTFail("Add a semantically matching fixture for \(example.id).")
                continue
            }
            let router = StubRoutingCoordinator(route: matchingRoute)
            let viewModel = makeViewModel(
                geocodingService: StubGeocodingService(coordinates: coordinates),
                routingCoordinator: router
            )

            var draft = example.draft
            XCTAssertTrue(draft.needsPlace)
            draft.startPlace = "Ilsenburg"
            XCTAssertFalse(draft.needsPlace)
            draft.destination = "Schierke"
            let prompt = draft.prompt(here: "", language: .english)
            viewModel.startPlanning(prompt: prompt, routeType: draft.shape)
            await viewModel.generate()

            XCTAssertEqual(router.intents.count, 1, "Example did not reach routing: \(example.title)")
            guard case let .suggestionsReady(success) = viewModel.state else {
                XCTFail("Example did not reach verified suggestions: \(example.title)")
                continue
            }
            XCTAssertEqual(success.originalPrompt, prompt)
            XCTAssertTrue(success.suggestions.allSatisfy { $0.route.isVerifiedRoutedResult })
        }
    }

    #if DEBUG
    /// The exact payload the backend sends for go/no-go #22 (pinned by
    /// backend/test/multiDayIntent.test.js), read through the production parsing stack.
    /// `edit` changes the decoded JSON first (for the instructed reading of the same prompt).
    private func goNoGo22Provider(
        edit: (inout [String: Any]) -> Void = { _ in }
    ) throws -> RemoteWithLocalFallbackIntentParsingProvider {
        try backendFixtureProvider("goNoGo22SanitizedIntent.json", edit: edit)
    }

    /// A parse-intent payload the backend test generated from a raw model reading
    /// (backend/test/fixtures/multiDayModelReadings.json), read through the production stack.
    private func backendFixtureProvider(
        _ name: String, edit: (inout [String: Any]) -> Void = { _ in }
    ) throws -> RemoteWithLocalFallbackIntentParsingProvider {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("backend/test/fixtures").appendingPathComponent(name)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        edit(&object)
        let payload = try JSONSerialization.data(withJSONObject: object)
        return RemoteWithLocalFallbackIntentParsingProvider(remoteProvider: RemoteAIIntentParsingProvider(
            baseURL: URL(string: "http://127.0.0.1:3000"),
            authorizer: MultiDayTestAuthorizer(),
            dataLoader: { _ in
                (payload, HTTPURLResponse(url: URL(string: "http://127.0.0.1:3000/api/parse-intent")!,
                                          statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        ))
    }

    /// Go/no-go #22 with the real sanitized backend payload. Session 4's model read it as a loop of
    /// 432 minutes, so the day count meets one-day signals: one question ("Mehrtägige Tour oder
    /// Tagestour?"), then the multi-day flow asks for the start and then the end, refuses an end
    /// that is the start again, keeps the resolved start, and plans the multi-day tour.
    /// "Rennsteig" is never looked up.
    func testTypedMultiDayRequestTakesTheMultiDayFlow() async throws {
        let prompt = "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage"
        // The start resolves once: a refused end keeps it.
        let geocoder = StubGeocodingService(outcomes: [
            "Ilsenburg": [.success(start)], "Ilsenburg Bahnhof": [.success(start)], "Schierke": [.success(end)]
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay))
        let viewModel = makeViewModel(
            geocodingService: geocoder,
            routingCoordinator: router,
            intentParsingProvider: try goNoGo22Provider()
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()

        let choice = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(choice.kind, .tripLength)
        XCTAssertEqual(choice.question, IntentClarificationQuestion.tripLength)
        XCTAssertFalse(viewModel.canPlanOneDayInstead, "The choice itself offers the day route.")
        XCTAssertTrue(geocoder.requests.isEmpty)
        XCTAssertTrue(router.intents.isEmpty)

        viewModel.answerClarification(.tripLength(.multiDay))
        await viewModel.generate()
        let askStart = try XCTUnwrap(viewModel.currentClarification)
        XCTAssertEqual(askStart.question, "Where should the multi-day tour start?")
        XCTAssertEqual(askStart.supportingText, IntentClarificationQuestion.multiDaySupportingText)
        XCTAssertEqual(askStart.kind, .location(.startLocationQuery))
        XCTAssertEqual(askStart.intent.routeType, .multiDay)
        XCTAssertNil(askStart.intent.startLocationQuery, "The Rennsteig is the trail, not a start.")
        // The payload keeps main's start; the backend reports it as a trail endpoint beside it.
        XCTAssertEqual(askStart.intent.understanding?.namedTrails, [])
        XCTAssertEqual(askStart.intent.understanding?.trailEndpoints, ["Rennsteig"])
        XCTAssertTrue(viewModel.canPlanOneDayInstead)
        XCTAssertTrue(geocoder.requests.isEmpty, "No street called Rennsteig is looked up.")
        // A late second tap on the choice row changes nothing.
        viewModel.answerClarification(.tripLength(.dayRoute))
        XCTAssertEqual(viewModel.currentClarification?.id, askStart.id)
        XCTAssertEqual(viewModel.currentClarification?.intent.routeType, .multiDay)

        viewModel.answerClarification(.text("Ilsenburg"))
        let askEnd = try XCTUnwrap(viewModel.currentClarification)
        XCTAssertEqual(askEnd.question, "Where should the multi-day tour end?")
        XCTAssertEqual(askEnd.kind, .location(.endLocationQuery))
        XCTAssertEqual(askEnd.intent.startLocationQuery, "Ilsenburg", "The end question shows the start already given.")

        // The same place again is refused with a clear message, before any lookup.
        viewModel.answerClarification(.text("ilsenburg "))
        let askAgain = try XCTUnwrap(viewModel.currentClarification)
        XCTAssertEqual(askAgain.question, "Where should the multi-day tour end?")
        XCTAssertEqual(askAgain.supportingText, IntentClarificationQuestion.multiDaySameEnd)
        XCTAssertNotEqual(askAgain.id, askEnd.id, "A fresh answer field.")
        XCTAssertTrue(geocoder.requests.isEmpty)

        // A different name that resolves within 250 m of the start is asked again too; the
        // resolved start stays and only the end is cleared.
        viewModel.answerClarification(.text("Ilsenburg Bahnhof"))
        await viewModel.generate()
        let askAfterLookup = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(askAfterLookup.kind, .location(.endLocationQuery))
        XCTAssertEqual(askAfterLookup.supportingText, IntentClarificationQuestion.multiDaySameEnd)
        XCTAssertEqual(askAfterLookup.preparedAttempt?.selectedLocations[.startLocationQuery]?.coordinate, start)
        XCTAssertNil(askAfterLookup.preparedAttempt?.selectedLocations[.endLocationQuery])
        XCTAssertNil(askAfterLookup.intent.endLocationQuery)
        XCTAssertTrue(router.intents.isEmpty)

        viewModel.answerClarification(.text("Schierke"))
        await viewModel.generate()

        guard case let .suggestionsReady(success) = viewModel.state else {
            return XCTFail("The answered multi-day tour must reach routing, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.count, 1)
        XCTAssertEqual(router.intents.first?.request.routeType, .multiDay)
        XCTAssertEqual(router.intents.first?.start, start)
        XCTAssertEqual(router.intents.first?.end, end)
        XCTAssertNil(router.intents.first?.request.targetDistanceKm, "No loop distance is derived for a multi-day tour.")
        XCTAssertEqual(success.suggestions.first?.route.routeType, .multiDay)
        XCTAssertEqual(geocoder.requests.map(\.query), ["Ilsenburg", "Ilsenburg Bahnhof", "Schierke"],
                       "The start is resolved once; Rennsteig never.")
    }

    /// #22 as the updated instruction reads it (no route shape, no time): no one-day signal, so the
    /// multi-day flow starts at once with the start question.
    func testGoNoGo22WithoutOneDaySignalsAsksForTheStartAtOnce() async throws {
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay))
        let geocoder = StubGeocodingService(coordinates: [:])
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router,
            intentParsingProvider: try goNoGo22Provider { object in
                object["routeType"] = NSNull()
                object["targetDurationMinutes"] = NSNull()
            }
        )
        viewModel.startPlanning(prompt: "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage")
        await viewModel.generate()
        let askStart = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(askStart.question, "Where should the multi-day tour start?")
        XCTAssertEqual(askStart.intent.routeType, .multiDay)
        XCTAssertTrue(viewModel.canPlanOneDayInstead, "A wrong guess still costs one tap.")
        XCTAssertTrue(geocoder.requests.isEmpty)
    }

    /// "Day route" plans exactly what main plans for the same reading: session 4's loop from
    /// "Rennsteig". Only the multi-day flow treats the trail's name as no place.
    func testGoNoGo22AsADayRoutePlansMainsReading() async throws {
        let geocoder = StubGeocodingService(coordinates: ["Rennsteig": start])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router,
            intentParsingProvider: try goNoGo22Provider()
        )
        viewModel.startPlanning(prompt: "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage")
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.intent.startLocationQuery, "Rennsteig")
        viewModel.answerClarification(.tripLength(.dayRoute))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("The day route plans main's loop, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.request.routeType, .loop)
        XCTAssertEqual(geocoder.requests.map(\.query), ["Rennsteig"], "Main's reading, unchanged.")
        XCTAssertFalse(viewModel.canPlanOneDayInstead)
    }

    /// Review finding: "We'll be in New York for 3 days … starting at the High Line". The same
    /// backend payload (main's reading plus `durationDays`/`trailEndpoints`) keeps the start for
    /// "Day route", and only "Multi-day tour" treats the trail-only start as missing.
    func testTheHighLineDayRouteKeepsItsStartAndOnlyTheTourAsksForOne() async throws {
        let prompt = "We'll be in New York for 3 days. Plan a 12 km loop starting at the High Line."
        let geocoder = StubGeocodingService(coordinates: ["High Line": start])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router,
            intentParsingProvider: try backendFixtureProvider("highLineSanitizedIntent.json")
        )
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        let choice = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(choice.kind, .tripLength, "A 12 km loop next to a day count: one question.")
        XCTAssertEqual(choice.intent.startLocationQuery, "High Line")

        viewModel.answerClarification(.tripLength(.dayRoute))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("The day route plans main's loop from the High Line, got \(viewModel.state)")
        }
        XCTAssertEqual(geocoder.requests.map(\.query), ["High Line"])
        XCTAssertEqual(router.intents.first?.start, start)
        XCTAssertEqual(router.intents.first?.request.routeType, .loop)
        XCTAssertEqual(router.intents.first?.request.targetDistanceKm, 12)

        let tourGeocoder = StubGeocodingService(coordinates: ["High Line": start])
        let tour = makeViewModel(
            geocodingService: tourGeocoder,
            routingCoordinator: StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay)),
            intentParsingProvider: try backendFixtureProvider("highLineSanitizedIntent.json")
        )
        tour.startPlanning(prompt: prompt)
        await tour.generate()
        tour.answerClarification(.tripLength(.multiDay))
        await tour.generate()
        let askStart = try XCTUnwrap(tour.currentClarification, "Got \(tour.state)")
        XCTAssertEqual(askStart.question, "Where should the multi-day tour start?")
        XCTAssertEqual(askStart.intent.routeType, .multiDay)
        XCTAssertNil(askStart.intent.startLocationQuery, "A trail-only start is no place for the tour.")
        XCTAssertTrue(tourGeocoder.requests.isEmpty)
    }

    /// #22 declined as a tour after giving a start: the one-day reading plans from that start.
    func testGoNoGo22CanBecomeAOneDayRouteFromTheGivenStart() async throws {
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router, intentParsingProvider: try goNoGo22Provider()
        )
        viewModel.startPlanning(prompt: "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage")
        await viewModel.generate()
        viewModel.answerClarification(.tripLength(.multiDay))
        viewModel.answerClarification(.text("Ilsenburg"))
        XCTAssertEqual(viewModel.currentClarification?.question, "Where should the multi-day tour end?")
        XCTAssertTrue(viewModel.canPlanOneDayInstead)

        viewModel.planOneDayInstead()
        await viewModel.generate()

        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("The one-day reading must plan from the given start, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.request.routeType, .loop)
        XCTAssertEqual(geocoder.requests.map(\.query), ["Ilsenburg"])
    }

    /// Follow-up: "Plan a one-day route instead" after the start already resolved keeps that
    /// resolved place, not only its words: it is not looked up again (one outcome only).
    func testGoNoGo22OneDayInsteadKeepsTheResolvedStart() async throws {
        let geocoder = StubGeocodingService(outcomes: [
            "Ilsenburg": [.success(start)], "Ilsenburg Bahnhof": [.success(start)]
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router, intentParsingProvider: try goNoGo22Provider()
        )
        viewModel.startPlanning(prompt: "Mehrtägige Wanderung auf dem Rennsteig, 3 Tage")
        await viewModel.generate()
        viewModel.answerClarification(.tripLength(.multiDay))
        viewModel.answerClarification(.text("Ilsenburg"))
        viewModel.answerClarification(.text("Ilsenburg Bahnhof"))
        await viewModel.generate()
        let refused = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(refused.supportingText, IntentClarificationQuestion.multiDaySameEnd)
        XCTAssertEqual(refused.preparedAttempt?.selectedLocations[.startLocationQuery]?.coordinate, start)
        XCTAssertTrue(viewModel.canPlanOneDayInstead)

        viewModel.planOneDayInstead()
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("The one-day route must plan from the resolved start, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.request.routeType, .loop)
        XCTAssertEqual(router.intents.first?.start, start)
        XCTAssertEqual(geocoder.requests.map(\.query), ["Ilsenburg", "Ilsenburg Bahnhof"],
                       "Neither the start nor the trail is looked up again.")
    }
    #endif

    /// A start picked from a list of matching places survives an end refused for being the same
    /// place: the list is not shown again and the picked place is not looked up again.
    func testARefusedMultiDayEndKeepsAStartPickedFromCandidates() async throws {
        let prompt = "3 Tage von Neustadt nach Neustadt Süd wandern"
        let first = locationCandidate(id: "neustadt-one", name: "Neustadt",
                                      displayName: "Neustadt, Rhineland-Palatinate, Germany",
                                      coordinate: Coordinate(latitude: 49.35, longitude: 8.15), rank: 0)
        let picked = locationCandidate(id: "neustadt-two", name: "Neustadt",
                                       displayName: "Neustadt, Lower Saxony, Germany",
                                       coordinate: Coordinate(latitude: 52.50, longitude: 9.46), rank: 1)
        let sameSpot = locationCandidate(id: "neustadt-sued", name: "Neustadt Süd",
                                         displayName: "Neustadt Süd, Lower Saxony, Germany",
                                         coordinate: Coordinate(latitude: 52.5005, longitude: 9.4605))
        let realEnd = locationCandidate(id: "wunstorf", name: "Wunstorf", displayName: "Wunstorf, Lower Saxony, Germany",
                                        coordinate: Coordinate(latitude: 52.42, longitude: 9.43))
        let resolver = PolicyLocationResolver(candidatesByQuery: [
            "Neustadt": [first, picked], "Neustadt Süd": [sameSpot], "Wunstorf": [realEnd]
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay))
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                rawPrompt: prompt, routeType: .pointToPoint, start: "Neustadt", end: "Neustadt Süd",
                understanding: IntentUnderstanding(requestedDays: 3)
            )),
            locationResolver: resolver,
            routingCoordinator: router
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        let pickStart = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(pickStart.intent.routeType, .multiDay)
        XCTAssertEqual(pickStart.locationCandidates.map(\.id), [first.id, picked.id])

        viewModel.submitClarification(.locationCandidate(picked))
        await viewModel.generate()
        let askEnd = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(askEnd.kind, .location(.endLocationQuery))
        XCTAssertEqual(askEnd.supportingText, IntentClarificationQuestion.multiDaySameEnd)
        XCTAssertEqual(askEnd.preparedAttempt?.selectedLocations[.startLocationQuery]?.id, picked.id)
        XCTAssertNil(askEnd.intent.endLocationQuery)

        viewModel.submitClarification(.text("Wunstorf"))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("The tour must plan from the picked start, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.start, picked.coordinate)
        XCTAssertEqual(router.intents.first?.end, realEnd.coordinate)
        XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd", "Wunstorf"],
                       "The picked start is never looked up again.")
    }

    private struct NeustadtPlaces {
        let first: LocationCandidate
        let picked: LocationCandidate
        let sameSpot: LocationCandidate
        let realEnd: LocationCandidate
    }

    private func neustadtPlaces() -> NeustadtPlaces {
        NeustadtPlaces(
            first: locationCandidate(id: "neustadt-one", name: "Neustadt",
                                     displayName: "Neustadt, Rhineland-Palatinate, Germany",
                                     coordinate: Coordinate(latitude: 49.35, longitude: 8.15), rank: 0),
            picked: locationCandidate(id: "neustadt-two", name: "Neustadt",
                                      displayName: "Neustadt, Lower Saxony, Germany",
                                      coordinate: Coordinate(latitude: 52.50, longitude: 9.46), rank: 1),
            sameSpot: locationCandidate(id: "neustadt-sued", name: "Neustadt Süd",
                                        displayName: "Neustadt Süd, Lower Saxony, Germany",
                                        coordinate: Coordinate(latitude: 52.5005, longitude: 9.4605)),
            realEnd: locationCandidate(id: "wunstorf", name: "Wunstorf", displayName: "Wunstorf, Lower Saxony, Germany",
                                       coordinate: Coordinate(latitude: 52.42, longitude: 9.43))
        )
    }

    /// Picks the start from the matching places and lets the end resolve within 250 m of it, so
    /// the end question is back with the picked start kept.
    private func refusedMultiDayEnd(
        resolver: PolicyLocationResolver, router: StubRoutingCoordinator, places: NeustadtPlaces
    ) async throws -> PlannerViewModel {
        let prompt = "3 Tage von Neustadt nach Neustadt Süd wandern"
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                rawPrompt: prompt, routeType: .pointToPoint, start: "Neustadt", end: "Neustadt Süd",
                understanding: IntentUnderstanding(requestedDays: 3)
            )),
            locationResolver: resolver,
            routingCoordinator: router
        )
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        viewModel.submitClarification(.locationCandidate(places.picked))
        await viewModel.generate()
        let refused = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(refused.supportingText, IntentClarificationQuestion.multiDaySameEnd)
        return viewModel
    }

    /// Review finding: Cancel on the refused-end question, then Try again, used to look the
    /// refused end up again. Now the end question comes back with the picked start kept, and only
    /// a new end that passes validation resumes routing.
    func testCancelThenTryAgainAfterARefusedMultiDayEndAsksForTheEndAgain() async throws {
        let places = neustadtPlaces()
        let resolver = PolicyLocationResolver(candidatesByQuery: [
            "Neustadt": [places.first, places.picked], "Neustadt Süd": [places.sameSpot], "Wunstorf": [places.realEnd]
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay))
        let viewModel = try await refusedMultiDayEnd(resolver: resolver, router: router, places: places)

        for _ in 0..<2 {
            viewModel.cancelGeneration()
            guard case .cancelled = viewModel.state else {
                return XCTFail("Cancel must stop at the cancelled state, got \(viewModel.state)")
            }
            viewModel.retryGeneration()
            await viewModel.generate()
            let again = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
            XCTAssertEqual(again.kind, .location(.endLocationQuery))
            XCTAssertEqual(again.question, IntentClarificationQuestion.multiDayEnd)
            XCTAssertEqual(again.supportingText, IntentClarificationQuestion.multiDaySameEnd)
            XCTAssertEqual(again.intent.startLocationQuery, "Neustadt")
            XCTAssertNil(again.intent.endLocationQuery)
            XCTAssertEqual(again.preparedAttempt?.selectedLocations[.startLocationQuery]?.id, places.picked.id)
            XCTAssertNil(again.preparedAttempt?.selectedLocations[.endLocationQuery])
            XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd"],
                           "The refused end is never looked up again.")
            XCTAssertTrue(router.intents.isEmpty)
        }

        viewModel.submitClarification(.text("Wunstorf"))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("A new end plans the tour from the picked start, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.start, places.picked.coordinate)
        XCTAssertEqual(router.intents.first?.end, places.realEnd.coordinate)
        XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd", "Wunstorf"])
    }

    /// A new end whose lookup fails stops with an error; each Try again looks up only that end,
    /// once, and stops again. Neither the picked start nor the refused end is looked up.
    func testAFailingLookupForANewMultiDayEndNeverLoops() async throws {
        let places = neustadtPlaces()
        let resolver = PolicyLocationResolver(candidatesByQuery: [
            "Neustadt": [places.first, places.picked], "Neustadt Süd": [places.sameSpot]
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay))
        let viewModel = try await refusedMultiDayEnd(resolver: resolver, router: router, places: places)

        viewModel.submitClarification(.text("Nirgendwo"))
        await viewModel.generate()
        guard case .recoverableError = viewModel.state else {
            return XCTFail("A failing lookup stops with an error, got \(viewModel.state)")
        }
        XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd", "Nirgendwo"])

        viewModel.retryGeneration()
        await viewModel.generate()
        guard case .recoverableError = viewModel.state else {
            return XCTFail("Retrying the failing lookup stops again, got \(viewModel.state)")
        }
        XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd", "Nirgendwo", "Nirgendwo"])
        XCTAssertTrue(router.intents.isEmpty)
    }

    /// Follow-up: "Plan a one-day route instead" keeps a start picked from the matching places,
    /// also through the one-day reading's own end question.
    func testOneDayInsteadKeepsAStartPickedFromCandidates() async throws {
        let prompt = "Mehrtägige Wanderung ab Neustadt"
        let places = neustadtPlaces()
        let resolver = PolicyLocationResolver(candidatesByQuery: [
            "Neustadt": [places.first, places.picked], "Neustadt Süd": [places.sameSpot], "Wunstorf": [places.realEnd]
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                rawPrompt: prompt, routeType: .pointToPoint, start: "Neustadt", end: nil,
                understanding: IntentUnderstanding(requestedDays: 2)
            )),
            locationResolver: resolver,
            routingCoordinator: router
        )
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.question, IntentClarificationQuestion.multiDayEnd)
        viewModel.submitClarification(.text("Neustadt Süd"))
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.locationCandidates.map(\.id), [places.first.id, places.picked.id])
        viewModel.submitClarification(.locationCandidate(places.picked))
        await viewModel.generate()
        let refused = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(refused.supportingText, IntentClarificationQuestion.multiDaySameEnd)
        XCTAssertTrue(viewModel.canPlanOneDayInstead)

        viewModel.planOneDayInstead()
        await viewModel.generate()
        // Main's reading: a route to a destination without one, so main's end question.
        let askEnd = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(askEnd.question, IntentClarificationQuestion.missingEnd)
        XCTAssertEqual(askEnd.intent.routeType, .pointToPoint)
        XCTAssertEqual(askEnd.retainedSelections[.startLocationQuery]?.id, places.picked.id)

        viewModel.submitClarification(.text("Wunstorf"))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("The one-day route must plan from the picked start, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.request.routeType, .pointToPoint)
        XCTAssertEqual(router.intents.first?.start, places.picked.coordinate)
        XCTAssertEqual(router.intents.first?.end, places.realEnd.coordinate)
        XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd", "Wunstorf"],
                       "The picked start is never looked up again.")
    }

    /// Review finding: after "Plan a one-day route instead", Cancel → Try again on the day route's
    /// end question used to read the prompt anew and offer the matching places for the start
    /// again. Now the end question returns with the picked start kept and nothing looked up.
    func testCancelThenTryAgainOnTheOneDayEndQuestionKeepsThePickedStart() async throws {
        let prompt = "Mehrtägige Wanderung ab Neustadt"
        let places = neustadtPlaces()
        let resolver = PolicyLocationResolver(candidatesByQuery: [
            "Neustadt": [places.first, places.picked], "Neustadt Süd": [places.sameSpot], "Wunstorf": [places.realEnd]
        ])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                rawPrompt: prompt, routeType: .pointToPoint, start: "Neustadt", end: nil,
                understanding: IntentUnderstanding(requestedDays: 2)
            )),
            locationResolver: resolver,
            routingCoordinator: router
        )
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        viewModel.submitClarification(.text("Neustadt Süd"))
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.locationCandidates.map(\.id), [places.first.id, places.picked.id])
        viewModel.submitClarification(.locationCandidate(places.picked))
        await viewModel.generate()
        XCTAssertTrue(viewModel.canPlanOneDayInstead)
        viewModel.planOneDayInstead()
        await viewModel.generate()
        let askEnd = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(askEnd.question, IntentClarificationQuestion.missingEnd)
        XCTAssertEqual(askEnd.retainedSelections[.startLocationQuery]?.id, places.picked.id)

        for _ in 0..<2 {
            viewModel.cancelGeneration()
            guard case .cancelled = viewModel.state else {
                return XCTFail("Cancel must stop at the cancelled state, got \(viewModel.state)")
            }
            viewModel.retryGeneration()
            await viewModel.generate()
            let again = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
            XCTAssertEqual(again.kind, .location(.endLocationQuery))
            XCTAssertEqual(again.question, IntentClarificationQuestion.missingEnd)
            XCTAssertEqual(again.intent.routeType, .pointToPoint)
            XCTAssertEqual(again.intent.startLocationQuery, "Neustadt")
            XCTAssertTrue(again.locationCandidates.isEmpty, "The matching places are not offered again.")
            XCTAssertEqual(again.retainedSelections[.startLocationQuery]?.id, places.picked.id)
            XCTAssertNotEqual(again.id, askEnd.id, "A fresh answer field.")
            XCTAssertFalse(viewModel.canPlanOneDayInstead)
            XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd"],
                           "The picked start is not looked up again.")
            XCTAssertTrue(router.intents.isEmpty)
        }

        viewModel.submitClarification(.text("Wunstorf"))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("A new end plans the one-day route from the picked start, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.request.routeType, .pointToPoint)
        XCTAssertEqual(router.intents.first?.start, places.picked.coordinate)
        XCTAssertEqual(router.intents.first?.end, places.realEnd.coordinate)
        XCTAssertEqual(resolver.contexts.map(\.originalQuery), ["Neustadt", "Neustadt Süd", "Wunstorf"])
    }

    /// A day count next to a loop and a distance asks once; "Day route" plans main's loop.
    func testADayCountWithOneDaySignalsAsksOnceAndDayRoutePlansAsBefore() async throws {
        let prompt = "I did a 3-day hike last week, give me an 8 km loop from Ilsenburg"
        let reading = makeIntent(
            rawPrompt: prompt, routeType: .loop, end: nil, distance: 8,
            understanding: IntentUnderstanding(requestedDays: 3)
        )
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .loop))
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: reading)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.kind, .tripLength)
        XCTAssertTrue(geocoder.requests.isEmpty)

        viewModel.answerClarification(.tripLength(.dayRoute))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("The day route must plan as on main, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.request.routeType, .loop)
        XCTAssertEqual(router.intents.first?.request.targetDistanceKm, 8)
    }

    /// Without a remote reading, the narrow local words only ever ask.
    func testTheLocalReadingOnlyAsks() async throws {
        let prompt = "3-tägige Wanderung von Ilsenburg nach Schierke"
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start, "Schierke": end])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay))
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                rawPrompt: prompt, parserSource: .localRuleBased, routeType: .pointToPoint
            ))
        )
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.kind, .tripLength)
        viewModel.answerClarification(.tripLength(.multiDay))
        await viewModel.generate()
        guard case .suggestionsReady = viewModel.state else {
            return XCTFail("Start and end were typed: the tour plans at once, got \(viewModel.state)")
        }
        XCTAssertEqual(router.intents.first?.request.routeType, .multiDay)
    }

    func testAnAutomaticMultiDayQuestionCanPlanTheOneDayRouteInstead() async throws {
        let prompt = "Mehrtägige Wanderung ab Ilsenburg"
        let reading = makeIntent(
            rawPrompt: prompt, routeType: .pointToPoint, end: nil,
            understanding: IntentUnderstanding(requestedDays: 2)
        )
        let geocoder = StubGeocodingService(coordinates: ["Ilsenburg": start])
        let router = StubRoutingCoordinator(route: verifiedRoute(routeType: .pointToPoint))
        let viewModel = makeViewModel(
            geocodingService: geocoder, routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: reading)
        )

        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        let askEnd = try XCTUnwrap(viewModel.currentClarification)
        XCTAssertEqual(askEnd.question, "Where should the multi-day tour end?")
        XCTAssertTrue(viewModel.canPlanOneDayInstead)

        viewModel.planOneDayInstead()
        await viewModel.generate()

        // Main's reading: a route to a destination without one, so main's end question.
        let ask = try XCTUnwrap(viewModel.currentClarification, "Got \(viewModel.state)")
        XCTAssertEqual(ask.intent.routeType, .pointToPoint)
        XCTAssertEqual(ask.question, IntentClarificationQuestion.missingEnd)
        XCTAssertFalse(viewModel.canPlanOneDayInstead)
        XCTAssertTrue(router.intents.isEmpty)
    }

    /// "Day route" reaches research with the plain no-overnight wording, so the backend does not
    /// look for places to stay because the words said "3 Tage".
    func testADayRouteChoiceTellsResearchNoOvernightStay() async throws {
        let prompt = "3 Tage Urlaub, heute eine 12 km Runde ab Ilsenburg"
        let reading = makeIntent(
            rawPrompt: prompt, routeType: .loop, end: nil, distance: 12,
            understanding: IntentUnderstanding(requestedDays: 3)
        )
        let research = PromptCapturingResearchClient()
        let viewModel = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: reading),
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: StubRoutingCoordinator(route: verifiedRoute(routeType: .loop)),
            dynamicResearchClient: research,
            researchFeatureAvailable: { false }
        )
        viewModel.interfaceLanguage = .german
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.kind, .tripLength)
        viewModel.answerClarification(.tripLength(.dayRoute))
        await viewModel.generate()
        XCTAssertEqual(research.prompts, [prompt + " (ohne Übernachtung)"])

        // The encoded request carries it as the prompt, which every deployed backend accepts.
        let validated = try XCTUnwrap(IntentValidationService().validateResult(reading).validatedIntent)
        let body = try BackendDynamicResearchPlanningClient.requestBody(
            prompt: try XCTUnwrap(research.prompts.first), request: RoutePlanningRequest(validatedIntent: validated),
            start: start, end: nil,
            context: ResearchLedPlanningContext(intent: validated, distanceFromProfile: false, preferencesFromProfile: false),
            language: .german)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["prompt"] as? String, prompt + " (ohne Übernachtung)")
        XCTAssertEqual((object["intent"] as? [String: Any])?["routeType"] as? String, "loop")
        XCTAssertEqual(BackendDynamicResearchPlanningClient.oneDayResearchPrompt("x", language: .english), "x (no overnight stay)")

        // Without that choice the prompt goes as typed (main's behaviour).
        let plain = PromptCapturingResearchClient()
        let unchanged = PlannerViewModel(
            intentParsingProvider: FixedIntentParsingProvider(intent: makeIntent(
                rawPrompt: "12 km Runde ab Ilsenburg", routeType: .loop, end: nil, distance: 12)),
            geocodingService: StubGeocodingService(coordinates: ["Ilsenburg": start]),
            routingCoordinator: StubRoutingCoordinator(route: verifiedRoute(routeType: .loop)),
            dynamicResearchClient: plain,
            researchFeatureAvailable: { false }
        )
        unchanged.startPlanning(prompt: "12 km Runde ab Ilsenburg")
        await unchanged.generate()
        XCTAssertEqual(plain.prompts, ["12 km Runde ab Ilsenburg"])
    }

    func testAPickedMultiDayKindOffersNoOneDayAction() async throws {
        let reading = makeIntent(rawPrompt: "Wanderung ab Ilsenburg", routeType: .loop, end: nil)
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(coordinates: [:]),
            routingCoordinator: StubRoutingCoordinator(route: verifiedRoute(routeType: .multiDay)),
            intentParsingProvider: FixedIntentParsingProvider(intent: reading)
        )
        viewModel.startPlanning(prompt: "Wanderung ab Ilsenburg", routeType: .multiDay)
        await viewModel.generate()
        XCTAssertEqual(viewModel.currentClarification?.question, "Where should the multi-day tour end?")
        XCTAssertFalse(viewModel.canPlanOneDayInstead, "The user picked the kind; nothing to undo.")
    }

    /// A route idea's kind belongs to its own attempt: a
    /// request after Start Over plans with the prompt's own kind again.
    func testARouteIdeaKindDoesNotLeakIntoTheNextRequest() async throws {
        let prompt = "Wanderung von Ilsenburg nach Schierke"
        let reading = makeIntent(rawPrompt: prompt, routeType: .pointToPoint)
        let route = verifiedRoute(routeType: .pointToPoint)
        let success = RoutingResult(suggestions: RouteSuggestionNormalizer.suggestions(from: [route]), notice: nil)
        let router = StubRoutingCoordinator(results: [.success(success), .success(success)])
        let viewModel = makeViewModel(
            geocodingService: StubGeocodingService(outcomes: [
                "Ilsenburg": [.success(start), .success(start)], "Schierke": [.success(end)]
            ]),
            routingCoordinator: router,
            intentParsingProvider: FixedIntentParsingProvider(intent: reading)
        )

        viewModel.startPlanning(prompt: prompt, routeType: .loop)
        await viewModel.generate()
        XCTAssertEqual(router.intents.last?.request.routeType, .loop)

        viewModel.reset()
        viewModel.startPlanning(prompt: prompt)
        await viewModel.generate()
        XCTAssertEqual(router.intents.count, 2)
        XCTAssertEqual(router.intents.last?.request.routeType, .pointToPoint)
    }
}

/// Records the research prompt and stops there: these tests are about what is sent.
private final class PromptCapturingResearchClient: DynamicResearchPlanning, @unchecked Sendable {
    private let lock = NSLock()
    private var captured: [String] = []
    var prompts: [String] { lock.withLock { captured } }

    func plan(prompt: String, request: RoutePlanningRequest, start: Coordinate, end: Coordinate?,
              context: ResearchLedPlanningContext, language: AppLanguage) async throws -> DynamicResearchPlanningResult {
        lock.withLock { captured.append(prompt) }
        throw OutdoorAdventurePlanningClientFailure.unavailable
    }
}

#if DEBUG
private actor MultiDayTestAuthorizer: RouteSessionAuthorizing {
    func authorization(cost: Int) async throws -> RouteSessionAuthorization {
        RouteSessionAuthorization(token: String(repeating: "A", count: 43),
                                  requestID: UUID(uuidString: "00000000-0000-4000-8000-000000000003")!)
    }

    func invalidate(token: String) async {}
}
#endif
