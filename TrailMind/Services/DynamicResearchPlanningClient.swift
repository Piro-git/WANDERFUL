import Foundation
import CryptoKit
import CoreLocation

nonisolated struct DynamicResearchCoordinate: Codable, Hashable, Sendable {
    let latitude: Double
    let longitude: Double

    var isValid: Bool {
        latitude.isFinite && longitude.isFinite && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

/// Where a ride leaves the bike network for a stop that no rideable way reaches: the point at
/// which the routing service joined the stop to the network. The straight line from there to
/// the stop is not part of the route and is not a walking distance.
nonisolated struct BikeStopApproach: Codable, Hashable, Sendable {
    static let maximumOffsetMeters = 400
    let coordinate: DynamicResearchCoordinate
    let straightLineOffsetMeters: Int

    func isConsistent(with stop: DynamicResearchCoordinate) -> Bool {
        guard coordinate.isValid, stop.isValid, (1...Self.maximumOffsetMeters).contains(straightLineOffsetMeters) else { return false }
        let measured = CLLocation(latitude: stop.latitude, longitude: stop.longitude)
            .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
        return abs(measured - Double(straightLineOffsetMeters)) <= 5
    }
}

nonisolated struct DynamicResearchStop: Codable, Hashable, Identifiable, Sendable {
    /// The most stops one route can have. A day out keeps three.
    static let maximumPerRoute = 6

    struct Source: Codable, Hashable, Sendable {
        enum Provenance: Hashable, Sendable {
            case openStreetMap(version: Int, snapshotAt: String)
            case wikidata(revision: Int)
            /// An OSM record delivered by Geoapify, which publishes no OSM version,
            /// edit time or data date. Those stay absent instead of being estimated.
            case geoapify
        }
        let provider: String
        let url: URL
        let license: String
        let attribution: String
        let updatedAt: String?
        let retrievedAt: String
        let provenance: Provenance

        var version: Int? {
            if case let .openStreetMap(version, _) = provenance { return version }
            return nil
        }
        var snapshotAt: String? {
            if case let .openStreetMap(_, snapshotAt) = provenance { return snapshotAt }
            return nil
        }
        var revision: Int? {
            if case let .wikidata(revision) = provenance { return revision }
            return nil
        }
        var isGeoapify: Bool { provenance == .geoapify }

        // Preserve the existing OSM initializer and wire representation.
        init(provider: String, url: URL, license: String, attribution: String, version: Int,
             updatedAt: String, retrievedAt: String, snapshotAt: String) {
            self.provider = provider; self.url = url; self.license = license; self.attribution = attribution
            self.updatedAt = updatedAt; self.retrievedAt = retrievedAt
            provenance = .openStreetMap(version: version, snapshotAt: snapshotAt)
        }

        private enum CodingKeys: String, CodingKey {
            case provider, url, license, attribution, version, revision, updatedAt, retrievedAt, snapshotAt, distributor
        }
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            provider = try values.decode(String.self, forKey: .provider)
            url = try values.decode(URL.self, forKey: .url)
            license = try values.decode(String.self, forKey: .license)
            attribution = try values.decode(String.self, forKey: .attribution)
            retrievedAt = try values.decode(String.self, forKey: .retrievedAt)
            switch provider {
            case "openstreetmap" where values.contains(.distributor):
                guard try values.decode(String.self, forKey: .distributor) == "geoapify",
                      !values.contains(.revision), !values.contains(.version),
                      !values.contains(.snapshotAt), !values.contains(.updatedAt) else {
                    throw DecodingError.dataCorruptedError(forKey: .distributor, in: values, debugDescription: "Unsupported distributor provenance")
                }
                updatedAt = nil
                provenance = .geoapify
            case "openstreetmap":
                guard !values.contains(.revision) else {
                    throw DecodingError.dataCorruptedError(forKey: .revision, in: values, debugDescription: "Mixed source provenance")
                }
                updatedAt = try values.decode(String.self, forKey: .updatedAt)
                provenance = .openStreetMap(version: try values.decode(Int.self, forKey: .version),
                                            snapshotAt: try values.decode(String.self, forKey: .snapshotAt))
            case "wikidata":
                updatedAt = try values.decode(String.self, forKey: .updatedAt)
                guard !values.contains(.version), !values.contains(.snapshotAt) else {
                    throw DecodingError.dataCorruptedError(forKey: .provider, in: values, debugDescription: "Wikidata has no OSM snapshot")
                }
                provenance = .wikidata(revision: try values.decode(Int.self, forKey: .revision))
            default:
                throw DecodingError.dataCorruptedError(forKey: .provider, in: values, debugDescription: "Unsupported place source")
            }
        }
        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(provider, forKey: .provider); try values.encode(url, forKey: .url)
            try values.encode(license, forKey: .license); try values.encode(attribution, forKey: .attribution)
            try values.encodeIfPresent(updatedAt, forKey: .updatedAt); try values.encode(retrievedAt, forKey: .retrievedAt)
            switch provenance {
            case let .openStreetMap(version, snapshotAt):
                try values.encode(version, forKey: .version); try values.encode(snapshotAt, forKey: .snapshotAt)
            case let .wikidata(revision):
                try values.encode(revision, forKey: .revision)
            case .geoapify:
                try values.encode("geoapify", forKey: .distributor)
            }
        }
    }
    struct Photo: Codable, Hashable, Sendable {
        let url: URL
        let sourceURL: URL
        let license: String
        let licenseURL: URL
        let credit: String
        let placeSourceURL: URL
    }
    let id: String
    let name: String
    let category: String
    let wikidataId: String?
    let commonsFile: String?
    let coordinate: DynamicResearchCoordinate
    let coordinateKind: String?
    let coordinatePrecisionDegrees: Double?
    let coordinatePrecisionMeters: Int?
    let source: Source
    let photo: Photo?
    var access: RouteAccessEvidence? = nil
    /// Set only from a verified backend stop visit of a ride, never from the place record.
    var bikeApproach: BikeStopApproach? = nil

    /// The point the route actually reaches for this stop.
    var routeCoordinate: DynamicResearchCoordinate { bikeApproach?.coordinate ?? coordinate }

    init(
        id: String,
        name: String,
        category: String,
        wikidataId: String?,
        commonsFile: String? = nil,
        coordinate: DynamicResearchCoordinate,
        source: Source,
        photo: Photo?,
        access: RouteAccessEvidence? = nil,
        coordinateKind: String? = nil,
        coordinatePrecisionDegrees: Double? = nil,
        coordinatePrecisionMeters: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.wikidataId = wikidataId
        self.commonsFile = commonsFile
        self.coordinate = coordinate
        self.coordinateKind = coordinateKind
        self.coordinatePrecisionDegrees = coordinatePrecisionDegrees
        self.coordinatePrecisionMeters = coordinatePrecisionMeters
        self.source = source
        self.photo = photo
        self.access = access
    }

    static func canonicalSourceURL(for id: String) -> String? {
        if id.range(of: "^osm:(node|way|relation):[1-9][0-9]*$", options: .regularExpression) != nil {
            return "https://www.openstreetmap.org/" + id.dropFirst(4).replacingOccurrences(of: ":", with: "/")
        }
        if id.range(of: "^wikidata:Q[1-9][0-9]{0,15}$", options: .regularExpression) != nil {
            return "https://www.wikidata.org/wiki/" + id.dropFirst(9)
        }
        return nil
    }

    func hasValidSource(at now: Date, requireFresh: Bool) -> Bool {
        guard let canonicalURL = Self.canonicalSourceURL(for: id), source.url.absoluteString == canonicalURL else { return false }
        switch source.provenance {
        case let .openStreetMap(version, snapshotAt):
            guard source.provider == "openstreetmap", source.license == "ODbL-1.0", id.hasPrefix("osm:") else { return false }
            // Stored OSM records retain their existing identity-only validation.
            guard requireFresh else { return true }
            let dates = ISO8601DateFormatter(); dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            guard version > 0, source.attribution == "© OpenStreetMap contributors",
                  let snapshot = dates.date(from: snapshotAt), let retrieved = dates.date(from: source.retrievedAt) else { return false }
            return snapshot <= now.addingTimeInterval(300) && now.timeIntervalSince(snapshot) <= 7 * 86_400 &&
                retrieved <= now.addingTimeInterval(300) && now.timeIntervalSince(retrieved) <= 86_400
        case .geoapify:
            guard source.provider == "openstreetmap", source.license == "ODbL-1.0", id.hasPrefix("osm:"),
                  source.attribution == "© OpenStreetMap contributors", source.updatedAt == nil,
                  let retrieved = PlanningEvidenceDate.parse(source.retrievedAt),
                  retrieved <= now.addingTimeInterval(300) else { return false }
            return !requireFresh || now.timeIntervalSince(retrieved) <= 86_400
        case let .wikidata(revision):
            // Named resolutions and Wikidata area discovery (waterfall, lake, castle, cave, gorge).
            guard source.provider == "wikidata", source.license == "CC0", source.attribution == "Wikidata contributors",
                  id.hasPrefix("wikidata:"), wikidataId == String(id.dropFirst(9)),
                  ["named_place", "waterfall", "lake", "castle", "cave", "gorge"].contains(category),
                  coordinateKind == "entity_coordinate", commonsFile == nil,
                  revision > 0, revision <= 9_007_199_254_740_991,
                  let degrees = coordinatePrecisionDegrees, degrees.isFinite, degrees > 0,
                  let meters = coordinatePrecisionMeters, (1...100).contains(meters),
                  ceil(degrees * 111320 * hypot(1, cos(coordinate.latitude * .pi / 180))) == Double(meters),
                  let modified = PlanningEvidenceDate.parse(source.updatedAt),
                  let retrieved = PlanningEvidenceDate.parse(source.retrievedAt),
                  modified <= retrieved.addingTimeInterval(300), retrieved <= now.addingTimeInterval(300),
                  !requireFresh || now.timeIntervalSince(retrieved) <= 86_400 else { return false }
            return true
        }
    }
}

