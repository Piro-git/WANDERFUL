import XCTest
@testable import TrailMind

/// The user named only an area or a sight, so research may begin the loop at a better place.
/// A start the user wrote, picked or stands at never moves.
@MainActor
final class OpenRouteStartTests: XCTestCase {
    private let measuredStart = Coordinate(latitude: 57.2, longitude: -4.7)
    /// About 4 km south of where the measured fixture path begins.
    private let town = Coordinate(latitude: 57.164, longitude: -4.7)

    private func start(name: String = "Am Waldrand, Süd", kind: String = "bus_stop", at point: Coordinate? = nil,
                       thereAndBack: Double? = nil) -> [String: Any] {
        let point = point ?? measuredStart
        var raw: [String: Any] = ["id": "osm:node:7", "name": name, "kind": kind,
                                  "coordinate": ["latitude": point.latitude, "longitude": point.longitude],
                                  "source": ["provider": "openstreetmap", "url": "https://www.openstreetmap.org/node/7"]]
        raw["thereAndBackMeters"] = thereAndBack
        return raw
    }

    private var request: RoutePlanningRequest {
        RoutePlanningRequest(routeType: .loop, startQuery: "Musterstadt", endQuery: nil, activityType: .hiking,
                             graphHopperProfile: "foot", targetDistanceKm: nil, targetDurationMinutes: nil,
                             difficulty: nil, desiredFeatures: [.forest])
    }

    private func intent(_ prompt: String, start: String?, region: String? = nil, places: [String] = [],
                        suggestion: String? = nil, features: [DesiredFeature] = [], companions: [IntentUnderstanding.Companion] = []) -> AdventureIntent {
        AdventureIntent(rawPrompt: prompt, parserSource: .remoteAI, confidence: 0.8, activityType: .hiking, routeType: .loop,
                        startLocationQuery: start, endLocationQuery: nil, regionQuery: region, targetDistanceKm: nil,
                        targetDurationMinutes: nil, difficulty: nil, desiredFeatures: features, avoidFeatures: [],
                        understanding: IntentUnderstanding(mustVisitPlaces: places, companions: companions, startSuggestion: suggestion.map {
                            IntentUnderstanding.StartSuggestion(start: $0, end: nil, reason: nil)
                        }))
    }

    private func context(_ intent: AdventureIntent) -> ResearchLedPlanningContext {
        ResearchLedPlanningContext(intent: ValidatedAdventureIntent(intent: PlannerViewModel.applyingStartSuggestion(to: intent)),
                                   distanceFromProfile: false, preferencesFromProfile: false)
    }

    func testOnlyAnOpenStartIsOfferedToResearch() throws {
        func features(_ context: ResearchLedPlanningContext, _ request: RoutePlanningRequest) throws -> [String] {
            let body = try JSONSerialization.jsonObject(with: BackendDynamicResearchPlanningClient.requestBody(
                prompt: "x", request: request, start: town, end: nil, context: context)) as? [String: Any]
            return body?["clientFeatures"] as? [String] ?? []
        }
        let near = context(intent("Waldrunde bei Musterstadt", start: "Musterstadt", region: "Musterstadt"))
        let suggested = context(intent("Runde über den Brocken", start: nil, places: ["Brocken"], suggestion: "Schierke, Harz"))
        let own = context(intent("Waldrunde ab Musterstadt", start: "Musterstadt"))
        let ownInArea = context(intent("Runde im Harz ab Goslar", start: "Goslar", region: "Harz", suggestion: "Schierke, Harz"))
        XCTAssertTrue(try features(near, request).contains("open_start"))
        XCTAssertTrue(try features(suggested, request).contains("open_start"))
        XCTAssertFalse(try features(own, request).contains("open_start"))
        XCTAssertFalse(try features(ownInArea, request).contains("open_start"))
        let stroller = context(intent("Runde bei Musterstadt", start: "Musterstadt", region: "Musterstadt", companions: [.stroller]))
        XCTAssertFalse(try features(stroller, request).contains("open_start"))
        let run = RoutePlanningRequest(routeType: .loop, startQuery: "Musterstadt", endQuery: nil, activityType: .trailRunning,
                                       graphHopperProfile: "foot", targetDistanceKm: nil, targetDurationMinutes: nil,
                                       difficulty: nil, desiredFeatures: [])
        XCTAssertFalse(try features(near, run).contains("open_start"))
    }

