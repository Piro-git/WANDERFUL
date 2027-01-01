import Foundation
import CoreLocation
import XCTest
@testable import TrailMind

@MainActor
final class DynamicResearchPlanningClientTests: XCTestCase {
    private let start = Coordinate(latitude: 57.2, longitude: -4.7)
    private var rideRequest: RoutePlanningRequest {
        RoutePlanningRequest(routeType: .loop, startQuery: "An independently chosen village", endQuery: nil,
            activityType: .biking, graphHopperProfile: "bike", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [.viewpoint])
    }

    private var request: RoutePlanningRequest {
        RoutePlanningRequest(routeType: .loop, startQuery: "An independently chosen village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [.viewpoint])
    }

    func testExplicitWebOutageKeepsMeasuredRouteAndLegacyWebResearchStillDecodes() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        let original = try validateWebAndMapFixture(envelope)
        XCTAssertNotNil(original.dynamicWebResearch)
        XCTAssertNil(original.dynamicWebResearchStatus)

        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload.removeValue(forKey: "webResearch")
        envelope["route"] = payload
        XCTAssertThrowsError(try validateWebAndMapFixture(envelope))

        payload["webResearchStatus"] = "unavailable"
        payload["limitations"] = ["Web sources could not be verified. This route is based on map data and GraphHopper routing."]
        envelope["route"] = payload
        let fallback = try validateWebAndMapFixture(envelope)
        XCTAssertNil(fallback.dynamicWebResearch)
        XCTAssertEqual(fallback.dynamicWebResearchStatus, .unavailable)
        XCTAssertEqual(fallback.withPlanningMetadata(nil).dynamicWebResearchStatus, .unavailable)
        XCTAssertTrue(fallback.isVerifiedRoutedResult)
        XCTAssertEqual(fallback.path, original.path)
        XCTAssertEqual(fallback.distanceKilometers, original.distanceKilometers)
        XCTAssertEqual(fallback.durationHours, original.durationHours)
        XCTAssertEqual(fallback.elevationGainMeters, original.elevationGainMeters)
        XCTAssertEqual(fallback.provenance, original.provenance)
        XCTAssertEqual(fallback.dynamicResearchStops, original.dynamicResearchStops)
    }