struct DynamicResearchPlanningResult: @unchecked Sendable {
    let suggestion: RouteSuggestion
    var alternatives: [RouteSuggestion] = []
    var suggestions: [RouteSuggestion] { [suggestion] + alternatives }
    /// The start research chose because the user left it open.
    var start: ResearchRouteStart?
    /// A start that makes a long day shorter, beside the user's own start.
    var closerStart: ResearchRouteStart?
}

/// User-facing copy from a recognized research failure in the planning API.
struct DynamicResearchServiceFailure: LocalizedError {
    let message: String
    let allowsStandardRoutingFallback: Bool

    init(message: String, allowsStandardRoutingFallback: Bool = true) {
        self.message = message
        self.allowsStandardRoutingFallback = allowsStandardRoutingFallback
    }

    var errorDescription: String? { message }
}

protocol DynamicResearchPlanning: Sendable {
    func validateConfiguration() throws
    func recheck(route: TrailRoute, plannedStartAt: Date?) async throws -> RouteLocalConditions
    func plan(prompt: String, request: RoutePlanningRequest, start: Coordinate,
              end: Coordinate?, context: ResearchLedPlanningContext, language: AppLanguage) async throws -> DynamicResearchPlanningResult
}

extension DynamicResearchPlanning {
    // Preserve older callers without inferring language from the prompt.
    func plan(prompt: String, request: RoutePlanningRequest, start: Coordinate,
              end: Coordinate?, context: ResearchLedPlanningContext) async throws -> DynamicResearchPlanningResult {
        try await plan(prompt: prompt, request: request, start: start, end: end,
                       context: context, language: .english)
    }
    func validateConfiguration() throws {}
    func recheck(route: TrailRoute, plannedStartAt: Date?) async throws -> RouteLocalConditions {
        throw OutdoorAdventurePlanningClientFailure.unavailable
    }
}

struct BackendDynamicResearchPlanningClient: DynamicResearchPlanning {
    let baseURL: URL
    let session: URLSession
    let authorizer: any RouteSessionAuthorizing
    private let allowsReportCheck: @Sendable () -> Bool

    init(baseURL: URL, session: URLSession, authorizer: any RouteSessionAuthorizing,
         allowsReportCheck: @escaping @Sendable () -> Bool = { OnlinePlanningConsent.isGranted() }) {
        self.baseURL = baseURL
        self.session = session
        self.authorizer = authorizer
        self.allowsReportCheck = allowsReportCheck
    }

    private var planningEndpointURL: URL {
        #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
        baseURL.appendingPathComponent(OwnerResearchTransportPaths.planning)
        #else
        baseURL.appendingPathComponent("api/llm-plan-route")
        #endif
    }

