import XCTest
@testable import TrailMind

@MainActor
final class RouteLocalizedCopyTests: XCTestCase {
    func testRoutingShapingPreferencesFollowInterfaceLanguage() {
        let preferences: [RouteShapingPreference] = [.activityProfile, .targetDistance, .targetDuration, .lowerElevation, .avoidMajorRoads, .reduceRepeatedPath]
        XCTAssertEqual(preferences.map { RouteLocalizedCopy.shapingPreference($0, language: .german) },
                       ["Aktivitätsprofil", "Gewünschte Strecke", "Gewünschte Dauer", "Weniger Höhenmeter", "Hauptstraßen vermeiden", "Wiederholte Wege reduzieren"])
        XCTAssertEqual(preferences.map { RouteLocalizedCopy.shapingPreference($0, language: .english) }, preferences.map(\.label))
    }

    func testRequestedPreferencesUseTypedValuesInBothLanguages() {
        let metadata = RoutePlanningMetadata(routeType: .loop, activityType: .hiking,
            targetDistanceKm: nil, targetDurationMinutes: nil, difficulty: .moderate,
            desiredFeatures: [.viewpoint, .forest, .water, .quiet, .sunset], avoidFeatures: [])
        XCTAssertEqual(RouteLocalizedCopy.requestedPreferences(metadata, language: .german),
                       ["Wünsche: Aussicht, Wald, Wasser, Ruhige Wege, Sonnenuntergang", "Gewünscht: Mittel"])
        XCTAssertEqual(RouteLocalizedCopy.requestedPreferences(metadata, language: .english),
                       ["Preferences: Views, Forest, Water, Quiet route, Sunset", "Requested: Moderate"])
        let empty = RoutePlanningMetadata(routeType: .loop, activityType: .hiking,
            targetDistanceKm: nil, targetDurationMinutes: nil, difficulty: nil,
            desiredFeatures: [], avoidFeatures: [])
        XCTAssertTrue(RouteLocalizedCopy.requestedPreferences(empty, language: .german).isEmpty)
    }