    func testWebOutageKeepsAPointToPointRouteWithoutIntermediateStops() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload.removeValue(forKey: "webResearch")
        payload["webResearchStatus"] = "unavailable"
        payload["places"] = []
        let end = Coordinate(latitude: 57.21, longitude: -4.68)
        payload["path"] = [
            "distance": 1_650, "time": 1_500_000, "ascend": 25, "descend": 0,
            "points": ["type": "LineString", "coordinates": [[start.longitude, start.latitude], [end.longitude, end.latitude]]]
        ] as [String: Any]
        envelope["route"] = payload
        let request = RoutePlanningRequest(routeType: .pointToPoint, startQuery: "Offline village", endQuery: "Offline destination",
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: nil,
            targetDurationMinutes: nil, difficulty: nil, desiredFeatures: [])
        let route = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: end, context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: true).suggestion.route
        XCTAssertTrue(route.isVerifiedRoutedResult)
        XCTAssertEqual(route.routeType, .pointToPoint)
        XCTAssertEqual(route.distanceKilometers, 1.65)
        XCTAssertEqual(route.path.last?.latitude, end.latitude)
        XCTAssertEqual(route.path.last?.longitude, end.longitude)
        XCTAssertTrue(route.dynamicResearchStops.isEmpty)
        XCTAssertEqual(route.dynamicWebResearchStatus, .unavailable)
    }

    func testMeasuredMultiDayHikeKeepsTrailLayerSeparateFromRoute() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload.removeValue(forKey: "webResearch")
        payload["webResearchStatus"] = "unavailable"
        payload["places"] = []
        let end = Coordinate(latitude: 57.21, longitude: -4.68)
        payload["path"] = [
            "distance": 1_650, "time": 1_500_000, "ascend": 25, "descend": 0,
            "points": ["type": "LineString", "coordinates": [[start.longitude, start.latitude], [-4.69,57.205], [end.longitude, end.latitude]]]
        ] as [String: Any]
        payload["trailLines"] = [["id":"37.0","version":1,"snapshotAt":ISO8601DateFormatter().string(from: WikidataPlanningFixture.now),
                                  "points":[[-4.7,57.2],[-4.68,57.21]]] as [String:Any]]
        payload["stageTowns"] = ["days": 2, "snapshotAt": "2026-09-07T00:00:00Z", "towns": [
            ["day": 1, "id": "osm:node:42", "name": "Fixture village", "kind": "place", "lodgings": 5, "offsetMeters": 0,
             "coordinate": ["latitude": 57.205, "longitude": -4.69]] as [String: Any]]] as [String: Any]
        envelope["route"] = payload
        let request = RoutePlanningRequest(routeType: .multiDay, startQuery: "Offline village", endQuery: "Offline destination",
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: nil,
            targetDurationMinutes: nil, difficulty: nil, desiredFeatures: [])
        let route = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: end, context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: true).suggestion.route
        XCTAssertTrue(route.isVerifiedRoutedResult)
        XCTAssertEqual(route.hikingDayCount, 2)
        XCTAssertEqual(route.mappedTrailLines.count, 1)
        XCTAssertEqual(route.path.count, 3)
        XCTAssertEqual(route.withPlanningMetadata(nil).mappedTrailLines, route.mappedTrailLines)
        XCTAssertEqual(route.withPlanningMetadata(nil).hikingDayCount, 2)
        XCTAssertEqual(route.stageTowns.map(\.name), ["Fixture village"])
        XCTAssertEqual(route.withPlanningMetadata(nil).stageTowns, route.stageTowns)
        XCTAssertEqual(HikingStage.plan(path: route.path, days: 2, towns: route.stageTowns).first?.town?.lodgings, 5)

        // Places to sleep and other ends come along. What does not fit the way is left out.
        func town(_ id: Int, _ name: String, lodgings: Int, along: Int, latitude: Double = 57.205) -> [String: Any] {
            ["day": 1, "id": "osm:node:\(id)", "name": name, "kind": "place", "lodgings": lodgings, "offsetMeters": 0, "alongMeters": along,
             "coordinate": ["latitude": latitude, "longitude": -4.69],
             "stays": [["id": "osm:node:7\(id)", "name": "Fixture inn", "kind": "guest_house", "coordinate": ["latitude": 57.205, "longitude": -4.69],
                        "website": "https://example.org", "phone": "+49 30 000000", "meters": 40] as [String: Any]]]
        }
        payload["stageTowns"] = ["days": 2, "snapshotAt": "2026-09-07T00:00:00Z", "towns": [town(42, "Fixture village", lodgings: 5, along: 820)],
                                 "options": [town(43, "Fixture hamlet", lodgings: 0, along: 820), town(44, "Far away", lodgings: 1, along: 820, latitude: 58)]] as [String: Any]
        envelope["route"] = payload
        let served = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: end, context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: true).suggestion.route
        XCTAssertEqual(served.stageTowns.first?.stays?.map(\.name), ["Fixture inn"])
        XCTAssertEqual(served.stageTowns.first?.stays?.first?.website?.host(), "example.org")
        XCTAssertEqual(served.stageOptions.map(\.name), ["Fixture hamlet"])
        XCTAssertTrue(served.stageEnds.isEmpty)
        XCTAssertEqual(served.withPlanningMetadata(nil).stageOptions, served.stageOptions)

        // Optional context: a malformed answer or another day count never costs the route.
        for broken in [["days": 3, "towns": [Any]()] as [String: Any], ["days": 2, "towns": [["day": 1]]]] {
            payload["stageTowns"] = broken
            envelope["route"] = payload
            let plain = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
                request: request, start: start, end: end, context: .unspecified,
                now: WikidataPlanningFixture.now, requiresWebResearch: true).suggestion.route
            XCTAssertTrue(plain.stageTowns.isEmpty)
            XCTAssertEqual(plain.hikingDayCount, 2)
        }
    }

    func testWebOutageStillRequiresValidRoutingAndIndependentStopEvidence() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        let web = try XCTUnwrap(payload.removeValue(forKey: "webResearch"))
        payload["webResearchStatus"] = "unavailable"
        let path = try XCTUnwrap(payload["path"] as? [String: Any])
        var invalidPlaces = try XCTUnwrap(payload["places"] as? [[String: Any]])
        var source = try XCTUnwrap(invalidPlaces[0]["source"] as? [String: Any])
        source["url"] = "https://example.org/unsupported-place"
        invalidPlaces[0]["source"] = source

        let invalidFields: [(String, Any?)] = [
            ("geometryProvider", "mock"),
            ("plannerSource", "localParser"),
            ("path", path.merging(["points": ["type": "LineString", "coordinates": [[-4.7, 57.2]]]]) { _, invalid in invalid }),
            ("path", path.merging(["time": 0]) { _, invalid in invalid }),
            ("places", []),
            ("places", invalidPlaces),
            ("qualityReview", nil),
            ("webResearchStatus", "unknown"),
            ("webResearch", web),
            ("webResearch", "invalid")
        ]
        for (key, value) in invalidFields {
            var invalid = payload
            invalid[key] = value
            envelope["route"] = invalid
            XCTAssertThrowsError(try validateWebAndMapFixture(envelope), key)
        }
    }

    func testUnknownWebResearchStatusIsIgnoredWhenWebResearchIsOptional() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload.removeValue(forKey: "webResearch")
        payload["webResearchStatus"] = "partial"
        envelope["route"] = payload
        let route = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: nil, context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: false).suggestion.route
        XCTAssertTrue(route.isVerifiedRoutedResult)
        XCTAssertNil(route.dynamicWebResearchStatus)
        XCTAssertThrowsError(try validateWebAndMapFixture(envelope), "an unknown status never replaces required research")
    }

    private func validateWebAndMapFixture(_ envelope: [String: Any]) throws -> TrailRoute {
        try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: nil, context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: true).suggestion.route
    }

    func testWikidataProvenanceAndWebIdentityRoundTripWithoutChangingMeasuredRoute() throws {
        let original = try WikidataPlanningFixture.envelope(wikidata: false)
        let mixed = try WikidataPlanningFixture.envelope()
        let baseline = try validateProvenanceFixture(original)
        let route = try validateProvenanceFixture(mixed)
        XCTAssertEqual(route.path, baseline.path)
        XCTAssertEqual(route.distanceKilometers, baseline.distanceKilometers)
        XCTAssertEqual(route.durationHours, baseline.durationHours)
        XCTAssertEqual(route.elevationGainMeters, baseline.elevationGainMeters)
        XCTAssertEqual(route.dynamicRouteOutcome, baseline.dynamicRouteOutcome)
        XCTAssertEqual(route.dynamicWebResearch?.routeEvidence?.places.first?.placeId, "wikidata:Q42")
        let stop = try XCTUnwrap(route.dynamicResearchStops.first)
        XCTAssertEqual(stop.source.revision, 123)
        XCTAssertEqual(stop.source.updatedAt, "2010-01-01T00:00:00Z")
        XCTAssertNil(stop.source.snapshotAt)
        XCTAssertNil(stop.source.version)
        let encoded = try JSONEncoder().encode(route.dynamicResearchStops)
        XCTAssertEqual(try JSONDecoder().decode([DynamicResearchStop].self, from: encoded), route.dynamicResearchStops)
        let sources = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [[String: Any]])
        let wikiSource = try XCTUnwrap(sources[0]["source"] as? [String: Any])
        XCTAssertNil(wikiSource["snapshotAt"])
        XCTAssertNil(wikiSource["version"])
        let osmSource = try XCTUnwrap(sources[1]["source"] as? [String: Any])
        XCTAssertEqual(osmSource["version"] as? Int, 1)
        XCTAssertNotNil(osmSource["snapshotAt"])
        XCTAssertNil(osmSource["revision"])
    }

    func testWikidataRejectsMixedProvenanceIdentityAndInvalidCoordinatePrecision() throws {
        for mutation in ["qid", "url", "revision_missing", "revision_zero", "revision_fractional", "revision_unsafe",
                         "osm_version", "osm_snapshot", "category", "coordinate_kind", "commons_file",
                         "precision_missing", "precision_negative", "precision_coarse", "precision_mismatch"] {
            var envelope = try WikidataPlanningFixture.envelope()
            var result = envelope["route"] as! [String: Any]
            var places = result["places"] as! [[String: Any]]
            var stop = places[0], source = stop["source"] as! [String: Any]
            switch mutation {
            case "qid": stop["wikidataId"] = "Q64"
            case "url": source["url"] = "https://www.wikidata.org/wiki/Q64"
            case "revision_missing": source.removeValue(forKey: "revision")
            case "revision_zero": source["revision"] = 0
            case "revision_fractional": source["revision"] = 1.5
            case "revision_unsafe": source["revision"] = 9_007_199_254_740_992 as Int64
            case "osm_version": source["version"] = NSNull()
            case "osm_snapshot": source["snapshotAt"] = NSNull()
            case "category": stop["category"] = "viewpoint"
            case "coordinate_kind": stop["coordinateKind"] = "osm_node"
            case "commons_file": stop["commonsFile"] = "Unbound.jpg"
            case "precision_missing": stop.removeValue(forKey: "coordinatePrecisionDegrees")
            case "precision_negative": stop["coordinatePrecisionDegrees"] = -0.00001
            case "precision_coarse": stop["coordinatePrecisionMeters"] = 101
            default: stop["coordinatePrecisionMeters"] = 99
            }
            stop["source"] = source; places[0] = stop; result["places"] = places; envelope["route"] = result
            XCTAssertThrowsError(try validateProvenanceFixture(envelope), mutation)
        }
    }

    func testFreshWikidataRetrievalDoesNotInventAnOSMSnapshotOrFreshModification() throws {
        let now = WikidataPlanningFixture.now
        for mutation in ["old_retrieval", "future_retrieval", "future_modification"] {
            var envelope = try WikidataPlanningFixture.envelope()
            var result = envelope["route"] as! [String: Any]
            var places = result["places"] as! [[String: Any]]
            var source = places[0]["source"] as! [String: Any]
            if mutation == "old_retrieval" { source["retrievedAt"] = "2026-09-05T00:00:00Z" }
            if mutation == "future_retrieval" { source["retrievedAt"] = "2026-09-07T01:06:00Z" }
            if mutation == "future_modification" { source["updatedAt"] = "2026-09-07T00:06:00Z" }
            places[0]["source"] = source; result["places"] = places; envelope["route"] = result
            XCTAssertThrowsError(try validateProvenanceFixture(envelope), mutation)
            if mutation == "old_retrieval" {
                let stop = try JSONDecoder().decode(DynamicResearchStop.self, from: JSONSerialization.data(withJSONObject: places[0]))
                XCTAssertTrue(stop.hasValidSource(at: now, requireFresh: false), "Saved source history remains readable")
            }
        }
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var result = envelope["route"] as! [String: Any]
        var places = result["places"] as! [[String: Any]]
        var source = places[0]["source"] as! [String: Any]
        source["snapshotAt"] = "2026-08-30T00:00:00.000Z"
        // A recent retrieval must not rejuvenate the actual OSM snapshot.
        places[0]["source"] = source; result["places"] = places; envelope["route"] = result
        XCTAssertThrowsError(try validateProvenanceFixture(envelope))
        source.removeValue(forKey: "snapshotAt"); source["revision"] = 123
        places[0]["source"] = source; result["places"] = places; envelope["route"] = result
        XCTAssertThrowsError(try validateProvenanceFixture(envelope))
    }

    func testGeoapifyDeliveredOSMRecordKeepsIdentityWithoutInventedVersionOrDates() throws {
        func geoapify(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> [String: Any] {
            var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
            var result = envelope["route"] as! [String: Any], places = result["places"] as! [[String: Any]]
            var source: [String: Any] = ["provider": "openstreetmap", "url": "https://www.openstreetmap.org/node/1", "license": "ODbL-1.0",
                "attribution": "© OpenStreetMap contributors", "distributor": "geoapify",
                "distributorAttribution": "Powered by Geoapify", "retrievedAt": "2026-09-07T00:00:00.000Z"]
            change(&source)
            places[0]["source"] = source; result["places"] = places; envelope["route"] = result
            return envelope
        }
        let route = try validateProvenanceFixture(try geoapify())
        let stop = try XCTUnwrap(route.dynamicResearchStops.first)
        XCTAssertTrue(stop.source.isGeoapify)
        XCTAssertNil(stop.source.version)
        XCTAssertNil(stop.source.snapshotAt)
        XCTAssertNil(stop.source.updatedAt)
        let encoded = try JSONEncoder().encode(route.dynamicResearchStops)
        XCTAssertEqual(try JSONDecoder().decode([DynamicResearchStop].self, from: encoded), route.dynamicResearchStops)
        let saved = try XCTUnwrap((JSONSerialization.jsonObject(with: encoded) as? [[String: Any]])?.first?["source"] as? [String: Any])
        XCTAssertEqual(saved["distributor"] as? String, "geoapify")
        XCTAssertNil(saved["version"]); XCTAssertNil(saved["snapshotAt"]); XCTAssertNil(saved["updatedAt"])
        let stored = ((try geoapify()["route"] as! [String: Any])["places"] as! [[String: Any]])[0]
        XCTAssertTrue(try JSONDecoder().decode(DynamicResearchStop.self, from: JSONSerialization.data(withJSONObject: stored))
            .hasValidSource(at: .now, requireFresh: false), "Saved Geoapify stops stay readable")
        let mutations: [String: (inout [String: Any]) -> Void] = [
            "unknown_distributor": { $0["distributor"] = "other" },
            "invented_version": { $0["version"] = 1 },
            "invented_snapshot": { $0["snapshotAt"] = "2026-09-07T00:00:00.000Z" },
            "invented_edit": { $0["updatedAt"] = "2020-01-01T00:00:00.000Z" },
            "mixed_revision": { $0["revision"] = 1 },
            "attribution": { $0["attribution"] = "Geoapify" },
            "stale_retrieval": { $0["retrievedAt"] = "2026-09-05T00:00:00.000Z" }]
        for (name, mutation) in mutations {
            XCTAssertThrowsError(try validateProvenanceFixture(try geoapify(mutation)), name)
        }
    }

    func testWikidataAreaDiscoveryKeepsItsKindButNotOtherCategories() throws {
        for category in ["waterfall", "lake", "castle", "cave", "gorge"] {
            var envelope = try WikidataPlanningFixture.envelope()
            var result = envelope["route"] as! [String: Any], places = result["places"] as! [[String: Any]]
            places[0]["category"] = category; result["places"] = places; envelope["route"] = result
            let stop = try XCTUnwrap(try validateProvenanceFixture(envelope).dynamicResearchStops.first)
            XCTAssertEqual(stop.category, category)
        }
    }

    func testWikidataCannotClaimOSMAccessOrRelaxRouteGeometry() throws {
        for mutation in ["unknown", "documented", "excluded", "osm_reference", "target", "off_route"] {
            var envelope = try WikidataPlanningFixture.envelope()
            var result = envelope["route"] as! [String: Any]
            var places = result["places"] as! [[String: Any]]
            var access: [String: Any] = ["schemaVersion": 1, "placeId": "wikidata:Q42", "state": "unknown",
                "reason": "Current access is unverified.", "checkedAt": "2026-09-07T00:00:00Z", "evidence": [], "target": NSNull()]
            switch mutation {
            case "documented", "excluded": access["state"] = mutation
            case "osm_reference": access["evidence"] = [["id": "osm:node:1", "url": "https://www.openstreetmap.org/node/1",
                "version": 1, "updatedAt": "2026-09-07T00:00:00Z", "snapshotAt": "2026-09-07T00:00:00Z", "retrievedAt": "2026-09-07T00:00:00Z"]]
            case "target": access["target"] = ["kind": "poi", "osmId": "osm:node:1", "coordinate": places[0]["coordinate"]!,
                "relationship": "same_osm_node", "straightLineOffsetMeters": 0, "poiVisitConfirmed": false]
            case "off_route": places[0]["coordinate"] = ["latitude": 58.0, "longitude": -4.68]
            default: break
            }
            places[0]["access"] = access; result["places"] = places; envelope["route"] = result
            if mutation == "unknown" { XCTAssertNoThrow(try validateProvenanceFixture(envelope)) }
            else { XCTAssertThrowsError(try validateProvenanceFixture(envelope), mutation) }
        }
    }

    func testGermanPortedPhotoLicenseKeepsExactURLAndWikidataIdentity() throws {
        let envelope = try WikidataPlanningFixture.envelope(photo: true)
        let route = try validateProvenanceFixture(envelope)
        let stop = try XCTUnwrap(route.dynamicResearchStops.first)
        let photo = try XCTUnwrap(stop.photo)
        XCTAssertEqual(photo.license, "CC BY 3.0 de")
        XCTAssertEqual(photo.licenseURL.absoluteString, "https://creativecommons.org/licenses/by/3.0/de/")
        for mutation in ["generic_license_url", "other_port", "qid", "query", "filename"] {
            var invalid = envelope, result = invalid["route"] as! [String: Any]
            var places = result["places"] as! [[String: Any]], changed = places[0]["photo"] as! [String: Any]
            switch mutation {
            case "generic_license_url": changed["licenseURL"] = "https://creativecommons.org/licenses/by/3.0/"
            case "other_port": changed["licenseURL"] = "https://creativecommons.org/licenses/by/3.0/at/"
            case "qid": changed["placeSourceURL"] = "https://www.wikidata.org/wiki/Q64"
            case "query": changed["url"] = (changed["url"] as! String) + "?unexpected=1"
            default: changed["url"] = "https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Other.jpg/800px-Other.jpg"
            }
            places[0]["photo"] = changed; result["places"] = places; invalid["route"] = result
            XCTAssertThrowsError(try validateProvenanceFixture(invalid), mutation)
        }
    }

    private func validateProvenanceFixture(_ object: [String: Any]) throws -> TrailRoute {
        try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: object),
            request: request, start: start, end: nil, context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: true).suggestion.route
    }

    func testOriginalPromptsAndEnumsSurviveNativeContractEncoding() throws {
        for prompt in ["Find me a walk near our village with a hilltop stop, then return.",
                       "Eine Runde ab meinem Dorf, mit Wasserfall und einem ruhigen Rückweg."] {
            let data = try BackendDynamicResearchPlanningClient.requestBody(prompt: prompt, request: request,
                start: start, end: nil, context: .unspecified)
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(body["schemaVersion"] as? Int, 3)
            XCTAssertEqual(body["researchMode"] as? String, "web_and_map")
            XCTAssertEqual(body["locationName"] as? String, request.startQuery)
            XCTAssertEqual(body["prompt"] as? String, prompt)
            XCTAssertEqual(body["parserSource"] as? String, "remoteAI")
            let intent = try XCTUnwrap(body["intent"] as? [String: Any])
            XCTAssertEqual(intent["activityType"] as? String, "hiking")
            XCTAssertEqual(intent["routeType"] as? String, "loop")
            XCTAssertEqual(intent["difficulty"] as? String, "moderate")
            XCTAssertTrue(body["end"] is NSNull)
        }
    }

    func testSelectedInterfaceLanguageEncodesNativeManeuverLocaleWithoutChangingIntent() throws {
        let suite = "InstructionLanguage.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = AppLanguageController(defaults: defaults)
        // Prompt language and UI language deliberately differ.
        let prompt = "Plan a loop from São Vicente with a waterfall."
        var bodies: [[String: Any]] = []
        for language in [AppLanguage.german, .english] {
            controller.select(language)
            let data = try BackendDynamicResearchPlanningClient.requestBody(prompt: prompt, request: request,
                start: start, end: nil, context: .unspecified, language: controller.language)
            var body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(body.removeValue(forKey: "locale") as? String, language.rawValue)
            XCTAssertEqual(body["prompt"] as? String, prompt)
            XCTAssertEqual(body["locationName"] as? String, request.startQuery)
            bodies.append(body)
        }
        XCTAssertEqual(try JSONSerialization.data(withJSONObject: bodies[0], options: [.sortedKeys]),
                       try JSONSerialization.data(withJSONObject: bodies[1], options: [.sortedKeys]))
    }

    func testOlderNativeCallerDefaultsToEnglishAndUnsupportedLocaleCannotBeEncoded() throws {
        let data = try BackendDynamicResearchPlanningClient.requestBody(prompt: "Eine Runde bitte", request: request,
            start: start, end: nil, context: .unspecified)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(body["locale"] as? String, "en")
        for unsupported in ["fr", "de-DE", "EN", "", "de;en"] {
            XCTAssertNil(AppLanguage(rawValue: unsupported))
        }
    }

    func testProviderManeuversRemainVerbatimAndFingerprintBound() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var rawRoute = try XCTUnwrap(envelope["route"] as? [String: Any])
        var path = try XCTUnwrap(rawRoute["path"] as? [String: Any])
        var instructions = try XCTUnwrap(path["instructions"] as? [[String: Any]])
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        var routes: [TrailRoute] = []
        for text in ["Continue", "Geradeaus auf dem markierten Weg"] {
            instructions[0]["text"] = text
            path["instructions"] = instructions; rawRoute["path"] = path; envelope["route"] = rawRoute
            let route = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
                request: request, start: start, end: nil, context: .unspecified, now: now).suggestion.route
            XCTAssertEqual(route.routeInstructions.first?.text, text)
            XCTAssertEqual(route.withPlanningMetadata(nil).routeInstructions, route.routeInstructions)
            routes.append(route)
        }
        XCTAssertEqual(routes[0].path, routes[1].path)
        XCTAssertEqual(routes[0].distanceKilometers, routes[1].distanceKilometers)
        XCTAssertNotEqual(RouteGuidanceFingerprint.make(path: routes[0].path, instructions: routes[0].routeInstructions),
                          RouteGuidanceFingerprint.make(path: routes[1].path, instructions: routes[1].routeInstructions))
    }

    func testRouteSelectedByTheBackendItselfIsAcceptedAndDisclosed() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        let modelRoute = try validateProvenanceFixture(envelope)
        XCTAssertEqual(modelRoute.dynamicRouteOutcome?.selectedByApplication, false)

        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload["plannerSource"] = "application_selection"
        envelope["route"] = payload
        let route = try validateProvenanceFixture(envelope)
        // The same measured route, marked as chosen without the planning assistant.
        XCTAssertEqual(route.path, modelRoute.path)
        XCTAssertEqual(route.dynamicRouteOutcome?.selectedByApplication, true)
        XCTAssertEqual(route.dynamicRouteOutcome?.isPartial, modelRoute.dynamicRouteOutcome?.isPartial)
        let disclosure = "automatisch aus den recherchierten Orten gewählt"
        XCTAssertTrue(RouteLocalizedCopy(route: route, language: .german).outcomeDetails.contains { $0.contains(disclosure) })
        XCTAssertFalse(RouteLocalizedCopy(route: modelRoute, language: .german).outcomeDetails.contains { $0.contains(disclosure) })
    }

    func testMockProvenanceAndPlainModelSuccessCannotBecomeRoutes() throws {
        for source in ["localParser", "mock", "deterministic"] {
            let data = try JSONSerialization.data(withJSONObject: ["schemaVersion": 3, "state": "routed",
                "route": ["accepted": true, "plannerSource": source, "geometryProvider": "graphhopper"]])
            XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(data, request: request,
                start: start, end: nil, context: .unspecified))
        }
    }

    func testHardConstraintsAreEncodedWithoutRoundingOrSoftening() throws {
        let context = ResearchLedPlanningContext(maximumDistanceKm: 12.5, maximumDurationMinutes: 150,
            distanceOrigin: "prompt", preferenceOrigin: "prompt", hardAvoidances: ["majorRoads"])
        let data = try BackendDynamicResearchPlanningClient.requestBody(prompt: "At most 12.5 km, avoiding major roads.",
            request: request, start: start, end: nil, context: context)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let constraints = try XCTUnwrap(body["constraints"] as? [String: Any])
        XCTAssertEqual(constraints["maximumDistanceKm"] as? Double, 12.5)
        XCTAssertEqual(constraints["maximumDurationMinutes"] as? Double, 150)
        XCTAssertEqual(constraints["hardAvoidances"] as? [String], ["majorRoads"])
    }
    func testMeasuredBackendFixtureRetainsSourcesAndRejectsUnknownOrStaleIdentity() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        let data = try Data(contentsOf: fixtureURL)
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        let result = try BackendDynamicResearchPlanningClient.validate(data, request: request,
            start: start, end: nil, context: .unspecified, now: now)
        XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(data, request: request, start: start, end: nil, context: .unspecified, now: now, requiresWebResearch: true))
        XCTAssertTrue(result.suggestion.route.isVerifiedRoutedResult)
        XCTAssertEqual(result.suggestion.route.dynamicResearchStops.count, 3)
        let copied = result.suggestion.route.withPlanningMetadata(nil)
        XCTAssertEqual(copied.dynamicResearchStops, result.suggestion.route.dynamicResearchStops)
        XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(data, request: request,
            start: start, end: nil, context: .unspecified, now: now.addingTimeInterval(8 * 86_400)))
    }

    func testOptionalStayEvidenceBindsToNativeRouteAndFailsClosedWithoutLosingRoute() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        let data = try Data(contentsOf: fixtureURL)
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        let original = try BackendDynamicResearchPlanningClient.validate(data, request: request,
            start: start, end: nil, context: .unspecified, now: now).suggestion.route
        let stop = try XCTUnwrap(original.dynamicResearchStops.first)
        let evidence = RouteStays(schemaVersion: 1, geometryDigest: RouteStays.digest(path: original.path),
            checkedAt: "2026-09-07T01:00:00Z", coverage: "partial", maximumOffsetMeters: 2000, state: .available,
            candidates: [.init(id: stop.id, name: stop.name, category: .hut, coordinate: stop.coordinate,
                coordinateKind: "mapped_point", source: stop.source, nameKnown: true, operator: nil, website: nil,
                straightLineDistanceToPathMeters: Int(RouteStays.distanceToPath(stop.coordinate, path: original.path).rounded()))])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var response = try XCTUnwrap(object["route"] as? [String: Any])
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(evidence)) as? [String: Any])
        for valid in [true, false] {
            if !valid { raw["geometryDigest"] = String(repeating: "0", count: 64) }
            response["routeStays"] = raw
            object["route"] = response
            let route = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: object),
                request: request, start: start, end: nil, context: .unspecified, now: now).suggestion.route
            XCTAssertEqual(route.path, original.path)
            XCTAssertTrue(route.isVerifiedRoutedResult)
            XCTAssertEqual(route.routeStays?.state, valid ? .available : .unavailable)
            XCTAssertEqual(route.withPlanningMetadata(nil).routeStays, route.routeStays)
        }
    }

    func testRevisedEvidenceReferencesAndLegacyResponses() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        let data = try Data(contentsOf: fixtureURL)
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        func validate(_ object: [String: Any]) throws -> TrailRoute {
            try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: object),
                request: request, start: start, end: nil, context: .unspecified, now: now, requiresWebResearch: true).suggestion.route
        }
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let route = try validate(object)
        let evidence = try XCTUnwrap(route.dynamicWebResearch?.routeEvidence)
        XCTAssertEqual(evidence.places.last?.selection, "excluded")
        XCTAssertEqual(evidence.claims[1].placeId, "osm:node:4")
        XCTAssertNil(evidence.claims[2].placeId)
        XCTAssertFalse(route.dynamicResearchStops.contains(where: { $0.id == "osm:node:4" }))
        XCTAssertEqual(route.withPlanningMetadata(nil).dynamicWebResearch, route.dynamicWebResearch)
        for change in ["placeId", "citationIndex", "blockIndex", "id", "relationship", "selection", "routeId", "schemaVersion", "empty"] {
            var invalid = object
            var result = invalid["route"] as! [String: Any]
            var web = result["webResearch"] as! [String: Any]
            var mapping = web["routeEvidence"] as! [String: Any]
            var claims = mapping["claims"] as! [[String: Any]]
            switch change {
            case "placeId": claims[0][change] = "osm:node:999"
            case "citationIndex", "blockIndex": claims[0][change] = 99
            case "id", "relationship": claims[0][change] = "invented"
            case "selection":
                var places = mapping["places"] as! [[String: Any]]
                places[0]["selection"] = "excluded"
                mapping["places"] = places
            case "routeId": mapping[change] = "measured-1"
            case "schemaVersion": mapping[change] = 99
            default: claims = []
            }
            mapping["claims"] = claims; web["routeEvidence"] = mapping
            result["webResearch"] = web; invalid["route"] = result
            XCTAssertThrowsError(try validate(invalid), change)
        }
        var legacy = object
        var result = legacy["route"] as! [String: Any]
        var web = result["webResearch"] as! [String: Any]
        web.removeValue(forKey: "routeEvidence"); result["webResearch"] = web; legacy["route"] = result
        XCTAssertNil(try validate(legacy).dynamicWebResearch?.routeEvidence)
        web["retrievedAt"] = "2026-09-05T00:00:00Z"; result["webResearch"] = web; legacy["route"] = result
        XCTAssertNil(try validate(legacy).dynamicWebResearch)
        XCTAssertEqual(try validate(legacy).path.count, route.path.count)
    }

    func testOptionalResearchMetadataSurvivesFullNativeRouteDecoderWithoutChangingGeometry() throws {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
        var response = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent("dynamic-evidence-revised-offline.json"))) as? [String: Any])
        var rawRoute = response["route"] as! [String: Any]
        let baseline = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: response),
            request: request, start: start, end: nil, context: .unspecified,
            now: PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!, requiresWebResearch: true).suggestion.route
        var research = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent("dynamic-web-optional-metadata.json"))) as? [String: Any])
        var evidence = (rawRoute["webResearch"] as! [String: Any])["routeEvidence"] as! [String: Any]
        evidence["claims"] = [["id": "b0-c0", "blockIndex": 0, "citationIndex": 0, "placeId": NSNull(), "relationship": "unconfirmed"]]
        research["routeEvidence"] = evidence; rawRoute["webResearch"] = research; response["route"] = rawRoute
        func validate(_ value: [String: Any]) throws -> TrailRoute {
            try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: value),
                request: request, start: start, end: nil, context: .unspecified,
                now: PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!, requiresWebResearch: true).suggestion.route
        }
        let route = try validate(response)
        XCTAssertEqual(route.path, baseline.path)
        XCTAssertEqual(route.distanceKilometers, baseline.distanceKilometers)
        // Decoding assigns fresh presentation IDs. Compare every provider field,
        // preserving instruction count and order without treating UUIDs as payload.
        XCTAssertEqual(route.routeInstructions.count, baseline.routeInstructions.count)
        for (actual, expected) in zip(route.routeInstructions, baseline.routeInstructions) {
            XCTAssertEqual(actual.text, expected.text)
            XCTAssertEqual(actual.streetName, expected.streetName)
            XCTAssertEqual(actual.distanceMeters, expected.distanceMeters)
            XCTAssertEqual(actual.durationSeconds, expected.durationSeconds)
            XCTAssertEqual(actual.sign, expected.sign)
            XCTAssertEqual(actual.coordinate, expected.coordinate)
        }
        XCTAssertEqual(route.dynamicResearchStops, baseline.dynamicResearchStops)
        XCTAssertNil(route.dynamicWebResearch?.observedSearchQueries)
        XCTAssertEqual(route.dynamicWebResearch?.routeEvidence?.claims.first?.relationship, "unconfirmed")
        for relationship in ["source_identity", "source_passage"] {
            var invalid = response
            var mapping = evidence
            mapping["claims"] = [["id": "b0-c0", "blockIndex": 0, "citationIndex": 0,
                                  "placeId": "osm:node:1", "relationship": relationship]]
            var web = research; web["routeEvidence"] = mapping
            var result = rawRoute; result["webResearch"] = web; invalid["route"] = result
            XCTAssertThrowsError(try validate(invalid), relationship)
        }
    }

    func testRideReachesAStopOffTheBikeNetworkAtTheVerifiedNetworkPoint() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        let envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        var route = try XCTUnwrap(envelope["route"] as? [String: Any])
        var places = try XCTUnwrap(route["places"] as? [[String: Any]])
        let id = try XCTUnwrap(places[0]["id"] as? String)
        let onRoute = try XCTUnwrap(places[0]["coordinate"] as? [String: Any])
        let latitude = try XCTUnwrap(onRoute["latitude"] as? Double), longitude = try XCTUnwrap(onRoute["longitude"] as? Double)
        // The stop itself lies about 250 m north of the route; the route reaches the network point.
        places[0]["coordinate"] = ["latitude": latitude + 0.00225, "longitude": longitude]
        let offset = Int(CLLocation(latitude: latitude + 0.00225, longitude: longitude)
            .distance(from: CLLocation(latitude: latitude, longitude: longitude)).rounded())
        route["places"] = places
        func envelopeData(offset: Int, kind: String = "bike_network_point", visits: Bool = true) throws -> Data {
            var result = route
            if visits {
                result["stopVisits"] = [["placeId": id, "targetKind": kind, "targetReached": true, "poiVisitConfirmed": false,
                                         "targetCoordinate": onRoute, "straightLineOffsetMeters": offset]]
            }
            var copy = envelope; copy["route"] = result
            return try JSONSerialization.data(withJSONObject: copy)
        }
        let ride = rideRequest
        let now = PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!
        let result = try BackendDynamicResearchPlanningClient.validate(envelopeData(offset: offset),
            request: ride, start: start, end: nil, context: .unspecified, now: now)
        let stop = try XCTUnwrap(result.suggestion.route.dynamicResearchStops.first)
        XCTAssertEqual(stop.bikeApproach?.straightLineOffsetMeters, offset)
        XCTAssertEqual(stop.routeCoordinate.latitude, latitude)
        XCTAssertEqual(stop.coordinate.latitude, latitude + 0.00225, "the stop keeps its own mapped position")
        XCTAssertNoThrow(try BackendDynamicResearchPlanningClient.validateStoredEvidence([stop]))
        XCTAssertNoThrow(try BackendDynamicResearchPlanningClient.validateStoredEvidence([stop], on: result.suggestion.route))
        // A saved approach must still belong to a ride and lie on the saved path.
        let walk = try BackendDynamicResearchPlanningClient.validate(Data(contentsOf: fixtureURL),
            request: request, start: start, end: nil, context: .unspecified, now: now)
        XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validateStoredEvidence([stop], on: walk.suggestion.route))
        var moved = stop
        moved.bikeApproach = BikeStopApproach(coordinate: DynamicResearchCoordinate(latitude: latitude + 0.00225 + 0.0018, longitude: longitude),
                                              straightLineOffsetMeters: 200)
        XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validateStoredEvidence([moved], on: result.suggestion.route))
        // A walk, an inconsistent offset or a missing visit never accepts a stop this far away.
        for (label, data, planning) in [("walk", try envelopeData(offset: offset), request),
                                        ("offset", try envelopeData(offset: offset + 40), ride),
                                        ("missing", try envelopeData(offset: offset, visits: false), ride)] {
            XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(data,
                request: planning, start: start, end: nil, context: .unspecified, now: now), label)
        }
    }

    func testHikingProvidersPreserveSourceAndStayOutOfCycling() throws {
        for provider in [RouteProviderIdentity.openRouteService, .geoapify] {
            var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
            var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
            payload["geometryProvider"] = provider.rawValue
            envelope["route"] = payload
            let data = try JSONSerialization.data(withJSONObject: envelope)
            let result = try BackendDynamicResearchPlanningClient.validate(data, request: request,
                start: start, end: nil, context: .unspecified, now: WikidataPlanningFixture.now)
            let route = result.suggestion.route
            guard case let .routed(source) = route.provenance else { return XCTFail("Missing provenance") }
            XCTAssertEqual(source.provider, provider)
            XCTAssertTrue(route.isVerifiedRoutedResult)
            XCTAssertTrue(route.summary.contains(provider.displayName))
            XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(data, request: rideRequest,
                start: start, end: nil, context: .unspecified, now: WikidataPlanningFixture.now))
        }
    }

    func testAdvertisedFeaturesMatchTheRouteType() throws {
        func features(for request: RoutePlanningRequest, end: Coordinate? = nil) throws -> [String]? {
            let body = try JSONSerialization.jsonObject(with: BackendDynamicResearchPlanningClient.requestBody(
                prompt: "Plan a route", request: request, start: start, end: end, context: .unspecified)) as? [String: Any]
            return body?["clientFeatures"] as? [String]
        }

        let pointToPointRide = RoutePlanningRequest(routeType: .pointToPoint, startQuery: "Start", endQuery: "Finish",
            activityType: .biking, graphHopperProfile: "bike", targetDistanceKm: nil, targetDurationMinutes: nil,
            difficulty: nil, desiredFeatures: [])
        XCTAssertEqual(try features(for: rideRequest), ["bike_stop_approach", "stop_free_loop"])
        XCTAssertEqual(try features(for: pointToPointRide, end: Coordinate(latitude: 57.21, longitude: -4.68)),
                       ["bike_stop_approach"])
        XCTAssertEqual(try features(for: request), ["hiking_providers", "trail_highlights"])
        let tour = RoutePlanningRequest(routeType: .multiDay, startQuery: "Start", endQuery: "Finish",
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: nil, targetDurationMinutes: nil,
            difficulty: nil, desiredFeatures: [])
        XCTAssertEqual(try features(for: tour, end: Coordinate(latitude: 57.21, longitude: -4.68)),
                       ["hiking_providers", "trail_highlights", "six_trip_stops"])
    }

    func testFarNamedPlaceReplacesOnlyAnAssumedLoopLength() throws {
        let envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        let path = try XCTUnwrap((envelope["route"] as? [String: Any])?["path"] as? [String: Any])
        let kilometers = try XCTUnwrap(path["distance"] as? Double) / 1_000
        let data = try JSONSerialization.data(withJSONObject: envelope)
        func loop(_ target: Double, minutes: Int? = nil, activity: ActivityType = .hiking) -> RoutePlanningRequest {
            RoutePlanningRequest(routeType: .loop, startQuery: "Start", endQuery: nil, activityType: activity,
                graphHopperProfile: "foot", targetDistanceKm: target, targetDurationMinutes: minutes,
                difficulty: nil, desiredFeatures: [])
        }
        func context(_ length: AdventureIntentPreferenceFieldStateV1, places: [String] = ["Brocken"],
                     fromProfile: Bool = false) -> ResearchLedPlanningContext {
            var explicitness = AdventureIntentPreferenceExplicitnessV1.allSpecified
            explicitness.comfortableOuting = length
            return ResearchLedPlanningContext(intent: Self.intent(understanding: IntentUnderstanding(mustVisitPlaces: places),
                explicitness: explicitness), distanceFromProfile: fromProfile, preferencesFromProfile: false)
        }
        func features(_ request: RoutePlanningRequest, _ context: ResearchLedPlanningContext) throws -> [String]? {
            let body = try JSONSerialization.jsonObject(with: BackendDynamicResearchPlanningClient.requestBody(
                prompt: "Rundwanderung über den Brocken", request: request, start: start, end: nil, context: context)) as? [String: Any]
            return body?["clientFeatures"] as? [String]
        }
        func route(_ request: RoutePlanningRequest, _ context: ResearchLedPlanningContext) throws -> TrailRoute {
            try BackendDynamicResearchPlanningClient.validate(data, request: request, start: start, end: nil,
                context: context, now: WikidataPlanningFixture.now).suggestion.route
        }

        let short = loop(kilometers / 2), fitting = loop(kilometers)
        for open in [context(.omitted), context(.omitted, fromProfile: true)] {
            XCTAssertEqual(try features(short, open), ["hiking_providers", "trail_highlights", "open_loop_length"])
            // The assumed length is not shown as something the user asked for.
            XCTAssertNil(try route(short, open).planningMetadata?.targetDistanceKm)
            XCTAssertEqual(try route(fitting, open).planningMetadata?.targetDistanceKm, kilometers)
            // Too short is still wrong.
            XCTAssertThrowsError(try route(loop(kilometers * 2), open))
        }
        for (label, binding) in [("stated", context(.specified)), ("no place", context(.omitted, places: []))] {
            XCTAssertEqual(try features(short, binding), ["hiking_providers", "trail_highlights"], label)
            XCTAssertThrowsError(try route(short, binding), label)
        }
        XCTAssertEqual(try features(loop(6, minutes: 90), context(.omitted)), ["hiking_providers", "trail_highlights"])
        XCTAssertEqual(try features(loop(6, activity: .trailRunning), context(.omitted)), nil)
    }

    /// A tour over several days with `count` mapped places in visit order and a guide naming each one.
    private func tourEnvelope(stops count: Int) throws -> [String: Any] {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload.removeValue(forKey: "webResearch")
        payload["webResearchStatus"] = "unavailable"
        let template = try XCTUnwrap((payload["places"] as? [[String: Any]])?.first)
        let source = try XCTUnwrap(template["source"] as? [String: Any])
        let points = (0...(count + 1)).map { index -> [Double] in
            let share = Double(index) / Double(count + 1)
            return [start.longitude + 0.02 * share, start.latitude + 0.01 * share]
        }
        payload["places"] = (1...count).map { index -> [String: Any] in
            var place = template
            place["id"] = "osm:node:\(index)"
            place["name"] = "Offline sight \(index)"
            place["coordinate"] = ["latitude": points[index][1], "longitude": points[index][0]]
            place["source"] = source.merging(["url": "https://www.openstreetmap.org/node/\(index)"]) { _, new in new }
            return place
        }
        payload["path"] = ["distance": 1_650, "time": 1_500_000, "ascend": 25, "descend": 0,
                           "points": ["type": "LineString", "coordinates": points]] as [String: Any]
        var sections: [[String: Any]] = [["kind": "start", "text": "Du startest in Offline village."]]
        sections += (1...count).map { ["kind": "stop", "placeId": "osm:node:\($0)", "text": "Du erreichst Offline sight \($0)."] }
        sections += [["kind": "finish", "text": "Du erreichst das Ziel."], ["kind": "food", "text": "Einkehr ist kartiert."],
                     ["kind": "open", "text": "Ein Wunsch bleibt offen."], ["kind": "hints", "text": "Prüfe das Wetter vor dem Start."]]
        payload["guide"] = ["schemaVersion": 1, "language": "de", "narratedBy": "application",
                            "providers": ["graphhopper", "openstreetmap"], "sections": sections] as [String: Any]
        envelope["route"] = payload
        return envelope
    }

    private func validatedTour(_ envelope: [String: Any], routeType: TrailRouteType, activity: ActivityType = .hiking) throws -> TrailRoute {
        let request = RoutePlanningRequest(routeType: routeType, startQuery: "Offline village", endQuery: "Offline destination",
            activityType: activity, graphHopperProfile: "foot", targetDistanceKm: nil,
            targetDurationMinutes: nil, difficulty: nil, desiredFeatures: [])
        return try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: Coordinate(latitude: 57.21, longitude: -4.68), context: .unspecified,
            now: WikidataPlanningFixture.now, requiresWebResearch: true).suggestion.route
    }

    func testTourOverSeveralDaysKeepsSixStopsWithGuideMapNumbersAndRecheck() throws {
        let route = try validatedTour(tourEnvelope(stops: 6), routeType: .multiDay)
        let names = (1...6).map { "Offline sight \($0)" }
        XCTAssertEqual(route.dynamicResearchStops.map(\.name), names)
        XCTAssertEqual(RouteMapStop.stops(on: route).map(\.number), Array(1...6))
        XCTAssertEqual(RouteDetailInsights.trailStops(on: route).map(\.name), names)
        let story = try XCTUnwrap(route.guideStory)
        XCTAssertEqual(story.sections.compactMap(story.stopNumber(of:)), Array(1...6))
        XCTAssertNoThrow(try BackendDynamicResearchPlanningClient.validateStoredEvidence(route.dynamicResearchStops, on: route))
        let recheck = try JSONSerialization.jsonObject(with: BackendDynamicResearchPlanningClient.reportRequestBody(
            route: route, geometryJSON: "[]", plannedStartAt: nil, includesPlaceDetails: true)) as? [String: Any]
        XCTAssertEqual((recheck?["routePlaces"] as? [Any])?.count, 6)
    }

    func testSixStopsBelongOnlyToHikesOverSeveralDays() throws {
        XCTAssertThrowsError(try validatedTour(tourEnvelope(stops: 7), routeType: .multiDay))
        XCTAssertThrowsError(try validatedTour(tourEnvelope(stops: 4), routeType: .pointToPoint))
        XCTAssertNoThrow(try validatedTour(tourEnvelope(stops: 3), routeType: .pointToPoint))
        // The visit order on the path still counts for every stop.
        var envelope = try tourEnvelope(stops: 6)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload["places"] = try XCTUnwrap(payload["places"] as? [[String: Any]]).reversed() as [[String: Any]]
        envelope["route"] = payload
        XCTAssertThrowsError(try validatedTour(envelope, routeType: .multiDay))
    }

    func testTourWithSixStopsSurvivesSaving() async throws {
        let route = try validatedTour(tourEnvelope(stops: 6), routeType: .multiDay)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try await LocalSavedRouteStore(directoryURL: directory).save(route, at: WikidataPlanningFixture.now)
        let result = try await LocalSavedRouteStore(directoryURL: directory).load()
        XCTAssertEqual(result.skippedRecordCount, 0)
        let restored = try XCTUnwrap(result.snapshots.first?.route)
        XCTAssertEqual(restored.dynamicResearchStops, route.dynamicResearchStops)
        XCTAssertEqual(restored.guideStory, route.guideStory)
    }

    func testStopFreeBikeLoopStillRequiresVerifiedGeometryAndConsistentStopEvidence() throws {
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload.removeValue(forKey: "webResearch")
        payload["webResearchStatus"] = "unavailable"
        payload["places"] = []
        payload["stopVisits"] = []

        func validate(_ payload: [String: Any], request: RoutePlanningRequest, anchor: Coordinate? = nil,
                      context: ResearchLedPlanningContext = .unspecified) throws -> TrailRoute {
            envelope["route"] = payload
            return try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
                request: request, start: anchor ?? start, end: nil, context: context, now: WikidataPlanningFixture.now,
                requiresWebResearch: true).suggestion.route
        }

        let route = try validate(payload, request: rideRequest)
        XCTAssertTrue(route.isVerifiedRoutedResult)
        XCTAssertEqual(route.routeType, .loop)
        XCTAssertEqual(route.activity, .biking)
        XCTAssertTrue(route.dynamicResearchStops.isEmpty)
        XCTAssertEqual(route.path.first, route.path.last)
        XCTAssertThrowsError(try validate(payload, request: request))
        XCTAssertThrowsError(try validate(payload, request: rideRequest, anchor: Coordinate(latitude: 57.21, longitude: -4.68)))
        let tightDistance = ResearchLedPlanningContext(maximumDistanceKm: 5, maximumDurationMinutes: nil,
            distanceOrigin: "prompt", preferenceOrigin: "planner_suggestion")
        XCTAssertThrowsError(try validate(payload, request: rideRequest, context: tightDistance))

        var inconsistent = payload
        inconsistent["stopVisits"] = [["placeId": "osm:node:1", "targetKind": "poi"]]
        XCTAssertThrowsError(try validate(inconsistent, request: rideRequest))
        var missingPlaces = payload
        missingPlaces.removeValue(forKey: "places")
        XCTAssertThrowsError(try validate(missingPlaces, request: rideRequest))

        var applicationSelection = payload
        applicationSelection["plannerSource"] = "application_selection"
        let fallback = try validate(applicationSelection, request: rideRequest)
        XCTAssertEqual(fallback.dynamicRouteOutcome?.selectedByApplication, true)
        XCTAssertTrue(RouteLocalizedCopy(route: fallback, language: .german).outcomeExplanation
            .contains("Wanderful hat die Route automatisch ausgewählt."))
    }

    func testHikingLoopRequiresOptInAndTwoOrderedJunctionsOnTheVerifiedPath() throws {
        let hike = RoutePlanningRequest(routeType: .loop, startQuery: "Village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [.forest])
        func context(_ intent: IntentUnderstanding) -> ResearchLedPlanningContext {
            .init(intent: Self.intent(understanding: intent), distanceFromProfile: false, preferencesFromProfile: false)
        }
        let free = context(IntentUnderstanding(wishes: ["forest"]))
        let required = context(IntentUnderstanding(mustVisitPlaces: ["Summit"]))
        func optedIn(_ value: ResearchLedPlanningContext) throws -> Bool {
            let data = try BackendDynamicResearchPlanningClient.requestBody(prompt: "Loop", request: hike,
                start: start, end: nil, context: value)
            return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["allowJunctionLoop"] as? Bool == true
        }
        XCTAssertTrue(try optedIn(free))
        for value in [required, .unspecified, context(IntentUnderstanding(namedTrails: ["Trail"])),
                      context(IntentUnderstanding(companions: [.wheelchair])), context(IntentUnderstanding(wishKinds: [.peak]))] {
            XCTAssertFalse(try optedIn(value))
        }
        var envelope = try WikidataPlanningFixture.envelope(wikidata: false)
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        payload.removeValue(forKey: "webResearch")
        payload["webResearchStatus"] = "unavailable"
        payload["places"] = []
        payload["stopVisits"] = []
        payload["junctionLoop"] = true
        payload["plannerSource"] = "application_selection"
        let path = try XCTUnwrap(payload["path"] as? [String: Any])
        let points = try XCTUnwrap((path["points"] as? [String: Any])?["coordinates"] as? [[Double]])
        func target(_ index: Int) -> [String: Any] {
            ["id": "osm:node:\(index)", "coordinate": ["latitude": points[index][1], "longitude": points[index][0]]]
        }
        let a = target(points.count / 3), b = target(2 * points.count / 3)
        func validate(_ targets: [[String: Any]], _ value: ResearchLedPlanningContext) throws -> TrailRoute {
            payload["circuitEvidence"] = ["strategy": "sourced_via_circuits_v1", "shapingTargets": targets]
            envelope["route"] = payload
            return try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
                request: hike, start: start, end: nil, context: value, now: WikidataPlanningFixture.now,
                requiresWebResearch: true).suggestion.route
        }
        let route = try validate([a,b], free)
        XCTAssertTrue(route.isVerifiedRoutedResult)
        XCTAssertTrue(route.dynamicResearchStops.isEmpty)
        XCTAssertThrowsError(try validate([a,b], required))
        XCTAssertThrowsError(try validate([a], free))
        XCTAssertThrowsError(try validate([a,a], free))
        XCTAssertThrowsError(try validate([b,a], free))
        var far = b
        far["coordinate"] = ["latitude": 10.0, "longitude": 20.0]
        XCTAssertThrowsError(try validate([a,far], free))
    }

    func testDocumentedEntranceKeepsPOIIdentityAndRejectsUnrelatedBoundaryNode() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        var route = try XCTUnwrap(envelope["route"] as? [String: Any])
        var places = try XCTUnwrap(route["places"] as? [[String: Any]])
        let originalTarget = try XCTUnwrap(places[0]["coordinate"] as? [String: Any])
        let poi: [String: Any] = ["latitude": 57.213, "longitude": -4.675]
        let offset = CLLocation(latitude: 57.213, longitude: -4.675)
            .distance(from: CLLocation(latitude: 57.21, longitude: -4.68))
        var source = try XCTUnwrap(places[0]["source"] as? [String: Any])
        source["url"] = "https://www.openstreetmap.org/way/8"
        places[0]["id"] = "osm:way:8"
        places[0]["source"] = source
        places[0]["coordinate"] = poi
        let now = PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!
        func reference(_ id: String, nodes: [Int]? = nil) -> [String: Any] {
            var result: [String: Any] = ["id": id,
                "url": "https://www.openstreetmap.org/" + id.dropFirst(4).replacingOccurrences(of: ":", with: "/"),
                "version": 1, "updatedAt": "2020-01-01T00:00:00Z",
                "snapshotAt": "2026-09-07T00:00:00Z", "retrievedAt": "2026-09-07T00:00:00Z",
                "access": "yes", "activityAccess": "yes"]
            if let nodes { result["nodeIds"] = nodes }
            return result
        }
        var access: [String: Any] = ["schemaVersion": 1, "placeId": "osm:way:8", "state": "documented",
            "reason": "entrance_on_connected_path", "checkedAt": "2026-09-07T00:00:00Z",
            "evidence": [reference("osm:way:8", nodes: [1, 4, 5, 1]), reference("osm:node:1")],
            "target": ["kind": "entrance", "osmId": "osm:node:1", "coordinate": originalTarget,
                       "relationship": "entrance_node_on_poi_boundary", "straightLineOffsetMeters": Int(offset.rounded()),
                       "remainingWalkMeters": NSNull(), "poiVisitConfirmed": false]]
        places[0]["access"] = access
        route["places"] = places
        envelope["route"] = route
        let result = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: nil, context: .unspecified, now: now)
        let stop = try XCTUnwrap(result.suggestion.route.dynamicResearchStops.first)
        XCTAssertEqual(stop.id, "osm:way:8")
        XCTAssertEqual(stop.coordinate.latitude, 57.213)
        XCTAssertEqual(stop.access?.target?.coordinate.latitude, 57.21)
        XCTAssertEqual(stop.access?.target?.poiVisitConfirmed, false)
        XCTAssertNil(stop.access?.target?.remainingWalkMeters)
        access["evidence"] = [reference("osm:way:8", nodes: [4, 5, 6, 4]), reference("osm:node:1")]
        places[0]["access"] = access
        route["places"] = places
        envelope["route"] = route
        XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: nil, context: .unspecified, now: now))
    }

    func testFreshConditionsMustMatchRequestedTripTimeAndAreNotRejuvenatedOnReceipt() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        var route = try XCTUnwrap(envelope["route"] as? [String: Any])
        var scheduled = request
        scheduled.plannedStartAt = PlanningEvidenceDate.parse("2026-09-08T08:00:00Z")!
        let body = try BackendDynamicResearchPlanningClient.requestBody(prompt: "A planned walk", request: scheduled,
            start: start, end: nil, context: .unspecified)
        XCTAssertEqual((try JSONSerialization.jsonObject(with: body) as? [String: Any])?["plannedStartAt"] as? String,
                       "2026-09-08T08:00:00Z")
        var conditions: [String: Any] = ["schemaVersion": 1, "checkedAt": "2026-09-07T01:00:00Z",
            "expiresAt": "2026-09-07T02:00:00Z", "visitTime": "2026-09-08T08:00:00Z",
            "scope": "route_corridor", "coverage": "partial", "sources": [], "notices": [],
            "blockingNoticeIds": [], "limitations": ["Local sources not checked."]]
        let now = PlanningEvidenceDate.parse("2026-09-07T01:30:00Z")!
        route["localConditions"] = conditions
        envelope["route"] = route
        let validData = try JSONSerialization.data(withJSONObject: envelope)
        let result = try BackendDynamicResearchPlanningClient.validate(validData, request: scheduled,
            start: start, end: nil, context: .unspecified, now: now)
        XCTAssertEqual(result.suggestion.route.localConditions?.visitTime, "2026-09-08T08:00:00Z")
        XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(validData, request: scheduled,
            start: start, end: nil, context: .unspecified, now: now.addingTimeInterval(3600)))
        conditions["visitTime"] = "2026-09-08T09:00:00Z"
        route["localConditions"] = conditions
        envelope["route"] = route
        XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: scheduled, start: start, end: nil, context: .unspecified, now: now))
    }

    func testNewSourcePassageRemainsBoundToItsSelectedIdentity() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/dynamic-source-passage-offline.json")
        let data = try Data(contentsOf: file)
        let request = RoutePlanningRequest(routeType: .loop, startQuery: "Offline village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [])
        let result = try BackendDynamicResearchPlanningClient.validate(data, request: request,
            start: Coordinate(latitude: 57.2, longitude: -4.7), end: nil, context: .unspecified,
            now: PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!)
        let research = try XCTUnwrap(result.suggestion.route.dynamicWebResearch)
        XCTAssertEqual(research.routeEvidence?.claims.first?.relationship, "source_passage")
        XCTAssertEqual(research.routeEvidence?.claims.first?.placeId, result.suggestion.route.dynamicResearchStops.first?.id)
    }

    func testPublicSourcePassagesOutsideRegionalRegistryRemainAccepted() throws {
        // Synthetic passages only: these URLs do not assert real POI or route facts.
        for origin in ["https://www.doc.govt.nz/offline-fixture/", "https://www.nps.gov/offline-fixture/",
                       "https://www.parks.vic.gov.au/offline-fixture/"] {
            let data = try globalSourcePassageFixture(url: origin)
            let result = try validateSourcePassageFixture(data)
            let claim = try XCTUnwrap(result.suggestion.route.dynamicWebResearch?.routeEvidence?.claims.first)
            XCTAssertEqual(claim.relationship, "source_passage")
            XCTAssertEqual(claim.sourcePassage?.url.absoluteString, origin)
            XCTAssertEqual(claim.placeId, result.suggestion.route.dynamicResearchStops.first?.id)
        }
    }

    func testGlobalSourcePassagesStillRequireObservedCitationIdentityAndFreshness() throws {
        for mutation in ["unsafe_url", "other_host", "unobserved_citation", "unknown_place",
                         "unrelated_text", "unproven_method", "expired", "future"] {
            let data = try globalSourcePassageFixture(url: "https://www.doc.govt.nz/offline-fixture/", mutation: mutation)
            XCTAssertThrowsError(try validateSourcePassageFixture(data), mutation)
        }
    }

    private func globalSourcePassageFixture(url: String, mutation: String? = nil) throws -> Data {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-source-passage-offline.json")
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var route = try XCTUnwrap(envelope["route"] as? [String: Any])
        var research = try XCTUnwrap(route["webResearch"] as? [String: Any])
        var blocks = try XCTUnwrap(research["blocks"] as? [[String: Any]])
        var citations = try XCTUnwrap(blocks[0]["citations"] as? [[String: Any]])
        var evidence = try XCTUnwrap(research["routeEvidence"] as? [String: Any])
        var claims = try XCTUnwrap(evidence["claims"] as? [[String: Any]])
        var passage = try XCTUnwrap(claims[0]["sourcePassage"] as? [String: Any])
        let sourceURL = mutation == "unsafe_url" ? "https://source.local/offline-fixture/" : url
        citations[0]["url"] = sourceURL
        passage["url"] = sourceURL
        research["retrievedSourceURLs"] = [sourceURL]
        switch mutation {
        case "other_host": passage["url"] = "https://other.public.org/offline-fixture/"
        case "unobserved_citation": research["retrievedSourceURLs"] = ["https://other.public.org/offline-fixture/"]
        case "unknown_place": claims[0]["placeId"] = "osm:node:99999"
        case "unrelated_text": passage["text"] = "This passage describes another place with no identity match."
        case "unproven_method": claims[0]["identityMethod"] = "model_name_guess"
        case "expired": passage["retrievedAt"] = "2026-09-05T00:00:00Z"
        case "future": passage["retrievedAt"] = "2026-09-08T00:00:00Z"
        default: break
        }
        claims[0]["sourcePassage"] = passage
        evidence["claims"] = claims
        blocks[0]["citations"] = citations
        research["blocks"] = blocks
        research["routeEvidence"] = evidence
        route["webResearch"] = research
        envelope["route"] = route
        return try JSONSerialization.data(withJSONObject: envelope)
    }

    private func validateSourcePassageFixture(_ data: Data) throws -> DynamicResearchPlanningResult {
        let request = RoutePlanningRequest(routeType: .loop, startQuery: "Offline village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [])
        return try BackendDynamicResearchPlanningClient.validate(data, request: request,
            start: Coordinate(latitude: 57.2, longitude: -4.7), end: nil, context: .unspecified,
            now: PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!)
    }

    func testFullNativeWishAndCumulativeAscentTransport() throws {
        let prompt = "15 km Rundwanderung, höchstens 150 Höhenmeter und maximal 120 Minuten"
        let limits = ResearchPromptConstraints(prompt: prompt)
        XCTAssertEqual(limits.maximumElevationGainMeters, 150)
        XCTAssertEqual(limits.maximumDurationMinutes, 120)
        XCTAssertFalse(limits.requiresClarification)
        var request = RoutePlanningRequest(routeType: .loop, startQuery: "Ilsenburg", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 15,
            targetDurationMinutes: 110, difficulty: .easy, desiredFeatures: [.forest], avoidFeatures: [.majorRoads])
        request.plannedStartAt = Date(timeIntervalSince1970: 1_800_000_000)
        let context = ResearchLedPlanningContext(maximumDistanceKm: nil, maximumDurationMinutes: 120,
            distanceOrigin: "prompt", preferenceOrigin: "saved_profile", maximumElevationGainMeters: 150)
        let body = try BackendDynamicResearchPlanningClient.requestBody(prompt: prompt, request: request,
            start: Coordinate(latitude: 51.86, longitude: 10.68), end: nil, context: context)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["prompt"] as? String, prompt)
        let constraints = try XCTUnwrap(object["constraints"] as? [String: Any])
        XCTAssertEqual(constraints["maximumElevationGainMeters"] as? Double, 150)
        let preferences = try XCTUnwrap(object["preferences"] as? [String: Any])
        // Stable identifiers, never the display labels ("Forest", "Avoid major roads").
        XCTAssertEqual(preferences["desiredFeatures"] as? [String], ["forest"])
        XCTAssertEqual(preferences["avoidFeatures"] as? [String], ["majorRoads"])
        XCTAssertEqual(preferences["preferenceOrigin"] as? String, "saved_profile")
        XCTAssertEqual(preferences["targetDurationMinutes"] as? Int, 110)
        XCTAssertNotNil(object["plannedStartAt"] as? String)
    }

    func testWishKindsAndNamedTrailsTravelOnlyWhenTheIntentStepReturnedThem() throws {
        let start = Coordinate(latitude: 51.86, longitude: 10.68)
        func understanding(of context: ResearchLedPlanningContext) throws -> [String: Any] {
            let body = try BackendDynamicResearchPlanningClient.requestBody(prompt: "Über den Brocken mit Wasserfall",
                request: request, start: start, end: nil, context: context)
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual((object["preferences"] as? [String: Any])?["desiredFeatures"] as? [String], ["viewpoint"])
            return try XCTUnwrap(object["understanding"] as? [String: Any])
        }
        let full = IntentUnderstanding(mustVisitPlaces: ["Brocken"], wishKinds: [.waterfall, .food],
                                       requiredWishKinds: [.waterfall], namedTrails: ["Harzer Hexenstieg"])
        let sent = try understanding(of: ResearchLedPlanningContext(intent: Self.intent(understanding: full), distanceFromProfile: false, preferencesFromProfile: false))
        XCTAssertEqual(sent["wishKinds"] as? [String], ["waterfall", "food"])
        XCTAssertEqual(sent["requiredWishKinds"] as? [String], ["waterfall"])
        XCTAssertEqual(sent["namedTrails"] as? [String], ["Harzer Hexenstieg"])
        let plain = try understanding(of: ResearchLedPlanningContext(intent: Self.intent(understanding: IntentUnderstanding(mustVisitPlaces: ["Brocken"])),
            distanceFromProfile: false, preferencesFromProfile: false))
        XCTAssertNil(plain["wishKinds"])
        // Sent only when the intent step returned it, so an older backend never sees the key.
        XCTAssertNil(plain["requiredWishKinds"])
        XCTAssertNil(plain["namedTrails"])
    }

    private static func intent(understanding: IntentUnderstanding,
                               explicitness: AdventureIntentPreferenceExplicitnessV1 = .allSpecified) -> ValidatedAdventureIntent {
        ValidatedAdventureIntent(intent: AdventureIntent(rawPrompt: "Über den Brocken mit Wasserfall", parserSource: .remoteAI,
            confidence: 0.9, activityType: .hiking, routeType: .loop, startLocationQuery: "Ilsenburg", endLocationQuery: nil, regionQuery: nil,
            targetDistanceKm: 15, targetDurationMinutes: nil, difficulty: nil, desiredFeatures: [.water], avoidFeatures: [],
            preferenceExplicitness: explicitness, understanding: understanding))
    }

    func testWishCoverageIsDecodedOnlyWhenItMatchesTheMeasuredRoute() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        var route = try XCTUnwrap(object["route"] as? [String: Any])
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        let items: [[String: Any]] = [
            ["id": "kind:viewpoint", "type": "kind", "wish": "viewpoint", "status": "on_route", "reason": NSNull(),
             "place": ["id": "osm:node:1", "name": "Offline source fixture 1", "category": "viewpoint", "role": "stop",
                       "alongRouteMeters": 1_234, "distanceFromRouteMeters": 0]],
            ["id": "kind:food", "type": "kind", "wish": "food", "status": "not_found", "reason": "not_mapped_in_search_area", "place": NSNull()],
            ["id": "place:0", "type": "place", "wish": "Wilseder Berg", "status": "not_found", "reason": "ambiguous_match", "place": NSNull()],
            ["id": "trail:0", "type": "trail", "wish": "Heinrich-Heine-Weg", "status": "not_checked", "reason": "trail_not_checked", "place": NSNull()]]
        func validated(_ coverage: Any) throws -> TrailRoute {
            route["wishCoverage"] = coverage; object["route"] = route
            return try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: object), request: request,
                start: start, end: nil, context: .unspecified, now: now, requiresWebResearch: true).suggestion.route
        }
        let coverage = try XCTUnwrap(validated(["schemaVersion": 1, "language": "de", "items": items]).wishCoverage)
        XCTAssertEqual(coverage.items.map(\.status), [.onRoute, .notFound, .notFound, .notChecked])
        XCTAssertEqual(coverage.items.first?.kind, .viewpoint)
        // A stop that is not on this route, a kilometre beyond its end or an unknown kind is dropped,
        // while the verified route itself stays usable.
        var foreignStop = items; foreignStop[0]["place"] = ["id": "osm:node:99", "name": "Elsewhere", "category": "viewpoint", "role": "stop", "alongRouteMeters": 10, "distanceFromRouteMeters": 0]
        var beyondEnd = items; beyondEnd[0]["place"] = ["id": "osm:node:1", "name": "Offline source fixture 1", "category": "viewpoint", "role": "stop", "alongRouteMeters": 9_000, "distanceFromRouteMeters": 0]
        var unknownKind = items; unknownKind[1]["wish"] = "scenic"
        for invalid in [foreignStop, beyondEnd, unknownKind] {
            XCTAssertNil(try validated(["schemaVersion": 1, "language": "de", "items": invalid]).wishCoverage)
        }
        XCTAssertNil(try validated("not an object").wishCoverage)
    }

    func testGuideStoryIsKeptOnlyWhenWellFormedAndTheRouteSurvivesEitherWay() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        var route = try XCTUnwrap(object["route"] as? [String: Any])
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        let sections: [[String: Any]] = [
            ["kind": "start", "text": "Du startest in Offline village auf 242 m. Bis zum ersten Stopp sind es 1,2 km."],
            ["kind": "stop", "placeId": "osm:node:1", "text": "Bei km 1,2 erreichst du den Aussichtspunkt Offline source fixture 1."],
            ["kind": "finish", "text": "Nach 6,0 km bist du zurück am Start."],
            ["kind": "hints", "text": "Kartierte Orte sind keine Garantie für Aussicht, Zugang oder Sicherheit."]]
        func story(_ sections: [[String: Any]], providers: [String] = ["graphhopper", "openstreetmap"], narratedBy: String = "model") -> [String: Any] {
            ["schemaVersion": 1, "language": "de", "narratedBy": narratedBy, "providers": providers, "sections": sections]
        }
        func validated(_ guide: Any) throws -> TrailRoute {
            route["guide"] = guide; object["route"] = route
            return try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: object), request: request,
                start: start, end: nil, context: .unspecified, now: now, requiresWebResearch: true).suggestion.route
        }
        let kept = try XCTUnwrap(validated(story(sections)).guideStory)
        XCTAssertEqual(kept.sections.map(\.kind), [.start, .stop, .finish, .hints])
        XCTAssertEqual(kept.stopNumber(of: kept.sections[1]), 1)
        // A foreign stop, markup, a missing finish, an unknown provider or narrator: dropped, route kept.
        var foreign = sections; foreign[1]["placeId"] = "osm:node:99"
        var markup = sections; markup[0]["text"] = "<b>Du</b> startest."
        let noFinish = sections.filter { ($0["kind"] as? String) != "finish" }
        var stopWithoutPlace = sections; stopWithoutPlace[1]["placeId"] = nil
        var tooLong = sections; tooLong[0]["text"] = String(repeating: "a", count: 481)
        for invalid in [story(foreign), story(markup), story(noFinish), story(stopWithoutPlace), story(tooLong),
                        story(sections, providers: ["somewhere"]), story(sections, narratedBy: "chatbot")] {
            let checked = try validated(invalid)
            XCTAssertNil(checked.guideStory)
            XCTAssertFalse(checked.path.isEmpty)
        }
        XCTAssertNil(try validated("not an object").guideStory)
    }

    func testStopsOfTheNewSharedKindsAreAccepted() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        var route = try XCTUnwrap(object["route"] as? [String: Any])
        var places = try XCTUnwrap(route["places"] as? [[String: Any]])
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        for (category, accepted) in [("castle", true), ("food", true), ("spring", true), ("campsite", false), ("industrial", false)] {
            places[0]["category"] = category; route["places"] = places; object["route"] = route
            let attempt = { try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: object), request: self.request,
                start: self.start, end: nil, context: .unspecified, now: now, requiresWebResearch: true) }
            if accepted { XCTAssertNoThrow(try attempt(), category) } else { XCTAssertThrowsError(try attempt(), category) }
        }
    }

    func testDynamicServiceErrorsStayServiceErrors() {
        XCTAssertEqual(PlannerViewModel.recoveryKind(for: OutdoorAdventurePlanningClientFailure.timedOut, stage: .routing), .timedOut)
        XCTAssertEqual(PlannerViewModel.recoveryKind(for: OutdoorAdventurePlanningClientFailure.unavailable, stage: .routing), .routing)
        XCTAssertEqual(PlannerViewModel.recoveryKind(for: OutdoorAdventurePlanningClientFailure.invalidResponse, stage: .routing), .unverified)
        let text = PlannerViewModel.userMessage(for: OutdoorAdventurePlanningClientFailure.unavailable)
        XCTAssertTrue(text.contains("unavailable"))
        XCTAssertFalse(text.contains("No fitting route"))
    }

    func testExplicitPartialQualityReviewIsDisplayedAndUnfinishedReviewsAreRejected() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        var route = try XCTUnwrap(object["route"] as? [String: Any])
        let now = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        for decision in ["partial", "revise", "reject"] {
            route["qualityReview"] = ["schemaVersion": 1, "decision": decision,
                "summary": "This measured route is shorter than requested.", "remainingWishes": ["Requested distance is not reached."], "evidenceIds": []]
            object["route"] = route
            let data = try JSONSerialization.data(withJSONObject: object)
            if decision == "partial" {
                let result = try BackendDynamicResearchPlanningClient.validate(data, request: request,
                    start: start, end: nil, context: .unspecified, now: now, requiresWebResearch: true)
                XCTAssertTrue(result.suggestion.route.dynamicResearchExplanation?.contains("Partial match") == true)
                XCTAssertFalse(result.suggestion.route.dynamicResearchExplanation?.contains("Requested distance is not reached") == true)
                XCTAssertTrue(result.suggestion.explanation.contains("not all preferences are confirmed"))
            } else {
                XCTAssertThrowsError(try BackendDynamicResearchPlanningClient.validate(data, request: request,
                    start: start, end: nil, context: .unspecified, now: now, requiresWebResearch: true))
            }
        }
        let message = PlannerViewModel.userMessage(for: OutdoorAdventurePlanningClientFailure.noAcceptableRoute)
        XCTAssertTrue(message.contains("in this attempt"))
        XCTAssertTrue(message.contains("hard limits"))
    }

    func testNearbyHighlightsAreIndependentOfRoutedVisitsAndCheckedOnSparseSegments() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var payload = try XCTUnwrap(envelope["route"] as? [String: Any])
        let stops = try XCTUnwrap(payload["places"] as? [[String: Any]])
        func point(_ id: Int, _ latitude: Double) throws -> [String: Any] {
            var source = try XCTUnwrap(stops[0]["source"] as? [String: Any])
            source["url"] = "https://www.openstreetmap.org/node/\(id)"
            return ["id": "osm:node:\(id)", "name": "Ridge \(id)", "category": "viewpoint",
                    "source": source, "coordinate": ["latitude": latitude, "longitude": -4.69]]
        }
        let near = try point(101, 57.205)
        payload["nearbyHighlights"] = try [near, near, point(102, 57.25), stops[1], point(103, 57.215)]
        payload["stretches"] = [["kind": "forest", "fromMeters": 0, "toMeters": 900], ["kind": "water", "fromMeters": 200, "toMeters": 9_000_000]]
        envelope["route"] = payload
        let now = try XCTUnwrap(PlanningEvidenceDate.parse("2026-09-07T01:00:00Z"))
        let route = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
            request: request, start: start, end: nil, context: .unspecified, now: now).suggestion.route
        XCTAssertEqual(route.dynamicResearchStops.count, 3)
        XCTAssertEqual(route.nearbyHighlights.map(\.id), ["osm:node:101", "osm:node:103"])
        XCTAssertEqual(route.withPlanningMetadata(nil).nearbyHighlights, route.nearbyHighlights)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try await LocalSavedRouteStore(directoryURL: directory).save(route, at: now)
        let saved = try await LocalSavedRouteStore(directoryURL: directory).load()
        XCTAssertEqual(saved.snapshots.first?.route.nearbyHighlights, route.nearbyHighlights)
        XCTAssertEqual(route.stretches, [RouteStretch(kind: .forest, fromMeters: 0, toMeters: 900)])
        XCTAssertEqual(route.withPlanningMetadata(nil).stretches, route.stretches)
        XCTAssertEqual(saved.snapshots.first?.route.stretches, route.stretches)
        // One list in walking order, each place with its distance from the way.
        let rows = RouteDetailInsights.trailHighlights(on: route)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows.map(\.kilometers), rows.map(\.kilometers).sorted())
        // The winding path keeps the stops in their order and shows the highlights between them.
        let stations = RouteDetailInsights.trailStations(on: route)
        XCTAssertEqual(stations.count, 6)
        XCTAssertEqual(stations.compactMap { if case let .stop(stop) = $0 { stop.number } else { nil } }, [1, 2, 3])
        XCTAssertEqual(Set(stations.compactMap { if case let .highlight(row) = $0 { row.id } else { nil } }), Set(rows.map(\.id)))
        XCTAssertGreaterThan(RouteDetailInsights.path(beside: rows[0], on: route.path).count, 1)
    }

    func testTheWindingPathShowsHighlightsWithoutStopsAndLeavesOutTheShortestParts() {
        var route = TrailRoute(
            id: UUID(), provenance: .demo(.testFixture), title: "Fixture", location: "Fixture",
            activity: .hiking, distanceKilometers: 11, elevationGainMeters: 0, durationHours: 3,
            difficulty: .easy, routeType: .loop, summary: "", whyItMatches: "", highlights: [],
            waypoints: [], days: [], safetyNotes: [], elevationProfile: [],
            path: (0...100).map { GeoPoint(latitude: 50 + Double($0) / 1_000, longitude: 10) })
        XCTAssertTrue(RouteDetailInsights.trailStations(on: route).isEmpty)
        route.stretches = (0..<10).map { RouteStretch(kind: $0.isMultiple(of: 2) ? .forest : .water, fromMeters: Double($0) * 1_000, toMeters: Double($0) * 1_000 + 400 + Double($0) * 10) }
        let stations = RouteDetailInsights.trailStations(on: route)
        XCTAssertEqual(stations.map(\.id), route.stretches.suffix(8).map { RouteDetailInsights.TrailHighlight.stretch($0).id })
        let part = RouteDetailInsights.path(beside: .stretch(route.stretches[3]), on: route.path)
        XCTAssertEqual(part.first?.latitude ?? 0, 50.026, accuracy: 0.002)
        XCTAssertEqual(part.last?.latitude ?? 0, 50.031, accuracy: 0.002)
    }

    func testStopsInsideSparseSegmentsRemainAcceptedWithoutWeakeningOrderOrDistance() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-research-offline.json")
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var route = try XCTUnwrap(envelope["route"] as? [String: Any])
        var stops = try XCTUnwrap(route["places"] as? [[String: Any]])
        // Midpoint of the first ~1.6 km segment: >800 m from either vertex.
        stops[0]["coordinate"] = ["latitude": 57.205, "longitude": -4.69]
        let now = PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!
        func validate(_ places: [[String: Any]]) throws -> DynamicResearchPlanningResult {
            route["places"] = places; envelope["route"] = route
            return try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
                request: request, start: start, end: nil, context: .unspecified, now: now)
        }
        let valid = try validate(stops)
        XCTAssertEqual(valid.suggestion.route.dynamicResearchStops.count, 3)
        XCTAssertEqual(valid.suggestion.route.dynamicResearchStops.first?.coordinate.latitude, 57.205)
        XCTAssertThrowsError(try validate([stops[1], stops[0], stops[2]]), "Reversed stops remain invalid")
        stops[0]["coordinate"] = ["latitude": 57.3, "longitude": -4.69]
        XCTAssertThrowsError(try validate(stops), "Off-route stops remain invalid")
    }

    func testQualityReviewCannotPromoteUnverifiedSafetyOrWaterClaims() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var route = try XCTUnwrap(envelope["route"] as? [String: Any])
        let now = PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!
        for decision in ["complete", "partial"] {
            for claim in ["This route is guaranteed safe and has drinking water.",
                          "Die Strecke ist garantiert sicher; Trinkwasser ist überall verfügbar.",
                          "Water can be drunk without treatment and all trails are open."] {
                route["qualityReview"] = ["schemaVersion": 1, "decision": decision,
                    "summary": claim, "remainingWishes": [claim], "evidenceIds": []]
                route["explanation"] = claim
                envelope["route"] = route
                let result = try BackendDynamicResearchPlanningClient.validate(JSONSerialization.data(withJSONObject: envelope),
                    request: request, start: start, end: nil, context: .unspecified, now: now, requiresWebResearch: true)
                let explanation = try XCTUnwrap(result.suggestion.route.dynamicResearchExplanation)
                XCTAssertFalse(explanation.contains(claim))
                XCTAssertFalse(result.suggestion.explanation.contains(claim))
                // The stored planning explanation is explicitly English; the host
                // device locale must not change this expected decimal separator.
                let englishDistance = RouteLocalizedCopy(route: result.suggestion.route, language: .english).distance
                XCTAssertTrue(explanation.contains(englishDistance))
                XCTAssertTrue(explanation.contains("drinking water availability are not verified"))
                XCTAssertEqual(explanation.contains("Partial match"), decision == "partial")
                XCTAssertEqual(result.suggestion.route.dynamicRouteOutcome,
                               DynamicRouteOutcome(isPartial: decision == "partial", hasUnresolvedWishes: true))
                for language in AppLanguage.allCases {
                    let copy = RouteLocalizedCopy(route: result.suggestion.route, language: language)
                    XCTAssertFalse(copy.outcomeExplanation.contains(claim))
                    XCTAssertFalse(copy.outcomeExplanation.contains("GraphHopper"))
                }
            }
        }
    }

    func testOptionalCurrentResearchAttributionIsDecodedValidatedAndNotPersisted() throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-web-optional-metadata.json")
        let web = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        let conditions: [String: Any] = ["schemaVersion": 1, "checkedAt": "2026-09-07T01:00:00Z",
            "expiresAt": "2026-09-07T02:00:00Z", "visitTime": NSNull(), "scope": "route_corridor", "coverage": "partial",
            "sources": [], "notices": [], "blockingNoticeIds": [], "limitations": [], "researchEvidence": web]
        let decoded = try JSONDecoder().decode(RouteLocalConditions.self, from: JSONSerialization.data(withJSONObject: conditions))
        try decoded.validate()
        XCTAssertNil(decoded.researchEvidence?.observedSearchQueries)
        XCTAssertEqual(decoded.researchEvidence?.blocks.first?.citations.first?.scope, .source)
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any])
        XCTAssertNil(saved["researchEvidence"])
    }

    func testCurrentResearchAttributionIsDecodedValidatedAndNotPersisted() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        let route = try XCTUnwrap(object["route"] as? [String: Any])
        let web = try XCTUnwrap(route["webResearch"] as? [String: Any])
        let conditions: [String: Any] = ["schemaVersion": 1, "checkedAt": "2026-09-07T01:00:00Z",
            "expiresAt": "2026-09-07T02:00:00Z", "visitTime": NSNull(), "scope": "route_corridor", "coverage": "partial",
            "sources": [], "notices": [], "blockingNoticeIds": [], "limitations": [], "researchEvidence": web]
        let decoded = try JSONDecoder().decode(RouteLocalConditions.self, from: JSONSerialization.data(withJSONObject: conditions))
        try decoded.validate()
        XCTAssertNotNil(decoded.researchEvidence)
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any])
        XCTAssertNil(saved["researchEvidence"])
        XCTAssertNotNil(saved["checkedAt"])
    }

}