    func plan(prompt: String, request: RoutePlanningRequest, start: Coordinate,
              end: Coordinate?, context: ResearchLedPlanningContext, language: AppLanguage = .english) async throws -> DynamicResearchPlanningResult {
        try Task.checkCancellation()
        guard (request.routeType == .loop && end == nil) || (request.routeType != .loop && end != nil) else {
            throw OutdoorAdventurePlanningClientFailure.rejected
        }
        let prompt = Self.researchPrompt(prompt, for: request.routeType, language: language)
        // Encode once. Only an explicit pre-provider expiry can trigger one fresh session.
        let body = try Self.requestBody(prompt: prompt, request: request, start: start, end: end, context: context, language: language)
        for attempt in 0...1 {
            let authorization = try await authorizer.authorization(cost: 12)
            try Task.checkCancellation()
            var http = URLRequest(url: planningEndpointURL)
            http.httpMethod = "POST"
            http.httpShouldHandleCookies = false
            http.timeoutInterval = 160
            http.setValue("application/json", forHTTPHeaderField: "Content-Type")
            http.setValue("application/json", forHTTPHeaderField: "Accept")
            http.setValue("TrailMindRouteSession \(authorization.token)", forHTTPHeaderField: "Authorization")
            http.setValue(authorization.requestID.uuidString, forHTTPHeaderField: "X-TrailMind-Request-ID")
            http.httpBody = body
            do {
                let (data, response) = try await BoundedRouteHTTPTransport(session: session, limits: .standard, rejectsRedirects: true).data(for: http)
                guard let response = response as? HTTPURLResponse else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
                if response.statusCode == 401 {
                    let envelope = try? JSONDecoder().decode(SessionErrorEnvelope.self, from: data)
                    await authorizer.invalidate(token: authorization.token)
                    if attempt == 0, envelope?.error.code == "route_session_expired" {
                        try Task.checkCancellation()
                        continue
                    }
                    throw OutdoorAdventurePlanningClientFailure.authorizationFailed
                }
                guard response.statusCode == 200 else {
                    let failure = (try? JSONDecoder().decode(SessionErrorEnvelope.self, from: data))?.error
                    if response.statusCode == 422, let failure, failure.code == "expedition_mountaineering" {
                        let message = failure.message ?? (language == .german
                            ? "Wanderful kann keine Gipfelroute für diese Expedition planen."
                            : "Wanderful cannot plan a summit route for this expedition.")
                        throw DynamicResearchServiceFailure(message: message, allowsStandardRoutingFallback: false)
                    }
                    let researchFallback: OutdoorAdventurePlanningClientFailure? = switch (response.statusCode, failure?.code) {
                    case (422, "research_no_acceptable_route"): .noAcceptableRoute
                    case (503, "research_unavailable"): .unavailable
                    default: nil
                    }
                    if let researchFallback {
                        if let message = failure?.message, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            throw DynamicResearchServiceFailure(message: message)
                        }
                        throw researchFallback
                    }
                    switch response.statusCode {
                    case 403: throw OutdoorAdventurePlanningClientFailure.authorizationFailed
                    case 504: throw OutdoorAdventurePlanningClientFailure.timedOut
                    case 429: throw OutdoorAdventurePlanningClientFailure.rateLimited
                    case 400, 409, 422: throw OutdoorAdventurePlanningClientFailure.rejected
                    case 499: throw CancellationError()
                    default: throw OutdoorAdventurePlanningClientFailure.unavailable
                    }
                }
                try Task.checkCancellation()
                return try Self.validate(data, request: request, start: start, end: end, context: context, requiresWebResearch: true, language: language)
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch let error as URLError where error.code == .timedOut {
                throw OutdoorAdventurePlanningClientFailure.timedOut
            } catch is URLError {
                throw OutdoorAdventurePlanningClientFailure.unavailable
            }
        }
        throw OutdoorAdventurePlanningClientFailure.authorizationFailed
    }

    // Saved routes can outlive a permission grant. Never reuse a permission
    // snapshot across authorization, a network request or a retry.
    private func checkReportPermission() throws {
        try Task.checkCancellation()
        guard allowsReportCheck() else { throw CancellationError() }
    }

    static func reportRequestBody(route: TrailRoute, geometryJSON: String, plannedStartAt: Date?,
                                  includesPlaceDetails: Bool) throws -> Data {
        var fields: [String: Any] = [
            "schemaVersion": 4, "geometryJSON": geometryJSON,
            "plannedStartAt": plannedStartAt.map { ISO8601DateFormatter().string(from: $0) } as Any? ?? NSNull()
        ]
        if includesPlaceDetails {
            fields["locationName"] = route.waypoints.first(where: { $0.kind == .start })?.name ?? route.location
            fields["routePlaces"] = route.dynamicResearchStops.map { ["name": $0.name,
                "coordinate": ["latitude": $0.coordinate.latitude, "longitude": $0.coordinate.longitude],
                "source": ["url": $0.source.url.absoluteString]] as [String: Any] }
        }
        return try JSONSerialization.data(withJSONObject: fields)
    }

    func recheck(route: TrailRoute, plannedStartAt: Date?) async throws -> RouteLocalConditions {
        try checkReportPermission()
        let geometryData = try JSONSerialization.data(withJSONObject: route.path.map { [$0.longitude, $0.latitude] })
        guard geometryData.count <= 500_000, route.path.count <= 20_000,
              let geometryJSON = String(data: geometryData, encoding: .utf8) else {
            throw OutdoorAdventurePlanningClientFailure.requestTooLarge
        }
        let digest = SHA256.hash(data: geometryData).map { String(format: "%02x", $0) }.joined()
        let body = try Self.reportRequestBody(route: route, geometryJSON: geometryJSON, plannedStartAt: plannedStartAt,
                                              includesPlaceDetails: OnlinePlanningConsent.usesReportPlaceDetails)
        for attempt in 0...1 {
            try checkReportPermission()
            let authorization = try await authorizer.authorization(cost: 12)
            var http = URLRequest(url: planningEndpointURL)
            http.httpMethod = "POST"; http.httpBody = body; http.timeoutInterval = 130
            http.setValue("application/json", forHTTPHeaderField: "Content-Type")
            http.setValue("TrailMindRouteSession \(authorization.token)", forHTTPHeaderField: "Authorization")
            http.setValue(authorization.requestID.uuidString, forHTTPHeaderField: "X-TrailMind-Request-ID")
            try checkReportPermission()
            let (data, response) = try await BoundedRouteHTTPTransport(session: session, limits: .standard, rejectsRedirects: true).data(for: http)
            try checkReportPermission()
            guard let response = response as? HTTPURLResponse else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            if response.statusCode == 401 {
                await authorizer.invalidate(token: authorization.token)
                if attempt == 0, (try? JSONDecoder().decode(SessionErrorEnvelope.self, from: data))?.error.code == "route_session_expired" { continue }
                throw OutdoorAdventurePlanningClientFailure.authorizationFailed
            }
            guard response.statusCode == 200 else { throw OutdoorAdventurePlanningClientFailure.unavailable }
            guard let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  envelope["schemaVersion"] as? Int == 4, envelope["state"] as? String == "checked",
                  envelope["geometryDigest"] as? String == digest, let raw = envelope["localConditions"] as? [String: Any] else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            let evidence = try JSONDecoder().decode(RouteLocalConditions.self, from: JSONSerialization.data(withJSONObject: raw))
            try evidence.validate()
            guard !evidence.needsRefresh(at: .now),
                  PlanningEvidenceDate.parse(evidence.visitTime) == plannedStartAt.map({ Date(timeIntervalSince1970: floor($0.timeIntervalSince1970)) }),
                  let checked = PlanningEvidenceDate.parse(evidence.checkedAt), checked <= Date.now.addingTimeInterval(300) else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            try checkReportPermission()
            return evidence
        }
        throw OutdoorAdventurePlanningClientFailure.authorizationFailed
    }