    func testTheMeasuredTourMayBeginAtTheChosenStartOnly() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        func validate(_ raw: Any?, places: [String] = [], open: Bool = true) throws -> DynamicResearchPlanningResult {
            var route = try XCTUnwrap(envelope["route"] as? [String: Any])
            route["start"] = raw
            envelope["route"] = route
            var context = context(intent("Waldrunde bei Musterstadt", start: "Musterstadt", region: "Musterstadt", places: places))
            context.startIsOpen = open
            return try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope), request: request,
                start: town, end: nil, context: context, now: WikidataPlanningFixture.now, requiresWebResearch: true, language: .german)
        }
        let result = try validate(start())
        XCTAssertEqual(result.start?.label(.german), "Haltestelle Am Waldrand Süd")
        XCTAssertEqual(result.suggestion.route.location, "Haltestelle Am Waldrand Süd")
        XCTAssertNil(result.closerStart)

        XCTAssertThrowsError(try validate(nil), "The path begins far from the requested start.")
        XCTAssertThrowsError(try validate(start(), open: false), "The user's own start never moves.")
        XCTAssertThrowsError(try validate(start(kind: "castle")))
        XCTAssertThrowsError(try validate(start(at: Coordinate(latitude: 57.19, longitude: -4.7))), "The path has to begin there.")
    }

    func testAStartIsAcceptedNearTheTownOrWithinReachOfTheSight() {
        let near = ResearchRouteStart.maximumDistanceNearTown, sight = ResearchRouteStart.maximumDistanceForSight
        let far = Coordinate(latitude: town.latitude + 0.2, longitude: town.longitude)
        XCTAssertNil(ResearchRouteStart.read(start(at: far), near: town, within: near))
        XCTAssertNotNil(ResearchRouteStart.read(start(at: far), near: town, within: sight))
        for broken in [nil, "x", ["id": "osm:node:7"], start(name: "<b>")] as [Any?] {
            XCTAssertNil(ResearchRouteStart.read(broken, near: town, within: near))
        }
        // A hint needs a long tour and a clearly shorter day.
        let closer = start(name: "Schierke", kind: "village", thereAndBack: 14_900)
        XCTAssertEqual(ResearchRouteStart.readShorter(closer, than: 28_100, near: town)?.name, "Schierke")
        XCTAssertNil(ResearchRouteStart.readShorter(closer, than: 16_000, near: town))
        XCTAssertNil(ResearchRouteStart.readShorter(closer, than: 18_500, near: town))
        XCTAssertNil(ResearchRouteStart.readShorter(start(), than: 28_100, near: town))
    }

    func testAnAnsweredAreaIsReadAgainInsteadOfAskingTwice() async throws {
        let prompt = "Eine Runde über den Brocken"
        let parser = PromptReadingProvider { [self] text in
            text.contains("Harz")
                ? intent(text, start: "Harz", region: "Harz", places: ["Brocken"], suggestion: "Schierke, Harz")
                : intent(text, start: nil, places: ["Brocken"])
        }
        let schierke = candidate("Schierke", at: Coordinate(latitude: 51.7652, longitude: 10.6567))
        let research = MovedStartResearchClient()
        let planner = planner(parser, ["Schierke, Harz": [schierke]], research)
        planner.startPlanning(prompt: prompt)
        await planner.generate()
        XCTAssertNotNil(planner.currentClarification)

        planner.submitClarification(.text("Harz"))
        for _ in 0..<200 where research.starts.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(parser.prompts, [prompt, prompt + ", Harz"])
        XCTAssertEqual(research.starts, [schierke.coordinate])
        XCTAssertEqual(research.openStarts, [true])
        XCTAssertNil(planner.currentClarification)
    }

    func testAnAreaTheRequestAlreadyNamesIsAskedAboutOnce() async throws {
        let prompt = "Eine Runde im Harz"
        let parser = PromptReadingProvider { [self] in intent($0, start: "Harz", region: "Harz") }
        let research = MovedStartResearchClient()
        let planner = planner(parser, [:], research)
        planner.startPlanning(prompt: prompt)
        await planner.generate()
        XCTAssertNotNil(planner.currentClarification)
        XCTAssertEqual(parser.prompts, [prompt])
        XCTAssertNil(PlannerViewModel.prompt("Runde im Härz", naming: "Harz, Deutschland"))
        XCTAssertEqual(PlannerViewModel.prompt("Eine Runde über den Brocken.", naming: " Harz "), "Eine Runde über den Brocken, Harz")
        let around = "3-tägige Wanderung in der Region Sächsische Schweiz mit offenem Ziel"
        XCTAssertEqual(PlannerViewModel.prompt("3-tägige Wanderung ab Sächsische Schweiz mit offenem Ziel", naming: "Sächsische Schweiz"), around)
        XCTAssertNil(PlannerViewModel.prompt(around, naming: "Sächsische Schweiz"), "Reworded once, never again.")
        XCTAssertEqual(PlannerViewModel.prompt("Hiking loop from the Lake District, about 12 km", naming: "Lake District, England"),
                       "Hiking loop in the Lake District area, about 12 km")
        XCTAssertNil(PlannerViewModel.prompt("Runde ab Harzburg", naming: "Harz"), "Another place that only begins the same.")
    }

    func testAnAreaThatEndsLikeACountryIsNotThatCountry() {
        for text in ["Sächsische Schweiz", "Wanderung in der Sächsischen Schweiz", "Schmilka, Sächsische Schweiz", "Fränkische Schweiz", "Holsteinische Schweiz",
                     "Taos, New Mexico", "Newcastle, Northern Ireland", "Saxon Switzerland"] {
            XCTAssertNil(LocationLanguageContext.explicitCountryCode(in: text), text)
        }
        for (text, code) in ["Zermatt, Schweiz": "CH", "Wandern in der Schweiz": "CH", "Sächsische Schweiz, Deutschland": "DE", "Hike in Ireland": "IE", "Oaxaca, Mexico": "MX"] {
            XCTAssertEqual(LocationLanguageContext.explicitCountryCode(in: text), code, text)
        }
    }

    /// The search for "Bad Schandau, Sächsische Schweiz" returned three landing stages and stops,
    /// and the app asked which one was meant.
    func testAPlaceWanderfulSuggestedIsNeverAskedBack() async throws {
        let river = Coordinate(latitude: 50.9172, longitude: 14.1530), market = Coordinate(latitude: 50.9169, longitude: 14.1552)
        let far = Coordinate(latitude: 49.9, longitude: 7.0)
        let stops = ["Bad Schandau Elbkai", "Bad Schandau Elbkai 1", "Bad Schandau Nationalparkbahnhof"].map { candidate($0, at: river) }
        let name = "Bad Schandau, Sächsische Schweiz"
        func settle(_ places: [String: [LocationCandidate]], _ name: String = name, region: String? = "Sächsische Schweiz") async throws -> LocationResolution {
            let planner = planner(PromptReadingProvider { [self] in intent($0, start: nil) }, places, MovedStartResearchClient())
            let context = LocationQueryContext(originalQuery: name, originalPrompt: "3-tägige Wanderung in der Region Sächsische Schweiz",
                                               routeType: .multiDay, activityType: .hiking, requestedField: .startLocationQuery)
            let first = LocationResolutionPolicy.resolve(context: context, candidates: places[name] ?? [])
            if case .resolved = first { XCTFail("The fixture has to be ambiguous.") }
            return try await planner.settleSuggestion(first, for: context, in: region)
        }
        let town = candidate("Bad Schandau", at: market)
        let own = try await settle([name: stops, "Bad Schandau": [town]])
        XCTAssertEqual(own, .resolved(town), "The place itself wins over its stops.")
        let onlyStops = try await settle([name: stops, "Bad Schandau": [candidate("Bad Schandau", at: far)]])
        XCTAssertEqual(onlyStops, .resolved(stops[0]), "A namesake far away is not it.")
        let namesake = LocationCandidate(id: "far", name: "Bad Schandau", displayName: "Bad Schandau", coordinate: far, semanticKind: .settlement, provider: .appleGeocoder)
        let area = LocationCandidate(id: "area", name: "Elbtal", displayName: "Elbtal", coordinate: river, semanticKind: .broadRegion, provider: .appleGeocoder)
        let fromArea = try await settle(["Bad Schandau": [namesake, town], "Elbtal": [area]], region: "Elbtal")
        XCTAssertEqual(fromArea, .resolved(town), "Without any answer the area says where to look.")
        let unique = try await settle(["Bad Schandau": [town]], region: nil)
        XCTAssertEqual(unique, .resolved(town), "One clear place of that name is enough.")
        let nowhere = try await settle(["Bad Schandau": [namesake, town]], region: nil)
        XCTAssertEqual(nowhere, .noResults(query: name), "Without a hint where, one of two is a guess.")
        // The map knows "Kurort Rathen" as "Rathen"; the full name only found a holiday flat.
        let resort = "Kurort Rathen, Sächsische Schweiz", flat = candidate("Ferienwohnung Sächsische Schweiz", at: river), village = candidate("Rathen", at: market)
        let titled = try await settle([resort: [flat], "Kurort Rathen": [village]], resort)
        XCTAssertEqual(titled, .resolved(village))
    }

    func testNearMePlansFromThePhoneUnderTheNameOfThePlace() async throws {
        let prompt = "Wanderung in meiner Nähe, drei Stunden durch den Wald"
        let parser = PromptReadingProvider { [self] in intent($0, start: nil, features: [.forest]) }
        let research = MovedStartResearchClient()
        let phone = PhonePosition(candidate("Ilsenburg", at: town, provider: .deviceLocation))
        let planner = planner(parser, phone, research)
        planner.startPlanning(prompt: prompt)
        await planner.generate()
        XCTAssertNil(planner.currentClarification)
        XCTAssertEqual(research.starts, [town])
        XCTAssertEqual(research.names, ["Ilsenburg"], "Research needs the place, not the words \"Mein Standort\".")
        XCTAssertEqual(research.openStarts, [false], "Where the person stands never moves.")
    }

    func testAFailedPositionAsksOnceMoreWithoutChangingTheRequestAndCanBeTriedAgain() async throws {
        let prompt = "Eine Runde mit Aussicht, 12 km"
        let parser = PromptReadingProvider { [self] in intent($0, start: nil) }
        let research = MovedStartResearchClient()
        let phone = PhonePosition(nil)
        let planner = planner(parser, phone, research)
        planner.interfaceLanguage = .german
        planner.startPlanning(prompt: prompt)
        await planner.generate()
        XCTAssertNotNil(planner.currentClarification)

        let fromHere = CurrentLocationAwareResolver.query(in: .german)
        planner.submitClarification(.text(fromHere))
        for _ in 0..<200 where planner.currentClarification == nil { try await Task.sleep(for: .milliseconds(10)) }
        let question = try XCTUnwrap(planner.currentClarification)
        XCTAssertEqual(question.originalPrompt, prompt, "The wish must not gain the words \"Mein Standort\".")
        XCTAssertEqual(parser.prompts, [prompt])
        XCTAssertEqual(question.germanSupportingText?.hasPrefix("Wanderful kann deinen Standort gerade nicht verwenden."), true)

        phone.start = candidate("Ilsenburg", at: town, provider: .deviceLocation)
        planner.submitClarification(.text(fromHere))
        for _ in 0..<200 where research.starts.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(research.names, ["Ilsenburg"])
        XCTAssertEqual(parser.prompts, [prompt])
    }

    func testReadingThePositionLeavesTimeForThePermissionQuestion() {
        XCTAssertGreaterThanOrEqual(PlannerViewModel.OperationTimeouts.production.currentLocationSeconds, 60)
        XCTAssertEqual(PlannerViewModel.OperationTimeouts.production.geocodingSeconds, 15)
    }

    func testTheResultSaysWhereItBeginsAndOffersACloserStart() async throws {
        let prompt = "Waldrunde bei Musterstadt"
        let parser = PromptReadingProvider { [self] in intent($0, start: "Musterstadt", region: "Musterstadt", features: [.forest]) }
        let research = MovedStartResearchClient()
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var route = try XCTUnwrap(envelope["route"] as? [String: Any])
        route["start"] = start()
        envelope["route"] = route
        let open = context(intent(prompt, start: "Musterstadt", region: "Musterstadt"))
        var result = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope), request: request,
            start: town, end: nil, context: open, now: WikidataPlanningFixture.now, requiresWebResearch: true, language: .german)
        let closer = try XCTUnwrap(ResearchRouteStart.read(start(name: "Schierke", kind: "village", thereAndBack: 14_900), near: town, within: 8_000))
        result.closerStart = closer
        research.result = result
        let planner = planner(parser, ["Musterstadt": [candidate("Musterstadt", at: town)]], research)
        planner.interfaceLanguage = .german
        planner.startPlanning(prompt: prompt)
        await planner.generate()

        guard case let .suggestionsReady(success) = planner.state else { return XCTFail("Expected a tour, got \(planner.state)") }
        XCTAssertEqual(success.startNote, "Start: Haltestelle Am Waldrand Süd. Etwa 4 km von Musterstadt entfernt, damit mehr von der Runde im Wald liegt.")
        XCTAssertEqual(success.understanding?.suggestedStartInUse, "Haltestelle Am Waldrand Süd")
        XCTAssertEqual(success.closerStart, closer)

        // One tap plans the same request from there, without a new search for the place.
        planner.startPlanning(from: closer)
        await planner.generate()
        XCTAssertEqual(parser.prompts.last, prompt + " – aber mit Start in Schierke")
        XCTAssertEqual(research.starts.last, measuredStart)
        XCTAssertEqual(research.openStarts, [true, false])
    }

    func testStartLabelsNameTheKindOfPlaceOnce() throws {
        func label(_ name: String, _ kind: String, _ language: AppLanguage = .german) -> String? {
            ResearchRouteStart.read(start(name: name, kind: kind), near: town, within: 8_000)?.label(language)
        }
        XCTAssertEqual(label("Schierke", "village"), "Schierke")
        XCTAssertEqual(label("Ilsenburg", "station"), "Bahnhof Ilsenburg")
        XCTAssertEqual(label("Bahnhof Ilsenburg", "station"), "Bahnhof Ilsenburg")
        XCTAssertEqual(label("Bürgerhaus Parkplatz", "parking"), "Bürgerhaus Parkplatz")
        XCTAssertEqual(label("Gorge Road Car Park", "parking", .english), "Gorge Road Car Park")
        XCTAssertEqual(label("Heritage Resort", "bus_stop", .english), "Bus stop Heritage Resort")
    }

    private func candidate(_ name: String, at coordinate: Coordinate, provider: LocationProviderSource = .appleGeocoder) -> LocationCandidate {
        LocationCandidate(id: name, name: name, displayName: name, coordinate: coordinate, semanticKind: .settlement, provider: provider)
    }

    private func planner(_ parser: PromptReadingProvider, _ phone: PhonePosition, _ research: MovedStartResearchClient) -> PlannerViewModel {
        PlannerViewModel(intentParsingProvider: parser,
                         locationResolver: CurrentLocationAwareResolver(base: FixtureLocationResolver(places: [:]), makeCurrentLocation: { phone }),
                         dynamicResearchClient: research)
    }

    private func planner(_ parser: PromptReadingProvider, _ places: [String: [LocationCandidate]],
                         _ research: MovedStartResearchClient) -> PlannerViewModel {
        PlannerViewModel(intentParsingProvider: parser, locationResolver: FixtureLocationResolver(places: places), dynamicResearchClient: research)
    }
}

