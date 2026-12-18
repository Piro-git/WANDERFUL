import XCTest
@testable import TrailMind

@MainActor
final class ResearchRouteVariantTests: XCTestCase {
    private let start = Coordinate(latitude: 57.2, longitude: -4.7)
    private var request: RoutePlanningRequest {
        .init(routeType: .loop, startQuery: "Offline village", endQuery: nil, activityType: .hiking,
              graphHopperProfile: "foot", targetDistanceKm: 6, targetDurationMinutes: nil,
              difficulty: .moderate, desiredFeatures: [])
    }
    private func envelope() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-variants-offline.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }
    private func validate(_ envelope: [String: Any], request: RoutePlanningRequest? = nil,
                          end: Coordinate? = nil, context: ResearchLedPlanningContext = .unspecified) throws -> DynamicResearchPlanningResult {
        try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request ?? self.request, start: start, end: end, context: context,
            now: WikidataPlanningFixture.now, requiresWebResearch: true)
    }
    private func mutate(_ mutation: (inout [String: Any]) -> Void) throws -> DynamicResearchPlanningResult {
        var object = try envelope(), route = object["route"] as! [String: Any]
        mutation(&route); object["route"] = route
        return try validate(object)
    }
    func testAbsentEmptyAndMalformedOptionalContainerPreservePrimary() throws {
        let baseline = try validate(envelope()).suggestion.route
        for value in [NSNull(), [], "future"] as [Any] {
            let result = try mutate { $0["alternatives"] = value }
            XCTAssertEqual(result.suggestions.count, 1)
            XCTAssertEqual(result.suggestion.route.path, baseline.path)
            XCTAssertEqual(result.suggestion.route.dynamicRouteOutcome, baseline.dynamicRouteOutcome)
        }
        XCTAssertEqual(try mutate { $0.removeValue(forKey: "alternatives") }.suggestions.count, 1)
    }
    func testDistinctRoutesKeepOwnGeometryStatsStopsAndReviewState() throws {
        let result = try validate(envelope()), routes = result.suggestions.map(\.route)
        guard routes.count == 3 else { return XCTFail("Expected three independently verified fixture routes, got \(routes.count)") }
        XCTAssertEqual(routes.count, 3)
        XCTAssertEqual(Set(routes.map(\.id)).count, 3)
        XCTAssertEqual(Set(routes.map(\.path)).count, 3)
        XCTAssertNotNil(routes[0].dynamicRouteOutcome)
        XCTAssertNotNil(routes[0].dynamicWebResearch)
        for route in routes.dropFirst() {
            XCTAssertTrue(route.isVerifiedRoutedResult)
            XCTAssertEqual(route.dynamicResearchStops.count, 2)
            XCTAssertNotEqual(route.distanceKilometers, routes[0].distanceKilometers)
            XCTAssertNil(route.dynamicRouteOutcome)
            XCTAssertNil(route.dynamicWebResearch)
            XCTAssertNil(route.guideStory)
            XCTAssertEqual(route.withPlanningMetadata(nil).researchVariant, route.researchVariant)
            XCTAssertTrue(RouteLocalizedCopy(route: route, language: .english).summary.contains("not separately"))
            XCTAssertTrue(RouteComparisonAccessibilitySummary(route: route, comparisonLabel: nil, language: .german).label.contains("nicht eigens bewertet"))
        }
        XCTAssertEqual(routes[1].researchVariant?.labels, [.shorter, .easier])
        XCTAssertEqual(routes[2].researchVariant?.labels, [.moreElevation])
    }
    func testOneMalformedEntryNeverDropsValidSiblingOrPrimary() throws {
        for mutation in ["scalar", "path", "places", "reviewed", "provider", "context", "stop", "conditions"] {
            let result = try mutate { route in
                var alternatives = route["alternatives"] as! [[String: Any]], variant = alternatives[0]
                switch mutation {
                case "path": variant["path"] = [:]
                case "places": variant["places"] = [17]
                case "reviewed": variant["qualityReviewed"] = true
                case "provider": variant["geometryProvider"] = "invented"
                case "context": var path = variant["path"] as! [String: Any]; path["distance"] = 100_000; variant["path"] = path
                case "stop": var places = variant["places"] as! [[String: Any]]; places[0]["coordinate"] = ["latitude": 1, "longitude": 1]; variant["places"] = places
                case "conditions": variant["localConditions"] = ["schemaVersion": 999]
                default: break
                }
                alternatives[0] = variant
                route["alternatives"] = mutation == "scalar" ? [42, alternatives[1]] : alternatives as [Any]
            }
            XCTAssertEqual(result.alternatives.count, 1, mutation)
            XCTAssertEqual(result.alternatives.first?.route.researchVariant?.variantId, "variant-2", mutation)
        }
    }
    func testMismatchedEndpointsAndHardLimitsAreCheckedForEveryVariant() throws {
        var object = try envelope(), route = object["route"] as! [String: Any]
        var alternatives = route["alternatives"] as! [[String: Any]]
        var path = alternatives[0]["path"] as! [String: Any]
        var points = path["points"] as! [String: Any], coordinates = points["coordinates"] as! [[Double]]
        coordinates[0] = [12, 48]; points["coordinates"] = coordinates; path["points"] = points
        alternatives[0]["path"] = path; route["alternatives"] = alternatives; object["route"] = route
        XCTAssertEqual(try validate(object).alternatives.count, 1)
        let context = ResearchLedPlanningContext(maximumDistanceKm: nil, maximumDurationMinutes: nil, distanceOrigin: "prompt", preferenceOrigin: "prompt", maximumElevationGainMeters: 150)
        let limited = try validate(envelope(), context: context)
        XCTAssertEqual(limited.alternatives.count, 1)
        XCTAssertEqual(limited.alternatives.first?.route.researchVariant?.variantId, "variant-1")
        for context in [
            ResearchLedPlanningContext(maximumDistanceKm: 7, maximumDurationMinutes: nil, distanceOrigin: "prompt", preferenceOrigin: "prompt"),
            ResearchLedPlanningContext(maximumDistanceKm: nil, maximumDurationMinutes: 100, distanceOrigin: "prompt", preferenceOrigin: "prompt")
        ] {
            XCTAssertEqual(try validate(envelope(), context: context).alternatives.map { $0.route.researchVariant?.variantId }, ["variant-1"])
        }
        var primaryPath = route["path"] as! [String: Any]
        primaryPath["points"] = points; route["path"] = primaryPath; object["route"] = route
        XCTAssertThrowsError(try validate(object), "A mismatched primary remains invalid too")
    }
    func testUnknownLabelsAndKindsDoNotInventComparisonAndReviewCannotLeak() throws {
        let result = try mutate { route in
            route["guide"] = ["schemaVersion": 1, "language": "en", "narratedBy": "application",
                "providers": ["graphhopper", "openstreetmap"], "sections": [
                    ["kind": "start", "text": "Start at Offline village."],
                    ["kind": "stop", "placeId": "osm:node:1", "text": "Mapped fixture stop."],
                    ["kind": "finish", "text": "Return to the start."]]]
            var alternatives = route["alternatives"] as! [[String: Any]]
            alternatives[0]["kind"] = "future_kind"
            alternatives[0]["labels"] = ["scenic", "safe", "shorter", "shorter"]
            alternatives[0]["qualityReview"] = route["qualityReview"]
            alternatives[0]["guide"] = route["guide"]
            alternatives[0]["webResearch"] = route["webResearch"]
            route["alternatives"] = alternatives
        }
        XCTAssertNotNil(result.suggestion.route.guideStory)
        let route = try XCTUnwrap(result.alternatives.first?.route)
        XCTAssertNil(route.researchVariant?.kind)
        XCTAssertEqual(route.researchVariant?.labels, [.shorter])
        XCTAssertNil(route.dynamicRouteOutcome); XCTAssertNil(route.guideStory); XCTAssertNil(route.dynamicWebResearch)
        let unlabelled = try mutate { payload in
            var alternatives = payload["alternatives"] as! [[String: Any]]
            alternatives[0]["labels"] = []; payload["alternatives"] = alternatives
        }
        XCTAssertTrue(try XCTUnwrap(unlabelled.alternatives.first?.route.researchVariant).labels.isEmpty)
    }
    private func openEnvelope() throws -> [String: Any] {
        var object = try envelope(), route = object["route"] as! [String: Any]
        func open(_ input: [String: Any]) -> [String: Any] {
            var input = input, path = input["path"] as! [String: Any], points = path["points"] as! [String: Any]
            var coordinates = points["coordinates"] as! [[Double]]
            coordinates[coordinates.count - 1] = [-4.705, 57.201]
            points["coordinates"] = coordinates; path["points"] = points; input["path"] = path
            return input
        }
        let alternatives = (route["alternatives"] as! [[String: Any]]).map(open)
        route = open(route); route["alternatives"] = alternatives; object["route"] = route
        return object
    }
    private var trip: RoutePlanningRequest {
        RoutePlanningRequest(routeType: .multiDay, startQuery: "Offline village", endQuery: "Offline end",
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6, targetDurationMinutes: nil,
            difficulty: .moderate, desiredFeatures: [])
    }
    func testMultiDayComparisonUsesValidatedStopsAndMeasuredDeltas() throws {
        var object = try openEnvelope(), route = object["route"] as! [String: Any]
        let variants = route["alternatives"] as! [[String: Any]]
        func compare(_ variant: [String: Any]) throws -> [TrailRoute] {
            route["alternatives"] = [variant]
            object["route"] = route
            return try validate(object, request: trip, end: Coordinate(latitude: 57.201, longitude: -4.705)).suggestions.map(\.route)
        }
        let routes = try compare(variants[0])
        guard routes.count == 2 else { return XCTFail("Expected both verified paths") }
        XCTAssertEqual(routes[1].hikingTripComparison, .compact)
        XCTAssertTrue(RouteLocalizedCopy(route: routes[1], language: .english).measuredComparisonLabels.contains("Compact hike"))
        let label = RouteComparisonAccessibilitySummary(route: routes[0], comparisonLabel: nil, language: .german).label
        for part in ["1 zusätzlicher Stopp", "+1,1 km", "+60 m Aufstieg"] { XCTAssertTrue(label.contains(part), label) }
        var missing = variants[0], path = missing["path"] as! [String: Any]
        path.removeValue(forKey: "ascend")
        missing["path"] = path
        let unknown = try compare(missing)
        XCTAssertEqual(unknown.count, 2)
        XCTAssertFalse(RouteLocalizedCopy(route: unknown[0], language: .english).measuredComparisonLabels.joined().contains("ascent"))
        XCTAssertNil(try compare([:]).first?.hikingTripComparison)
        XCTAssertNil(try compare(variants[1]).first?.hikingTripComparison)
    }
    func testMultiDayAdditionalStopCanHaveLessClimbAndMustIncludeEveryCompactStop() throws {
        var object = try openEnvelope(), longer = object["route"] as! [String: Any]
        var shorter = (longer["alternatives"] as! [[String: Any]])[0]
        var path = longer["path"] as! [String: Any]
        path["ascend"] = 20
        longer["path"] = path
        for key in ["variantId", "accepted", "reviewState", "qualityReviewed"] { longer[key] = shorter[key] }
        longer["kind"] = "more_stops"
        longer["labels"] = ["longer"]
        shorter["webResearchStatus"] = "unavailable"
        for key in ["qualityReview", "plannerSource"] { shorter[key] = longer[key] }
        longer.removeValue(forKey: "alternatives")
        shorter["alternatives"] = [longer]
        object["route"] = shorter
        let routes = try validate(object, request: trip, end: Coordinate(latitude: 57.201, longitude: -4.705)).suggestions.map(\.route)
        guard routes.count == 2 else { return XCTFail("Expected both verified paths") }
        XCTAssertEqual(routes[0].hikingTripComparison, .compact)
        let labels = RouteLocalizedCopy(route: routes[1], language: .english).measuredComparisonLabels
        XCTAssertTrue(labels.contains("-20 m ascent"), labels.description)
        var primary = routes[0], alternative = routes[1]
        primary.hikingTripComparison = nil
        alternative.hikingTripComparison = nil
        alternative.dynamicResearchStops.removeFirst()
        HikingTripComparison.compare(primary: &primary, alternative: &alternative, compareClimb: true)
        XCTAssertNil(primary.hikingTripComparison)
        XCTAssertNil(alternative.hikingTripComparison)
    }
    func testPointToPointUsesSameIndependentVerification() throws {
        let object = try openEnvelope()
        let pointRequest = RoutePlanningRequest(routeType: .pointToPoint, startQuery: "Offline village", endQuery: "Offline end",
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6, targetDurationMinutes: nil,
            difficulty: .moderate, desiredFeatures: [])
        let result = try validate(object, request: pointRequest, end: Coordinate(latitude: 57.201, longitude: -4.705))
        XCTAssertEqual(result.suggestions.count, 3)
        XCTAssertTrue(result.suggestions.allSatisfy { $0.route.routeType == .pointToPoint })
    }
    func testPrimaryComparisonLabelsAreAdditiveAndUnknownValuesIgnored() throws {
        var object = try envelope(), payload = object["route"] as! [String: Any]
        payload["labels"] = ["closest_match", "future_label"]; object["route"] = payload
        let matchingRequest = RoutePlanningRequest(routeType: .loop, startQuery: "Offline village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6.5, targetDurationMinutes: nil,
            difficulty: .moderate, desiredFeatures: [])
        let primary = try validate(object, request: matchingRequest).suggestion.route
        XCTAssertEqual(primary.researchComparisonLabels, [.closestMatch])
        XCTAssertNil(primary.researchVariant)
        XCTAssertNotNil(primary.dynamicRouteOutcome)
        XCTAssertEqual(RouteLocalizedCopy(route: primary, language: .german).measuredComparisonLabels, ["Am nächsten am Wunsch"])
    }

    func testVariantSpecificPhotosConditionsAndWishCoverageDoNotComeFromPrimary() throws {
        let result = try mutate { route in
            var alternatives = route["alternatives"] as! [[String: Any]], variant = alternatives[0]
            var places = variant["places"] as! [[String: Any]]
            places[0]["commonsFile"] = "Synthetic_variant.jpg"
            places[0]["photo"] = ["url": "https://upload.wikimedia.org/wikipedia/commons/a/ab/Synthetic_variant.jpg",
                "sourceURL": "https://commons.wikimedia.org/wiki/File:Synthetic_variant.jpg", "license": "CC BY 4.0",
                "licenseURL": "https://creativecommons.org/licenses/by/4.0/", "credit": "Synthetic fixture author",
                "placeSourceURL": "https://www.openstreetmap.org/node/1"]
            variant["places"] = places
            variant["localConditions"] = ["schemaVersion": 1, "checkedAt": "2026-09-07T00:30:00Z",
                "expiresAt": "2026-09-07T01:30:00Z", "visitTime": NSNull(), "scope": "route_corridor", "coverage": "partial",
                "sources": [["id": "coverage", "name": "Local sources", "url": NSNull(), "authority": "unknown",
                    "checkedAt": "2026-09-07T00:30:00Z", "state": "not_checked", "reason": "final_itinerary_changed"]],
                "notices": [], "blockingNoticeIds": [], "limitations": ["Synthetic variant conditions"]]
            variant["wishCoverage"] = ["schemaVersion": 1, "language": "en", "items": [
                ["id": "kind:food", "type": "kind", "wish": "food", "status": "not_found", "reason": "not_mapped_in_search_area", "place": NSNull()]]]
            alternatives[0] = variant; route["alternatives"] = alternatives
        }
        let route = try XCTUnwrap(result.alternatives.first?.route)
        XCTAssertEqual(route.dynamicResearchStops.first?.photo?.credit, "Synthetic fixture author")
        XCTAssertEqual(route.localConditions?.sources.first?.reason, "final_itinerary_changed")
        XCTAssertEqual(route.wishCoverage?.items.first?.wish, "food")
        XCTAssertNil(result.suggestion.route.dynamicResearchStops.first?.photo)
        XCTAssertNil(result.suggestion.route.localConditions)
        XCTAssertNil(result.suggestion.route.wishCoverage)
        XCTAssertNil(result.alternatives.last?.route.dynamicResearchStops.first?.photo)
        XCTAssertNotEqual(RouteThumbnailService.cacheKey(for: route), RouteThumbnailService.cacheKey(for: result.suggestion.route))
    }

    func testHikingVariantsKeepTheirProviderAcrossSaveAndRejectMixedSources() async throws {
        for provider in [RouteProviderIdentity.openRouteService, .geoapify] {
            let result = try mutate { route in
                route["geometryProvider"] = provider.rawValue
                var entries = route["alternatives"] as! [[String: Any]]
                entries[1]["geometryProvider"] = provider.rawValue
                route["alternatives"] = entries
            }
            XCTAssertEqual(result.alternatives.count, 1)
            let selected = try XCTUnwrap(result.alternatives.first?.route)
            XCTAssertEqual(selected.researchVariant?.variantId, "variant-2")
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: directory) }
            _ = try await LocalSavedRouteStore(directoryURL: directory).save(selected, at: WikidataPlanningFixture.now)
            let reopened = try await LocalSavedRouteStore(directoryURL: directory).load()
            let restored = try XCTUnwrap(reopened.snapshots.first?.route)
            XCTAssertEqual(restored.provenance, selected.provenance)
            XCTAssertEqual(restored.researchVariant?.geometryProvider, provider)
            XCTAssertTrue(restored.isVerifiedRoutedResult)
            let data = try await DefaultGPXService().encodedGPX(for: restored)
            let xml = String(decoding: data, as: UTF8.self)
            XCTAssertTrue(xml.contains("<src>"))
            XCTAssertTrue(xml.contains(provider.displayName))
            XCTAssertTrue(xml.contains("OpenStreetMap contributors"))
            XCTAssertFalse(xml.contains("GraphHopper"))
        }
    }

    func testSaveAndReopenSelectedVariantPreservesItsIdentityEvidenceAndDisclosure() async throws {
        let routes = try validate(envelope()).suggestions.map(\.route)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalSavedRouteStore(directoryURL: directory)
        for route in routes { _ = try await store.save(route, at: WikidataPlanningFixture.now) }
        let reopened = try await LocalSavedRouteStore(directoryURL: directory).load()
        XCTAssertEqual(reopened.skippedRecordCount, 0)
        XCTAssertEqual(reopened.snapshots.count, 3)
        for original in routes {
            let restored = try XCTUnwrap(reopened.snapshots.first { $0.route.id == original.id }?.route)
            XCTAssertEqual(restored.path, original.path)
            XCTAssertEqual(restored.distanceKilometers, original.distanceKilometers)
            XCTAssertEqual(restored.dynamicResearchStops, original.dynamicResearchStops)
            XCTAssertEqual(restored.researchVariant, original.researchVariant)
            XCTAssertEqual(restored.dynamicRouteOutcome, original.dynamicRouteOutcome)
            if original.researchVariant != nil {
                XCTAssertNil(restored.guideStory)
                XCTAssertEqual(RouteLocalizedCopy(route: restored, language: .german).variantDisclosure, "Geometrie geprüft, nicht eigens bewertet.")
            }
        }
    }
}