    private struct SessionErrorEnvelope: Decodable {
        struct Failure: Decodable {
            let code: String
            let message: String?

            private enum CodingKeys: String, CodingKey { case code, message }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                code = try values.decode(String.self, forKey: .code)
                message = try? values.decode(String.self, forKey: .message)
            }
        }
        let error: Failure
    }

    /// The research contract plans one A-to-B route. A picked multi-day tour travels as that
    /// route, and its prompt names the tour so the planner also looks for places to stay.
    static func researchPrompt(_ prompt: String, for routeType: TrailRouteType, language: AppLanguage) -> String {
        let folded = prompt.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        guard routeType == .multiDay,
              !["mehrtag", "ubernacht", "multi-day", "multi day", "multiday", "overnight"].contains(where: folded.contains)
        else { return prompt }
        return prompt + (language == .german ? " (mehrtägige Tour mit Übernachtung)" : " (multi-day trip with overnight stays)")
    }

    /// After "Day route" or "Plan a one-day route instead", the words may still name days
    /// ("3 Tage von Eisenach nach Blankenstein"). This wording tells research plainly that no
    /// places to stay are wanted; the backend's overnight search already honours it, so it works
    /// with deployed backends too (no new request field).
    static func oneDayResearchPrompt(_ prompt: String, language: AppLanguage) -> String {
        prompt + (language == .german ? " (ohne Übernachtung)" : " (no overnight stay)")
    }

    static func requestBody(prompt: String, request: RoutePlanningRequest, start: Coordinate,
                            end: Coordinate?, context: ResearchLedPlanningContext, language: AppLanguage = .english) throws -> Data {
        let null = NSNull()
        var intent: [String: Any] = [
            "activityType": request.activityType == .trailRunning ? "trailRunning" : request.activityType == .biking ? "biking" : "hiking",
            "routeType": request.routeType == .loop ? "loop" : "pointToPoint",
            "targetDistanceKm": request.targetDistanceKm as Any? ?? null,
            "difficulty": request.difficulty.map { $0 == .challenging ? "hard" : $0.rawValue.lowercased() } as Any? ?? null
        ]
        var body: [String: Any] = [
            "schemaVersion": 3, "parserSource": "remoteAI", "prompt": prompt, "locale": language.rawValue,
            "plannedStartAt": request.plannedStartAt.map { ISO8601DateFormatter().string(from: $0) } as Any? ?? null,
            "researchMode": "web_and_map", "locationName": request.startQuery,
            "anchor": ["latitude": start.latitude, "longitude": start.longitude],
            "end": end.map { ["latitude": $0.latitude, "longitude": $0.longitude] as Any } ?? null,
            // Stable identifiers, never display labels ("viewpoint", not "Views").
            "preferences": ["desiredFeatures": request.desiredFeatures.map(\.rawValue),
                            "avoidFeatures": request.avoidFeatures.map(\.rawValue),
                            "targetDurationMinutes": request.targetDurationMinutes as Any? ?? null,
                            "distanceOrigin": context.distanceOrigin, "preferenceOrigin": context.preferenceOrigin],
            "constraints": ["maximumDistanceKm": context.maximumDistanceKm as Any? ?? null,
                            "maximumDurationMinutes": context.maximumDurationMinutes as Any? ?? null,
                            "maximumElevationGainMeters": (context.maximumElevationGainMeters ?? ResearchPromptConstraints(prompt: prompt).maximumElevationGainMeters) as Any? ?? null, "hardAvoidances": context.hardAvoidances]
        ]
        if request.activityType == .biking {
            if let bikeType = context.understanding?.bikeType { intent["bikeType"] = bikeType.rawValue }
            if let bikeAssist = context.understanding?.bikeAssist { intent["bikeAssist"] = bikeAssist }

            var features = ["bike_stop_approach"]
            if supportsStopFreeLoop(request) { features.append("stop_free_loop") }
            body["clientFeatures"] = features
        } else if request.activityType == .hiking {
            // A hike over several days may come back with up to six places instead of three.
            var features = ["hiking_providers", "trail_highlights"]
            if request.routeType == .multiDay { features.append("six_trip_stops") }
            if acceptsOpenLoopLength(request, context: context) { features.append("open_loop_length") }
            if acceptsOpenStart(request, context: context) { features.append("open_start") }
            body["clientFeatures"] = features
        }
        body["intent"] = intent
        if let understanding = context.understanding {
            var restated: [String: Any] = [
                "mustVisitPlaces": understanding.mustVisitPlaces,
                "companions": understanding.companions.map(\.rawValue),
                "wishes": understanding.wishes
            ]
            if let summary = understanding.summary { restated["summary"] = summary }
            // Present only when the intent step returned them, which proves the backend accepts them.
            if !understanding.wishKinds.isEmpty { restated["wishKinds"] = understanding.wishKinds.map(\.rawValue) }
            if !understanding.requiredWishKinds.isEmpty {
                restated["requiredWishKinds"] = understanding.requiredWishKinds.map(\.rawValue)
            }
            if !understanding.namedTrails.isEmpty { restated["namedTrails"] = understanding.namedTrails }
            body["understanding"] = restated
        }
        if allowsJunctionLoop(request, context: context) { body["allowJunctionLoop"] = true }
        let data = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        guard data.count <= 16_384 else { throw OutdoorAdventurePlanningClientFailure.requestTooLarge }
        return data
    }

    static func validate(_ data: Data, request: RoutePlanningRequest, start: Coordinate,
                         end: Coordinate?, context: ResearchLedPlanningContext, now: Date = .now, requiresWebResearch: Bool = false,
                         language: AppLanguage = .english) throws -> DynamicResearchPlanningResult {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["schemaVersion"] as? Int == 3, object["state"] as? String == "routed",
              let result = object["route"] as? [String: Any], result["accepted"] as? Bool == true,
              // Stops chosen by the planning model, or by the backend itself from the same
              // researched places when the model could not finish.
              ["gemini_tools", "application_selection"].contains(result["plannerSource"] as? String ?? ""),
              result["path"] is [String: Any] else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        let requestedStart = start
        var start = start, request = request
        let sightNamed = context.understanding?.mustVisitPlaces.isEmpty == false
        let limit = sightNamed ? ResearchRouteStart.maximumDistanceForSight : ResearchRouteStart.maximumDistanceNearTown
        let chosenStart = acceptsOpenStart(request, context: context)
            ? ResearchRouteStart.read(result["start"], near: requestedStart, within: limit) : nil
        if let chosenStart {
            // The measured path below has to begin and end here, and the tour is named after it.
            start = chosenStart.point
            request.startQuery = chosenStart.label(language)
        }
        let webResearchStatus: DynamicWebResearchStatus?
        if let rawStatus = result["webResearchStatus"] {
            // A status contradicts delivered web evidence. A status this build does not
            // know is ignored: it never stands in for an outage or for missing research.
            guard result["webResearch"] == nil else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            webResearchStatus = (rawStatus as? String).flatMap(DynamicWebResearchStatus.init(rawValue:))
        } else {
            webResearchStatus = nil
        }
        var primary = try validateRoute(result, request: request, start: start, end: end, context: context,
                                        now: now, requiresWebResearch: requiresWebResearch, webResearchStatus: webResearchStatus)
        var seen = Set<String>()
        func hasClimb(_ payload: [String: Any]) -> Bool {
            guard let path = payload["path"] as? [String: Any], let ascent = path["ascend"] as? Double else { return false }
            return ascent.isFinite && ascent >= 0
        }
        var checked = (result["alternatives"] as? [Any] ?? []).prefix(2).compactMap { raw -> (route: TrailRoute, climb: Bool)? in
            // Decode each optional entry independently: a bad entry cannot poison its siblings or primary.
            guard var entry = raw as? [String: Any],
                  let metadataData = try? JSONSerialization.data(withJSONObject: entry),
                  let metadata = try? JSONDecoder().decode(ResearchRouteVariant.self, from: metadataData),
                  metadata.geometryProvider.rawValue == result["geometryProvider"] as? String,
                  !seen.contains(metadata.variantId) else { return nil }
            entry.removeValue(forKey: "qualityReview")
            entry.removeValue(forKey: "guide")
            entry.removeValue(forKey: "webResearch")
            entry.removeValue(forKey: "routeStays")
            // The primary response reports the web lookup for the whole request.
            guard let route = try? validateRoute(entry, request: request, start: start, end: end,
                context: context, now: now, requiresWebResearch: false,
                webResearchStatus: webResearchStatus, variant: metadata) else { return nil }
            seen.insert(metadata.variantId)
            return (route, hasClimb(entry))
        }
        if request.routeType == .multiDay, request.activityType == .hiking, checked.count == 1 {
            let compareClimb = hasClimb(result) && checked[0].climb
            HikingTripComparison.compare(primary: &primary, alternative: &checked[0].route, compareClimb: compareClimb)
        }
        let alternatives = checked.map { RouteSuggestion(route: $0.route, explanation: $0.route.dynamicResearchExplanation ?? "") }
        try Task.checkCancellation()
        let closerStart = chosenStart == nil && sightNamed
            ? ResearchRouteStart.readShorter(result["closerStart"], than: primary.distanceKilometers * 1_000, near: requestedStart) : nil
        return DynamicResearchPlanningResult(suggestion: RouteSuggestion(route: primary,
            explanation: primary.dynamicResearchExplanation ?? primary.whyItMatches), alternatives: alternatives,
            start: chosenStart, closerStart: closerStart)
    }

    /// A loop whose start the user left open may begin at a better place nearby: at the edge of
    /// the woods instead of the town hall, or in the village closest to the named summit.
    static func acceptsOpenStart(_ request: RoutePlanningRequest, context: ResearchLedPlanningContext) -> Bool {
        request.routeType == .loop && request.activityType == .hiking && context.startIsOpen &&
            context.understanding?.companions.contains { $0 == .wheelchair || $0 == .stroller } != true
    }

    /// A loop without a stated length is planned around an assumed one (10 km for a hike).
    /// A place the user named can lie too far away for it, for example a summit 12 km from the
    /// start. The place then decides how long the loop is. A stated length stays binding.
    static func acceptsOpenLoopLength(_ request: RoutePlanningRequest, context: ResearchLedPlanningContext) -> Bool {
        request.routeType == .loop && request.activityType == .hiking &&
            request.targetDistanceKm != nil && request.targetDurationMinutes == nil &&
            context.distanceOrigin != "prompt" && context.understanding?.mustVisitPlaces.isEmpty == false
    }

    private static func allowsJunctionLoop(_ request: RoutePlanningRequest, context: ResearchLedPlanningContext) -> Bool {
        guard request.routeType == .loop, request.activityType == .hiking,
              let distance = request.targetDistanceKm, (2...20).contains(distance),
              let intent = context.understanding else { return false }
        return intent.mustVisitPlaces.isEmpty && intent.namedTrails.isEmpty && intent.wishKinds.isEmpty &&
            intent.requiredWishKinds.isEmpty && !intent.companions.contains(.wheelchair) && !intent.companions.contains(.stroller)
    }

    // Shaping nodes are evidence for the route, never highlights. Check both
    // positions on the measured line in traversal order, as we do for stops.
    private static func verifyJunctions(_ result: [String: Any], on path: [GeoPoint]) throws {
        guard let evidence = result["circuitEvidence"] as? [String: Any],
              evidence["strategy"] as? String == "sourced_via_circuits_v1",
              let targets = evidence["shapingTargets"] as? [[String: Any]], targets.count == 2 else {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        var identifiers = Set<String>()
        var position = 0.0
        for target in targets {
            guard let id = target["id"] as? String, id.hasPrefix("osm:node:"),
                  let node = Int(id.dropFirst("osm:node:".count)), node > 0, identifiers.insert(id).inserted,
                  let point = target["coordinate"] as? [String: Double],
                  let latitude = point["latitude"], let longitude = point["longitude"],
                  let next = RouteStopGeometry.firstPosition(of: DynamicResearchCoordinate(latitude: latitude, longitude: longitude),
                                                             on: path, after: position), next > position else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            position = next
        }
    }

    private static func supportsStopFreeLoop(_ request: RoutePlanningRequest) -> Bool {
        request.routeType == .loop && request.activityType == .biking
    }

    /// Three places on a day out, six on a hike over several days.
    private static func maximumStops(for request: RoutePlanningRequest) -> Int {
        request.activityType == .hiking && request.routeType == .multiDay ? DynamicResearchStop.maximumPerRoute : 3
    }

    private static func validateRoute(_ result: [String: Any], request: RoutePlanningRequest, start: Coordinate,
        end: Coordinate?, context: ResearchLedPlanningContext, now: Date, requiresWebResearch: Bool,
        webResearchStatus: DynamicWebResearchStatus?, variant: ResearchRouteVariant? = nil) throws -> TrailRoute {
        guard result["accepted"] as? Bool == true,
              let provider = RouteProviderIdentity(rawValue: result["geometryProvider"] as? String ?? ""),
              provider == .graphHopper || request.activityType == .hiking,
              let path = result["path"] as? [String: Any], let places = result["places"] as? [[String: Any]],
              places.count <= maximumStops(for: request) else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        let junctionLoop = result["junctionLoop"] as? Bool == true
        if junctionLoop && (!places.isEmpty || !allowsJunctionLoop(request, context: context)) {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        if request.routeType == .loop && places.isEmpty {
            guard supportsStopFreeLoop(request) || junctionLoop,
                  let visits = result["stopVisits"] as? [[String: Any]], visits.isEmpty else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
        }
        var stops = try JSONDecoder().decode([DynamicResearchStop].self, from: JSONSerialization.data(withJSONObject: places))
        guard Set(stops.map(\.id)).count == stops.count else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        let approaches = try bikeApproaches(result["stopVisits"], stops: stops, biking: request.activityType == .biking)
        for index in stops.indices { stops[index].bikeApproach = approaches[stops[index].id] }
        let selectedByApplication = variant == nil && result["plannerSource"] as? String == "application_selection"
        // Beyond the assumed length the route must not be compared with it either.
        var request = request
        if acceptsOpenLoopLength(request, context: context), let target = request.targetDistanceKm,
           let meters = path["distance"] as? Double, meters > target * 1_300 {
            request.dropAssumedLoopDistance()
        }
        let pathData = try JSONSerialization.data(withJSONObject: ["provider": provider.rawValue, "paths": [path]])
        var route = try GraphHopperClient.verifiedBackendRoute(fromSinglePathResponse: pathData,
            requestedStart: start, requestedEnd: end ?? start, planningRequest: request, limits: .standard, expectedProvider: provider)
        // Match the backend research router's 100 m endpoint approach limit.
        // The GraphHopper converter verifies geometry/provenance, but does not bind it to these anchors.
        let finish = end ?? start
        guard let first = route.path.first, let last = route.path.last,
              CLLocation(latitude: first.latitude, longitude: first.longitude).distance(from:
                CLLocation(latitude: start.latitude, longitude: start.longitude)) <= 100,
              CLLocation(latitude: last.latitude, longitude: last.longitude).distance(from:
                CLLocation(latitude: finish.latitude, longitude: finish.longitude)) <= 100 else {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        guard context.accepts(distanceKilometers: route.distanceKilometers, durationHours: route.durationHours) else {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        if let maximum = context.maximumElevationGainMeters {
            guard let measuredAscent = path["ascend"] as? Double, measuredAscent.isFinite,
                  measuredAscent <= maximum else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        }
        if let target = request.targetDistanceKm {
            guard route.distanceKilometers >= target * 0.8, route.distanceKilometers <= target * 1.3 else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
        }
        if junctionLoop { try verifyJunctions(result, on: route.path) }
        var minimumPosition = 0.0
        for stop in stops {
            guard stop.coordinate.isValid, !stop.name.isEmpty, stop.name.count <= 180,
                  !stop.name.contains("<"), !stop.name.contains(">"),
                  (WishKind(rawValue: stop.category) != nil || stop.category == "named_place"),
                  stop.hasValidSource(at: now, requireFresh: true) else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            try stop.access?.validate(place: stop, now: now, requireFresh: true)
            guard stop.access?.state != .excluded else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            let target = stop.bikeApproach?.coordinate ??
                (stop.access?.state == .documented ? stop.access?.target?.coordinate ?? stop.coordinate : stop.coordinate)
            guard let position = RouteStopGeometry.firstPosition(of: target, on: route.path,
                after: minimumPosition, maximumDistanceMeters: 100) else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            minimumPosition = position
            if let photo = stop.photo {
                // Fresh DTOs carry the canonical file URL. Historical stored
                // photo records keep their previous validation contract.
                guard photo.url.query == nil else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
                try validatePhoto(photo, stop: stop)
            }
        }
        if let web = result["webResearch"] as? [String: Any] {
            let evidence = try JSONDecoder().decode(DynamicWebResearch.self, from: JSONSerialization.data(withJSONObject: web))
            try evidence.validate()
            if let mapping = evidence.routeEvidence {
                guard let routeID = result["routeId"] as? String else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
                try mapping.validate(research: evidence, routeId: routeID, stops: stops, now: now)
            }
            route.dynamicWebResearch = evidence.isAvailable(at: now) ? evidence : nil
        } else if requiresWebResearch && webResearchStatus != .unavailable {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        route.dynamicWebResearchStatus = webResearchStatus
        if let conditions = result["localConditions"] as? [String: Any] {
            let evidence = try JSONDecoder().decode(RouteLocalConditions.self, from: JSONSerialization.data(withJSONObject: conditions))
            try evidence.validate()
            let returnedVisit = PlanningEvidenceDate.parse(evidence.visitTime)
            guard returnedVisit == request.plannedStartAt.map({ Date(timeIntervalSince1970: floor($0.timeIntervalSince1970)) }),
                  let checked = PlanningEvidenceDate.parse(evidence.checkedAt), checked <= now.addingTimeInterval(300),
                  !evidence.needsRefresh(at: now) else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            guard evidence.blockingNoticeIds.isEmpty else { throw OutdoorAdventurePlanningClientFailure.rejected }
            route.localConditions = evidence
        }
        route.plannedStartAt = request.plannedStartAt
        if let review = result["qualityReview"] as? [String: Any] {
            guard review["schemaVersion"] as? Int == 1, let decision = review["decision"] as? String, ["complete", "partial"].contains(decision),
                  let summary = review["summary"] as? String, PlanningEvidenceDate.validLabel(summary, maximum: 600),
                  let remaining = review["remainingWishes"] as? [String], remaining.count <= 12,
                  remaining.allSatisfy({ PlanningEvidenceDate.validLabel($0, maximum: 240) }),
                  decision != "partial" || !remaining.isEmpty else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            // Free model prose has no independently verified claim mapping. Validate
            // the envelope, but never promote summary/remainingWishes to route facts.
            route.dynamicRouteOutcome = DynamicRouteOutcome(isPartial: decision == "partial", hasUnresolvedWishes: !remaining.isEmpty,
                                                            selectedByApplication: selectedByApplication)
        } else if requiresWebResearch {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        if result["routeStays"] != nil {
            route.routeStays = .unavailable(path: route.path, now: now)
            let rawStays = result["routeStays"] as? [String: Any] ?? [:]
            // Optional enrichment must not make a verified route unusable if evidence is malformed.
            if let evidence = try? JSONDecoder().decode(RouteStays.self, from: JSONSerialization.data(withJSONObject: rawStays)),
               (try? evidence.validate(path: route.path, now: now, requireFresh: true)) != nil {
                route.routeStays = evidence
            }
        }
        if request.activityType == .hiking {
            if request.routeType == .multiDay {
                let days = context.understanding?.requestedDays ?? 2
                route.hikingDayCount = days
                attachDayEnds(result["stageTowns"], to: &route)
            }
            if let raw = result["trailLines"] as? [Any], raw.count <= 48,
               let lines = try? JSONDecoder().decode([MappedTrailLine].self, from: JSONSerialization.data(withJSONObject: raw)) {
                route.mappedTrailLines = MappedTrailLine.checked(lines, now: now)
            }
        }
        route.dynamicResearchStops = stops
        if let raw = result["nearbyHighlights"] as? [[String: Any]], raw.count <= 28 {
            let candidates = raw.compactMap { item -> DynamicResearchStop? in
                guard let data = try? JSONSerialization.data(withJSONObject: item) else { return nil }
                return try? JSONDecoder().decode(DynamicResearchStop.self, from: data)
            }
            route.nearbyHighlights = checkedHighlights(candidates, on: route, now: now, requireFresh: true)
        }
        if request.activityType == .hiking, let raw = result["stretches"] as? [Any],
           let stretches = try? JSONDecoder().decode([RouteStretch].self, from: JSONSerialization.data(withJSONObject: raw)) {
            route.stretches = RouteStretch.checked(stretches, routeMeters: route.distanceKilometers * 1_000)
        }
        if let raw = result["wishCoverage"] as? [String: Any],
           let coverage = try? JSONDecoder().decode(RouteWishCoverage.self, from: JSONSerialization.data(withJSONObject: raw)),
           coverage.validate(routeDistanceMeters: route.distanceKilometers * 1_000, stopIDs: Set(stops.map(\.id))) {
            // Optional enrichment: a malformed check never makes a verified route unusable.
            route.wishCoverage = coverage
        }
        if let raw = result["guide"] as? [String: Any],
           let story = try? JSONDecoder().decode(RouteGuideStory.self, from: JSONSerialization.data(withJSONObject: raw)),
           story.providers.first == provider.rawValue,
           story.validate(stopIDs: Set(stops.map(\.id))) {
            // Optional enrichment: a malformed story never makes a verified route unusable.
            route.guideStory = story
        }
        route.researchVariant = variant
        route.researchComparisonLabels = (result["labels"] as? [String] ?? []).reduce(into: []) { labels, raw in
            if let label = ResearchRouteVariant.Label(rawValue: raw), !labels.contains(label) { labels.append(label) }
        }
        if variant == nil {
            route.dynamicRouteOutcome = route.dynamicRouteOutcome ?? DynamicRouteOutcome(isPartial: false, hasUnresolvedWishes: false,
                                                                                         selectedByApplication: selectedByApplication)
        }
        // Compatibility copy for non-UI consumers; views render the typed state
        // using the current interface language instead of persisting a translation.
        route.dynamicResearchExplanation = RouteLocalizedCopy(route: route, language: .english).outcomeExplanation
        return route
    }

    /// Where the days end, and where else they could. Optional: one place that cannot be read does not cost the others.
    static func attachDayEnds(_ raw: Any?, to route: inout TrailRoute, chosen: Bool = false) {
        guard let days = route.hikingDayCount, let raw = raw as? [String: Any], raw["days"] as? Int == days else { return }
        func towns(_ key: String) -> [StageTown] {
            guard let list = raw[key] as? [Any], list.count <= 60 else { return [] }
            return list.compactMap { item in
                guard JSONSerialization.isValidJSONObject(item), let data = try? JSONSerialization.data(withJSONObject: item) else { return nil }
                return try? JSONDecoder().decode(StageTown.self, from: data)
            }
        }
        route.stageTowns = StageTown.checked(towns("towns"), days: days, path: route.path, chosen: chosen)
        route.stageOptions = StageTown.checkedOptions(towns("options"), days: days, path: route.path)
    }

    /// Stop visits the backend reached at a bike-network point instead of the stop itself.
    /// Any such visit must name a returned stop of a ride and a consistent straight-line offset.
    static func bikeApproaches(_ raw: Any?, stops: [DynamicResearchStop], biking: Bool) throws -> [String: BikeStopApproach] {
        guard let visits = raw as? [[String: Any]] else { return [:] }
        var approaches: [String: BikeStopApproach] = [:]
        for visit in visits where visit["targetKind"] as? String == "bike_network_point" {
            guard biking, let id = visit["placeId"] as? String, approaches[id] == nil,
                  let stop = stops.first(where: { $0.id == id }),
                  visit["poiVisitConfirmed"] as? Bool == false,
                  let target = visit["targetCoordinate"] as? [String: Any],
                  let latitude = target["latitude"] as? Double, let longitude = target["longitude"] as? Double,
                  let offset = visit["straightLineOffsetMeters"] as? Int else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            let approach = BikeStopApproach(coordinate: DynamicResearchCoordinate(latitude: latitude, longitude: longitude),
                                            straightLineOffsetMeters: offset)
            guard approach.isConsistent(with: stop.coordinate) else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            approaches[id] = approach
        }
        return approaches
    }

    // These are optional proximity matches. Never add them to the ordered
    // visits used for wish coverage, comparison, directions or replanning.
    static func checkedHighlights(_ candidates: [DynamicResearchStop], on route: TrailRoute,
                                  now: Date, requireFresh: Bool) -> [DynamicResearchStop] {
        guard route.activity == .hiking, candidates.count <= 28 else { return [] }
        var seen = Set(route.dynamicResearchStops.map(\.id))
        var result: [DynamicResearchStop] = []
        for place in candidates {
            guard seen.count < 28, !seen.contains(place.id),
                  ["osm:node:", "osm:way:", "osm:relation:"].contains(where: place.id.hasPrefix),
                  place.access == nil, place.photo == nil, place.bikeApproach == nil,
                  PlanningEvidenceDate.validLabel(place.name, maximum: 180),
                  ["viewpoint", "peak", "rock", "waterfall", "castle", "gorge", "lake", "landmark", "cave",
                   "hut", "spring", "food"].contains(place.category),
                  place.hasValidSource(at: now, requireFresh: requireFresh),
                  RouteDetailInsights.nearestPoint(to: place.coordinate, on: route.path) != nil else { continue }
            seen.insert(place.id)
            result.append(place)
        }
        return result
    }

    /// `route` is the saved route these stops belong to. Without it (photo lookups) only the
    /// stop records are checked; a bike-network point is then never shown as on a route.
    static func validateStoredEvidence(_ stops: [DynamicResearchStop], on route: TrailRoute? = nil) throws {
        guard stops.count <= DynamicResearchStop.maximumPerRoute, Set(stops.map(\.id)).count == stops.count else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        for stop in stops {
            guard stop.coordinate.isValid, !stop.name.isEmpty, stop.name.count <= 180,
                  stop.hasValidSource(at: .now, requireFresh: false) else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
            try stop.access?.validate(place: stop)
            if let approach = stop.bikeApproach {
                guard approach.isConsistent(with: stop.coordinate) else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
                if let route {
                    // The same rule as a fresh response: a ride, and the point lies on the saved path.
                    guard route.activity == .biking,
                          RouteStopGeometry.firstPosition(of: approach.coordinate, on: route.path, maximumDistanceMeters: 100) != nil else {
                        throw OutdoorAdventurePlanningClientFailure.invalidResponse
                    }
                }
            }
            if let photo = stop.photo { try validatePhoto(photo, stop: stop) }
        }
    }

    static func validatePhoto(_ photo: DynamicResearchStop.Photo, stop: DynamicResearchStop) throws {
        let licenses = ["CC0": "https://creativecommons.org/publicdomain/zero/1.0/",
            "CC BY 4.0": "https://creativecommons.org/licenses/by/4.0/", "CC BY-SA 4.0": "https://creativecommons.org/licenses/by-sa/4.0/",
            "CC BY 3.0": "https://creativecommons.org/licenses/by/3.0/", "CC BY-SA 3.0": "https://creativecommons.org/licenses/by-sa/3.0/",
            "CC BY 3.0 de": "https://creativecommons.org/licenses/by/3.0/de/"]
        let identityURLs: [URL] = [photo.sourceURL, photo.licenseURL, photo.placeSourceURL]
        for url in identityURLs {
            guard url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.port == nil else {
                throw OutdoorAdventurePlanningClientFailure.invalidResponse
            }
        }
        guard photo.url.user == nil, photo.url.password == nil, photo.url.fragment == nil, photo.url.port == nil else {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        let hasWikidataIdentity = stop.wikidataId?.range(of: "^Q[1-9][0-9]*$", options: .regularExpression) != nil &&
            photo.placeSourceURL.absoluteString == "https://www.wikidata.org/wiki/" + (stop.wikidataId ?? "")
        let hasDirectOsmCommonsIdentity = validCommonsFile(stop.commonsFile) && photo.placeSourceURL == stop.source.url &&
            photo.sourceURL.lastPathComponent.replacingOccurrences(of: "_", with: " ") == "File:" + (stop.commonsFile ?? "").replacingOccurrences(of: "_", with: " ")
        guard hasWikidataIdentity || hasDirectOsmCommonsIdentity,
              WikimediaCommonsPhotoResolver.mediaURL(photo.url, matches: String(photo.sourceURL.lastPathComponent.dropFirst(5))),
              photo.url.scheme == "https", ["upload.wikimedia.org", "thumb.wikimedia.org"].contains(photo.url.host), photo.url.path.hasPrefix("/wikipedia/commons/"),
              photo.sourceURL.scheme == "https", photo.sourceURL.host == "commons.wikimedia.org", photo.sourceURL.path.hasPrefix("/wiki/File:"),
              licenses[photo.license] == photo.licenseURL.absoluteString, !photo.credit.isEmpty, photo.credit.count <= 500,
              !photo.credit.contains("<"), !photo.credit.contains(">") else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
    }

    private static func validCommonsFile(_ value: String?) -> Bool {
        guard let value, !value.isEmpty, value.count <= 240 else { return false }
        return !value.contains("/") && !value.contains("\\") && !value.contains("..") && !value.contains("|") && !value.contains("{") && !value.contains("[")
    }
}

enum DynamicResearchPlanningClientFactory {
    static func makeDefault() -> (any DynamicResearchPlanning)? {
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        if let configuration = WanderfulAppConfigurationSnapshot.configuration,
           let owner = OwnerPhoneTestConfiguration.loadForResearch(bundle: .main, configuration: configuration) {
            return BackendDynamicResearchPlanningClient(baseURL: owner.baseURL, session: .shared,
                authorizer: OwnerPhoneTestAuthorizer(configuration: owner))
        }
        #endif
        return make(configuration: WanderfulAppConfigurationSnapshot.configuration)
    }

    static func make(configuration: WanderfulAppConfiguration?, session: URLSession = .shared,
                     authorizer: (any RouteSessionAuthorizing)? = nil, bundle: Bundle = .main) -> (any DynamicResearchPlanning)? {
        #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
        guard let owner = OwnerAccessConfiguration.loadForResearch(bundle: bundle, configuration: configuration) else {
            return UnavailableDynamicResearchClient()
        }
        return BackendDynamicResearchPlanningClient(baseURL: owner.baseURL, session: session,
            authorizer: authorizer ?? OwnerResearchSessionAuthorizer(configuration: owner))
        #else
        guard let configuration else { return UnavailableDynamicResearchClient() }
        guard !configuration.features.invalidKeys.contains("RESEARCH_GUIDED_PLANNING_ENABLED") else {
            return UnavailableDynamicResearchClient()
        }
        guard configuration.features.researchGuidedPlanning else { return nil }
        guard configuration.features.remoteIntent,
              let backend = configuration.backend.configuredValue else {
            return UnavailableDynamicResearchClient()
        }
        // Bind verification to the same validated origin as the planning request.
        let attested = RouteSessionService(opener: AppAttestService(
            api: URLSessionAppAttestAPI(baseURL: backend.baseURL, session: session)
        ))
        let sessions = authorizer ?? TrailMindBackendSecurity.makeSessionAuthorizer(
            baseURL: backend.baseURL,
            allowsInsecureLoopback: configuration.environment == .local &&
                configuration.features.insecureLocalBackendAuthorization,
            attestedSessionAuthorizer: attested
        )
        return BackendDynamicResearchPlanningClient(baseURL: backend.baseURL, session: session,
            authorizer: sessions)
        #endif
    }
}

struct DynamicResearchConfigurationFailure: LocalizedError, Sendable {
    var errorDescription: String? {
        "Research planning isn’t configured for this app version. Please install a configured version of Wanderful."
    }
}

private struct UnavailableDynamicResearchClient: DynamicResearchPlanning {
    func validateConfiguration() throws { throw DynamicResearchConfigurationFailure() }
    func plan(prompt: String, request: RoutePlanningRequest, start: Coordinate,
              end: Coordinate?, context: ResearchLedPlanningContext, language: AppLanguage = .english) async throws -> DynamicResearchPlanningResult {
        throw DynamicResearchConfigurationFailure()
    }
}