// Shared synthetic route fixture: preserves the original measured geometry;
// changes only one sourced identity, never claims a live Wikidata route.
enum WikidataPlanningFixture {
    static var now: Date { PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")! }
    static func envelope(wikidata: Bool = true, photo: Bool = false) throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/dynamic-evidence-revised-offline.json")
        let original = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        func identities(_ value: Any) -> Any {
            if let object = value as? [String: Any] { return object.mapValues(identities) }
            if let array = value as? [Any] { return array.map(identities) }
            if let string = value as? String {
                if string == "osm:node:1" { return "wikidata:Q42" }
                if string == "https://www.openstreetmap.org/node/1" { return "https://www.wikidata.org/wiki/Q42" }
            }
            return value
        }
        var envelope = (wikidata ? identities(original) : original) as! [String: Any]
        guard wikidata else { return envelope }
        var result = envelope["route"] as! [String: Any], places = result["places"] as! [[String: Any]]
        places[0]["category"] = "named_place"; places[0]["wikidataId"] = "Q42"
        places[0]["coordinateKind"] = "entity_coordinate"
        places[0]["coordinatePrecisionDegrees"] = 0.00001
        let coordinate = places[0]["coordinate"] as! [String: Double]
        places[0]["coordinatePrecisionMeters"] = Int(ceil(0.00001 * 111320 * hypot(1, cos(coordinate["latitude"]! * .pi / 180))))
        places[0]["source"] = ["provider": "wikidata", "url": "https://www.wikidata.org/wiki/Q42", "license": "CC0",
            "attribution": "Wikidata contributors", "revision": 123, "updatedAt": "2010-01-01T00:00:00Z", "retrievedAt": "2026-09-07T00:00:00Z"]
        if photo {
            places[0]["photo"] = ["url": "https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Example.jpg/800px-Example.jpg",
                "sourceURL": "https://commons.wikimedia.org/wiki/File:Example.jpg", "license": "CC BY 3.0 de",
                "licenseURL": "https://creativecommons.org/licenses/by/3.0/de/", "credit": "Offline photographer",
                "placeSourceURL": "https://www.wikidata.org/wiki/Q42"]
        }
        result["places"] = places; envelope["route"] = result
        return envelope
    }
}