@MainActor
private final class PromptReadingProvider: IntentParsingProvider {
    nonisolated let parserSource: IntentParserSource = .remoteAI
    private let read: (String) -> AdventureIntent
    private(set) var prompts: [String] = []

    init(_ read: @escaping (String) -> AdventureIntent) { self.read = read }

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        prompts.append(rawPrompt)
        return read(rawPrompt)
    }
}

@MainActor
private final class FixtureLocationResolver: LocationResolving {
    private let places: [String: [LocationCandidate]]

    init(places: [String: [LocationCandidate]]) { self.places = places }

    func resolve(_ context: LocationQueryContext) async throws -> LocationResolution {
        LocationResolutionPolicy.resolve(context: context, candidates: places[context.originalQuery] ?? [])
    }
}

@MainActor
private final class PhonePosition: CurrentLocationProviding {
    var start: LocationCandidate?

    init(_ start: LocationCandidate?) { self.start = start }

    func currentStart() async throws -> LocationCandidate {
        guard let start else { throw CurrentLocationError.unavailable }
        return start
    }
}

private final class MovedStartResearchClient: DynamicResearchPlanning, @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [(Coordinate, Bool, String)] = []
    var result: DynamicResearchPlanningResult?
    var starts: [Coordinate] { lock.withLock { asked.map(\.0) } }
    var openStarts: [Bool] { lock.withLock { asked.map(\.1) } }
    var names: [String] { lock.withLock { asked.map(\.2) } }

    func plan(prompt: String, request: RoutePlanningRequest, start: Coordinate, end: Coordinate?,
              context: ResearchLedPlanningContext, language: AppLanguage) async throws -> DynamicResearchPlanningResult {
        lock.withLock { asked.append((start, BackendDynamicResearchPlanningClient.acceptsOpenStart(request, context: context), request.startQuery)) }
        guard let result else { throw OutdoorAdventurePlanningClientFailure.unavailable }
        return result
    }
}