    func testGuidanceAndDetailCopyResolvesInGermanCatalog() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let bundle = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(bundle.localizedString(forKey: "Route complete", value: nil, table: nil), "Route abgeschlossen")
        XCTAssertEqual(bundle.localizedString(forKey: "Requested only", value: nil, table: nil), "Nur als Wunsch angegeben")
        XCTAssertEqual(bundle.localizedString(forKey: "Guest-first planning", value: nil, table: nil), "Planen ohne Anmeldung")
        XCTAssertEqual(bundle.localizedString(
            forKey: "Apple Speech can send captured audio to Apple's servers for processing. Wanderful does not retain raw audio or send it to its own backend.",
            value: nil, table: nil), "Apple Speech kann aufgenommenes Audio zur Verarbeitung an Apple-Server senden. Wanderful speichert kein Rohaudio und sendet es nicht an das eigene Backend.")
        XCTAssertTrue(bundle.localizedString(
            forKey: "Your last reliable position is about %@ from the mapped line. Progress is paused; check the map, local signs, and your surroundings.",
            value: nil, table: nil).contains("%@"))
    }

    func testSafetyNotesAndRouteLabelsResolveInGermanCatalog() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let bundle = try XCTUnwrap(Bundle(path: path))
        let expected = [
            "Review before use": "Vor der Nutzung prüfen",
            "Routing data": "Routendaten",
            "Save route": "Route speichern",
            "Est. time": "Gesch. Zeit",
            "Unpaved": "Unbefestigt",
            "Opens %@": "Öffnet %@",
        ]
        for (key, german) in expected {
            XCTAssertEqual(bundle.localizedString(forKey: key, value: nil, table: nil), german, key)
        }
    }

    func testPlannerMessagesTranslateAndKeepTheUsersPlaceVerbatim() {
        let de = Locale(identifier: "de")
        XCTAssertEqual(
            PlanningLocalizedCopy.string("AI route understanding is unavailable right now. No route was generated. Please try again later.", locale: de),
            "Die KI-Routenanalyse ist gerade nicht verfügbar. Es wurde keine Route erstellt. Bitte versuche es später erneut.")
        XCTAssertEqual(
            PlanningLocalizedCopy.string("Wanderful couldn’t verify the planning result. No extra route search was started.", locale: de),
            "Wanderful konnte das Planungsergebnis nicht prüfen. Es wurde keine zusätzliche Routensuche gestartet.")
        XCTAssertEqual(
            PlanningLocalizedCopy.string("Wanderful couldn’t find “Bad 100% Ort”. Check the spelling or choose a nearby trailhead.", locale: de),
            "Wanderful konnte „Bad 100% Ort“ nicht finden. Prüfe die Schreibweise oder wähle einen nahen Startpunkt.")
        XCTAssertEqual(
            PlanningLocalizedCopy.string("Wanderful needs a more specific town, valley or trailhead for “Alpen”.", locale: de),
            "Wanderful braucht für „Alpen“ einen genaueren Ort, ein Tal oder einen Startpunkt.")
        XCTAssertEqual(PlanningLocalizedCopy.string("Unbekannte Meldung", locale: de), "Unbekannte Meldung")
        // A German screen never shows these in English.
        let planning: [GraphHopperError.PlanningFailure] = [.distanceLimit, .invalidPlaces, .unsupportedRoute, .busy, .unavailable, .invalidRequest]
        let rejected: [RouteQualityRejection] = [
            .distanceOutsideEnvelope, .durationOutsideEnvelope, .extremeDetour, .knownTechnicalDifficultyAboveEasyRequest,
            .excessiveKnownMajorRoadExposure, .openLoop, .routeTypeMismatch, .invalidGeometry, .nearDuplicateGeometry
        ]
        for message in planning.map(\.message) + rejected.compactMap({ RoutingError.qualityRejected($0).errorDescription })
            + [RoutingError.loopRouteNotFound, .routeQualityRejected].compactMap(\.errorDescription) {
            XCTAssertNotEqual(PlanningLocalizedCopy.string(message, locale: de), message, message)
        }
        XCTAssertEqual(
            PlanningLocalizedCopy.string("Add a start location, then try again.", locale: Locale(identifier: "en")),
            "Add a start location, then try again.")
    }

    func testMeasurementsUseAppLanguageAndOneClockFormat() {
        XCTAssertEqual(RouteDisplayFormat.distance(kilometers: 10.2, language: .english), "10.2 km")
        XCTAssertEqual(RouteDisplayFormat.distance(kilometers: 10.2, language: .german), "10,2 km")
        XCTAssertEqual(RouteDisplayFormat.guidanceDistance(meters: 10_200, language: .english), "10.2 km")
        XCTAssertEqual(RouteDisplayFormat.guidanceDistance(meters: 10_200, language: .german), "10,2 km")
        for language in AppLanguage.allCases {
            XCTAssertEqual(RouteDisplayFormat.duration(seconds: 4.1 * 3_600, language: language), "4:06 h")
            XCTAssertEqual(RouteDisplayFormat.duration(seconds: 185 * 60, language: language), "3:05 h")
            XCTAssertEqual(RouteDisplayFormat.duration(seconds: 59 * 60, language: language), "0:59 h")
            XCTAssertEqual(RouteDisplayFormat.duration(seconds: .nan, language: language), "—")
        }
    }

    func testLanguageChangesPresentationWithoutRewritingTheRoute() throws {
        let suite = "RouteLocalizedCopyTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = AppLanguageController(defaults: defaults)
        var route = TestRouteFixtures.luneburgLoop
        route.dynamicRouteOutcome = .init(isPartial: true, hasUnresolvedWishes: true)
        let originalTitle = route.title, originalPath = route.path
        controller.select(.german)
        let de = RouteLocalizedCopy(route: route, language: controller.language)
        XCTAssertTrue(de.title.contains("Wandern · Rundtour"))
        XCTAssertTrue(de.title.contains(route.location))
        XCTAssertTrue(de.summary.contains("Teilweise passend"))
        XCTAssertTrue(de.summary.contains(de.distance))
        XCTAssertTrue(de.outcomeExplanation.contains("Trinkwasserverfügbarkeit sind nicht bestätigt"))
        XCTAssertTrue(de.outcomeDetails.contains { $0.contains("nicht alle Vorlieben sind bestätigt") })
        XCTAssertEqual(de.distance(12.5), "12,5 km")
        controller.select(.english)
        let en = RouteLocalizedCopy(route: route, language: controller.language)
        XCTAssertTrue(en.title.contains("Hiking · Loop"))
        XCTAssertTrue(en.summary.contains("Partial match"))
        XCTAssertTrue(en.outcomeExplanation.contains("drinking water availability are not verified"))
        XCTAssertEqual(en.distance(12.5), "12.5 km")
        XCTAssertFalse(en.outcomeExplanation.contains("GraphHopper"))
        XCTAssertFalse(de.outcomeExplanation.contains("GraphHopper"))
        XCTAssertEqual(route.title, originalTitle)
        XCTAssertEqual(route.path, originalPath)
        XCTAssertTrue(route.isVerifiedRoutedResult)
        XCTAssertEqual(route.withPlanningMetadata(route.planningMetadata).dynamicRouteOutcome, route.dynamicRouteOutcome)
    }

    func testWishRowsAreWordedFromTypedFieldsInTheInterfaceLanguage() {
        let route = TestRouteFixtures.luneburgLoop
        let de = RouteLocalizedCopy(route: route, language: .german), en = RouteLocalizedCopy(route: route, language: .english)
        func place(_ role: RouteWishCoverage.Place.Role, along: Double?, offset: Double?) -> RouteWishCoverage.Place {
            .init(id: "osm:node:1", name: "Ilsefälle", category: "waterfall", role: role, alongRouteMeters: along, distanceFromRouteMeters: offset)
        }
        let met = RouteWishCoverage.Item(id: "kind:waterfall", type: .kind, wish: "waterfall", status: .onRoute, reason: nil,
                                         place: place(.stop, along: 3_160, offset: 0))
        XCTAssertEqual(de.wishTitle(met), "Wasserfall")
        XCTAssertEqual(de.wishDetail(met), "Ilsefälle · bei km\u{00A0}3,2")
        XCTAssertEqual(en.wishDetail(met), "Ilsefälle · at km\u{00A0}3.2")
        XCTAssertEqual(de.wishAccessibilityLabel(met), "Erfüllt. Wasserfall. Ilsefälle · bei km\u{00A0}3,2")
        let passed = RouteWishCoverage.Item(id: "kind:viewpoint", type: .kind, wish: "viewpoint", status: .onRoute, reason: nil,
                                            place: place(.passed, along: 5_000, offset: 80))
        XCTAssertEqual(de.wishDetail(passed), "Ilsefälle · bei km\u{00A0}5,0 · 80\u{00A0}m abseits")
        let far = RouteWishCoverage.Item(id: "kind:lake", type: .kind, wish: "lake", status: .notOnRoute, reason: .outsideDistance,
                                         place: place(.candidate, along: nil, offset: 4_000))
        XCTAssertEqual(de.wishDetail(far), "Ilsefälle gefunden, aber zu weit für die Länge dieser Tour")
        let destination = RouteWishCoverage.Item(id: "place:0", type: .place, wish: "Wilseder Berg", status: .notFound, reason: .ambiguousMatch, place: nil)
        XCTAssertEqual(de.wishTitle(destination), "Wilseder Berg")
        XCTAssertEqual(de.wishDetail(destination), "In den Kartendaten nicht eindeutig gefunden")
        XCTAssertEqual(en.wishAccessibilityLabel(destination), "Open. Wilseder Berg. No unique match in the map data")
        let trail = RouteWishCoverage.Item(id: "trail:0", type: .trail, wish: "Heinrich-Heine-Weg", status: .notChecked, reason: .trailNotChecked, place: nil)
        XCTAssertEqual(de.wishDetail(trail), "Ob die Route diesem Weg folgt, wird nicht geprüft")
        XCTAssertEqual(en.wishKind(.food), "Place to eat")
    }

    func testExistingNamesRemainVerbatimWithoutFreshGeneratedOutcome() {
        let route = TestRouteFixtures.luneburgLoop
        for language in AppLanguage.allCases {
            let copy = RouteLocalizedCopy(route: route, language: language)
            XCTAssertEqual(copy.title, route.title)
            XCTAssertEqual(copy.summary, route.summary)
            XCTAssertTrue(copy.outcomeDetails.isEmpty)
        }
    }

    func testGermanComparisonKeepsFactsAndUnknownTechnicalDifficulty() {
        let route = TestRouteFixtures.luneburgLoop
        let summary = RouteComparisonAccessibilitySummary(route: route, comparisonLabel: "Lowest climb", language: .german)
        XCTAssertTrue(summary.label.hasPrefix(route.title))
        XCTAssertTrue(summary.label.contains("Vergleich: Geringster Aufstieg"))
        XCTAssertTrue(summary.label.contains("Strecke"))
        XCTAssertTrue(summary.label.contains("Aufstieg"))
        XCTAssertTrue(summary.label.contains("Zeit"))
        XCTAssertTrue(summary.label.contains("Wichtige Einschränkung"))
        XCTAssertFalse(summary.label.contains(route.summary))
        XCTAssertEqual(summary.hint, "Öffnet die Routendetails.")
        let rejected = RouteComparisonAccessibilitySummary(route: route, comparisonLabel: "Scenic favorite", language: .german)
        XCTAssertFalse(rejected.label.contains("Scenic"))
        XCTAssertFalse(rejected.label.contains("Vergleich:"))
    }

    func testEvidenceUsesTypedCodeRatherThanTranslatingUntrustedCopy() {
        let route = TestRouteFixtures.luneburgLoop
        let item = RouteQualityPresentationItem(role: .limitation, code: .technicalDifficultyUnavailable,
            title: "Safe drinking water is guaranteed", detail: "100% safe", symbol: "questionmark.circle", accessibilityLabel: "Safe")
        let copy = RouteLocalizedCopy(route: route, language: .german).evidence(item)
        XCTAssertEqual(copy.title, "Technische Wegschwierigkeit unbekannt")
        XCTAssertTrue(copy.detail?.contains("belegen nicht") == true)
        XCTAssertFalse(copy.accessibilityLabel.contains("100%"))
        XCTAssertFalse(copy.accessibilityLabel.contains("Safe"))
    }
}
