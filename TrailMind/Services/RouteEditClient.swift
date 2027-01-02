import CoreLocation
import Foundation
import SwiftUI

/// Changes a finished route. The routing service measures every answer; the app never
/// puts a line together itself.
protocol RouteEditServing: Sendable {
    func edit(_ route: TrailRoute, points: [RouteEditPoint], change: RouteEditChange, language: AppLanguage) async throws -> RouteEditResult
}

/// The present route stayed as it is.
struct RouteEditKept: Error, Equatable, Sendable {
    let refusal: RouteEditRefusal
    var detail: String?
}

extension EnvironmentValues {
    @Entry var routeEditClient: (any RouteEditServing)?
}

/// One request of an open planning session, with the same server and session rules as planning.
struct PlanningPost {
    let baseURL: URL
    let session: URLSession
    let authorizer: any RouteSessionAuthorizing

    func send(_ body: Data, to path: String, cost: Int, timeout: TimeInterval) async throws -> Data {
        for attempt in 0...1 {
            let authorization = try await authorizer.authorization(cost: cost)
            try Task.checkCancellation()
            var http = URLRequest(url: baseURL.appendingPathComponent(path))
            http.httpMethod = "POST"
            http.httpShouldHandleCookies = false
            http.timeoutInterval = timeout
            http.setValue("application/json", forHTTPHeaderField: "Content-Type")
            http.setValue("application/json", forHTTPHeaderField: "Accept")
            http.setValue("TrailMindRouteSession \(authorization.token)", forHTTPHeaderField: "Authorization")
            http.setValue(authorization.requestID.uuidString, forHTTPHeaderField: "X-TrailMind-Request-ID")
            http.httpBody = body
            do {
                let (data, response) = try await BoundedRouteHTTPTransport(session: session, limits: .standard, rejectsRedirects: true).data(for: http)
                guard let response = response as? HTTPURLResponse else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
                if response.statusCode == 401 {
                    await authorizer.invalidate(token: authorization.token)
                    if attempt == 0, Self.errorCode(data) == "route_session_expired" { continue }
                    throw OutdoorAdventurePlanningClientFailure.authorizationFailed
                }
                if response.statusCode == 503, Self.errorCode(data) == "talk_resting" { throw BuddyIsResting() }
                guard response.statusCode == 200 else {
                    throw switch response.statusCode {
                    case 429: OutdoorAdventurePlanningClientFailure.rateLimited
                    case 504: OutdoorAdventurePlanningClientFailure.timedOut
                    case 400, 409, 413, 422: OutdoorAdventurePlanningClientFailure.rejected
                    case 403: OutdoorAdventurePlanningClientFailure.authorizationFailed
                    // The routing service answers only so many requests a minute.
                    case 503 where Self.errorCode(data) == "routing_rate_limited": OutdoorAdventurePlanningClientFailure.rateLimited
                    default: OutdoorAdventurePlanningClientFailure.unavailable
                    }
                }
                try Task.checkCancellation()
                return data
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch let error as URLError where error.code == .timedOut {
                throw OutdoorAdventurePlanningClientFailure.timedOut
            }
        }
        throw OutdoorAdventurePlanningClientFailure.authorizationFailed
    }

    private static func errorCode(_ data: Data) -> String? {
        struct Envelope: Decodable { struct Failure: Decodable { let code: String }; let error: Failure }
        return (try? JSONDecoder().decode(Envelope.self, from: data))?.error.code
    }
}

struct BackendRouteEditClient: RouteEditServing {
    let baseURL: URL
    let session: URLSession
    let authorizer: any RouteSessionAuthorizing

    /// The same server and session rules as planning. Nil where planning online is not set up.
    static let standard: BackendRouteEditClient? = {
        guard let planning = DynamicResearchPlanningClientFactory.makeDefault() as? BackendDynamicResearchPlanningClient else { return nil }
        return BackendRouteEditClient(baseURL: planning.baseURL, session: planning.session, authorizer: planning.authorizer)
    }()

    func edit(_ route: TrailRoute, points: [RouteEditPoint], change: RouteEditChange, language: AppLanguage) async throws -> RouteEditResult {
        guard OnlinePlanningConsent.isGranted() else { throw CancellationError() }
        let sent = Self.sentPoints(points, change: change)
        let body = try Self.requestBody(route: route, points: sent, change: change, language: language)
        let cost = switch change {
        case .points, .command(.reverse): 2
        case .command: 4
        case .words: 6
        }
        let data = try await PlanningPost(baseURL: baseURL, session: session, authorizer: authorizer).send(body, to: "api/edit-route", cost: cost, timeout: 80)
        return try Self.read(data, original: route, sent: sent, change: change, now: .now)
    }

    private static func sentPoints(_ points: [RouteEditPoint], change: RouteEditChange) -> [RouteEditPoint] {
        if case let .points(draft) = change { draft.points } else { points }
    }

    // MARK: Request

    static func requestBody(route: TrailRoute, points: [RouteEditPoint], change: RouteEditChange, language: AppLanguage) throws -> Data {
        guard route.path.count >= 2, route.path.count <= 20_000 else { throw OutdoorAdventurePlanningClientFailure.requestTooLarge }
        let draft: RouteEditDraft? = if case let .points(value) = change { value } else { nil }
        let edit: [String: Any] = switch change {
        case .points: ["kind": "points"]
        case let .command(command): ["kind": command.rawValue]
        case let .words(words): ["kind": "words", "text": String(words.prefix(300))]
        }
        let activity = switch route.activity { case .hiking: "hiking"; case .biking: "biking"; case .trailRunning: "trailRunning" }
        var before: [String: Any] = [
            "distanceMeters": route.distanceKilometers * 1_000, "ascentMeters": route.elevationGainMeters,
            "durationSeconds": max(10, route.durationHours * 3_600)
        ]
        if let rating = route.verifiedCharacteristics?.maximumHikeRating, (0...6).contains(rating) { before["hikeRating"] = rating }
        var fields: [String: Any] = [
            "schemaVersion": 1,
            "locale": language == .german ? "de" : "en",
            "activityType": activity,
            "routeType": RouteEditing.isLoop(route) ? "loop" : "pointToPoint",
            "line": route.path.map { point -> [Any] in
                [rounded(point.longitude), rounded(point.latitude), point.elevationMeters.map { ($0 * 10).rounded() / 10 } ?? NSNull()]
            },
            "points": points.map { point -> [String: Any] in
                var row: [String: Any] = ["latitude": rounded(point.coordinate.latitude), "longitude": rounded(point.coordinate.longitude),
                                          "kind": point.kind.rawValue, "lineIndex": point.lineIndex]
                if draft?.moved.contains(point.id) == true { row["moved"] = true }
                if point.kind != .start, point.kind != .end { row["id"] = point.id }
                if point.kind == .night, let town = point.town { row["town"] = town }
                if let name = point.name, !name.isEmpty { row["name"] = String(name.prefix(180)) }
                if let category = point.category, category.range(of: "^[a-z_]{1,40}$", options: .regularExpression) != nil { row["category"] = category }
                return row
            },
            "edit": edit,
            "before": before
        ]
        if let legs = draft?.openLegs, !legs.isEmpty { fields["openLegs"] = legs.sorted() }
        return try JSONSerialization.data(withJSONObject: fields)
    }

    private static func rounded(_ degrees: Double) -> Double { (degrees * 1_000_000).rounded() / 1_000_000 }

    // MARK: Answer

    static func read(_ data: Data, original: TrailRoute, sent: [RouteEditPoint], change: RouteEditChange? = nil, now: Date) throws -> RouteEditResult {
        guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any], result["schemaVersion"] as? Int == 1 else {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        if result["state"] as? String == "kept" {
            guard let refusal = (result["reason"] as? String).flatMap(RouteEditRefusal.init) else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            throw RouteEditKept(refusal: refusal, detail: label(result["detail"]))
        }
        guard result["state"] as? String == "edited",
              let provider = RouteProviderIdentity(rawValue: result["geometryProvider"] as? String ?? ""),
              let path = result["path"] as? [String: Any], let rows = result["points"] as? [[String: Any]], rows.count >= 2 else {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        let known = Dictionary((original.dynamicResearchStops + original.nearbyHighlights + newPlaces(result["places"], now: now)).map { ($0.id, $0) }) { first, _ in first }
        var points = try rows.map { try point($0, known: known, sent: sent) }
        guard points.first?.kind == .start, points.last?.kind == .end,
              let first = points.first, let last = points.last else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }

        let metadata = original.planningMetadata
        let request = RoutePlanningRequest(
            routeType: original.routeType, startQuery: first.name ?? original.location,
            endQuery: original.routeType == .loop ? nil : last.name ?? original.location, activityType: original.activity,
            graphHopperProfile: original.activity == .biking ? "bike" : "foot",
            targetDistanceKm: metadata?.targetDistanceKm, targetDurationMinutes: metadata?.targetDurationMinutes,
            difficulty: metadata?.difficulty, desiredFeatures: metadata?.desiredFeatures ?? [], avoidFeatures: metadata?.avoidFeatures ?? [])
        let pathData = try JSONSerialization.data(withJSONObject: ["provider": provider.rawValue, "paths": [path]])
        var route = try GraphHopperClient.verifiedBackendRoute(
            fromSinglePathResponse: pathData, requestedStart: Coordinate(latitude: first.coordinate.latitude, longitude: first.coordinate.longitude),
            requestedEnd: Coordinate(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude),
            planningRequest: request, limits: .standard, expectedProvider: provider).keepingID(original.id)
        // Both ends lie on the line, and every point has its place on it in walking order.
        guard let start = route.path.first, let finish = route.path.last,
              RouteGeometry.meters(first.coordinate, start) <= 400, RouteGeometry.meters(last.coordinate, finish) <= 400,
              points.allSatisfy({ route.path.indices.contains($0.lineIndex) }),
              zip(points, points.dropFirst()).allSatisfy({ $0.lineIndex <= $1.lineIndex }) else {
            throw OutdoorAdventurePlanningClientFailure.invalidResponse
        }
        if RouteEditing.isLoop(original) { points[points.count - 1].coordinate = first.coordinate }

        route.dynamicResearchStops = points.compactMap { point in
            guard point.kind == .stop, var stop = known[point.id] else { return nil }
            if let approach = stop.bikeApproach,
               RouteStopGeometry.firstPosition(of: approach.coordinate, on: route.path, maximumDistanceMeters: 100) == nil { stop.bikeApproach = nil }
            return stop
        }
        try attachDays(result, of: original, to: &route, points: &points, mayTakeOneLess: change?.canTakeADayAway == true)
        attachStory(result, to: &route, provider: provider, now: now)
        route.dynamicRouteOutcome = original.dynamicRouteOutcome
        route.plannedStartAt = original.plannedStartAt
        route.mappedTrailLines = original.mappedTrailLines
        // What was read about the old way does not hold for a new one. Notes about
        // the stops stay as long as every stop is still there.
        route.dynamicWebResearchStatus = original.dynamicWebResearchStatus
        if Set(original.dynamicResearchStops.map(\.id)).isSubset(of: route.dynamicResearchStops.map(\.id)) {
            route.dynamicWebResearch = original.dynamicWebResearch
        }
        route.dynamicResearchExplanation = RouteLocalizedCopy(route: route, language: .english).outcomeExplanation

        let left = (result["kept"] as? [[String: Any]])?.first.flatMap { row -> RouteEditLeftover? in
            guard let refusal = (row["reason"] as? String).flatMap(RouteEditRefusal.init) else { return nil }
            return RouteEditLeftover(refusal: refusal, detail: label(row["detail"]))
        }
        return RouteEditResult(route: route, points: points, left: left)
    }

    private static func label(_ value: Any?) -> String? {
        guard let value = value as? String, PlanningEvidenceDate.validLabel(value, maximum: 180) else { return nil }
        return value
    }

    /// Places a sentence added. They pass the same checks as stops of a new plan.
    private static func newPlaces(_ raw: Any?, now: Date) -> [DynamicResearchStop] {
        guard let raw = raw as? [[String: Any]], raw.count <= 2 else { return [] }
        return raw.compactMap { item in
            guard let data = try? JSONSerialization.data(withJSONObject: item),
                  let place = try? JSONDecoder().decode(DynamicResearchStop.self, from: data),
                  place.coordinate.isValid, PlanningEvidenceDate.validLabel(place.name, maximum: 180),
                  WishKind(rawValue: place.category) != nil || place.category == "named_place",
                  place.hasValidSource(at: now, requireFresh: true), place.access?.state != .excluded else { return nil }
            return place
        }
    }

    private static func point(_ row: [String: Any], known: [String: DynamicResearchStop], sent: [RouteEditPoint]) throws -> RouteEditPoint {
        guard let kind = (row["kind"] as? String).flatMap(RouteEditPoint.Kind.init), let latitude = row["latitude"] as? Double,
              let longitude = row["longitude"] as? Double, let index = row["lineIndex"] as? Int else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        let coordinate = DynamicResearchCoordinate(latitude: latitude, longitude: longitude)
        guard coordinate.isValid else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        let before = sent.first { $0.kind == kind && (kind == .start || kind == .end || $0.id == row["id"] as? String) }
        switch kind {
        case .start, .end:
            // A tour that got shorter ends at another place.
            return RouteEditPoint(id: kind.rawValue, kind: kind, coordinate: coordinate, lineIndex: index, name: label(row["name"]) ?? before?.name)
        case .night:
            return RouteEditPoint(id: row["id"] as? String ?? "", kind: .night, coordinate: coordinate, lineIndex: index, name: label(row["name"]),
                                  town: row["town"] as? String)
        case .via:
            return RouteEditPoint(id: before?.id ?? "via-" + UUID().uuidString, kind: .via, coordinate: coordinate, lineIndex: index)
        case .stop:
            // Only places the app already knows, or that came with the answer and were checked.
            guard let id = row["id"] as? String, let stop = known[id] else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            return RouteEditPoint(id: id, kind: .stop, coordinate: stop.coordinate, lineIndex: index, name: stop.name, category: stop.category)
        }
    }

    /// The days end where the nights lie on the new way.
    private static func attachDays(_ result: [String: Any], of original: TrailRoute, to route: inout TrailRoute, points: inout [RouteEditPoint], mayTakeOneLess: Bool) throws {
        let nights = points.indices.filter { points[$0].kind == .night }
        guard let planned = original.hikingDayCount else {
            guard nights.isEmpty else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
            return
        }
        let days = nights.isEmpty ? planned : nights.count + 1
        guard days == planned || mayTakeOneLess && days == planned - 1 else { throw OutdoorAdventurePlanningClientFailure.invalidResponse }
        route.hikingDayCount = days
        route.stageEnds = nights.map { points[$0].lineIndex }
        BackendDynamicResearchPlanningClient.attachDayEnds(result["stageTowns"], to: &route, chosen: true)
        if result["stageTowns"] == nil {
            // Nobody could look around the ends again. What was known about a place still holds.
            let known = original.stageTowns + original.stageOptions, along = HikingStage.distances(on: route.path)
            route.stageTowns = StageTown.checked(nights.enumerated().compactMap { index, night in
                let point = points[night]
                guard let id = point.town else { return nil }
                var town = known.first { $0.id == id }?.moved(toDay: index + 1) ?? point.name.map {
                    StageTown(day: index + 1, id: id, name: $0, kind: .place, coordinate: point.coordinate, lodgings: 0, offsetMeters: 0)
                }
                town?.alongMeters = Int(along[point.lineIndex].rounded())
                return town
            }, days: days, path: route.path, chosen: true)
        }
        for (index, night) in nights.enumerated() {
            let point = points[night], town = route.stageTowns.first { $0.day == index + 1 }
            points[night] = RouteEditPoint(id: RouteEditPoint.nightID(index + 1), kind: .night, coordinate: point.coordinate, lineIndex: point.lineIndex,
                                           name: town?.name, town: town?.id)
        }
    }

    /// Story, woods, water and places close by, told again for the new way. Each part is optional.
    private static func attachStory(_ result: [String: Any], to route: inout TrailRoute, provider: RouteProviderIdentity, now: Date) {
        func decoded<Value: Decodable>(_ type: Value.Type, _ raw: Any?) -> Value? {
            guard let raw, JSONSerialization.isValidJSONObject(raw), let data = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
            return try? JSONDecoder().decode(type, from: data)
        }
        if let raw = result["nearbyHighlights"] as? [Any], raw.count <= 28 {
            route.nearbyHighlights = BackendDynamicResearchPlanningClient.checkedHighlights(
                raw.compactMap { decoded(DynamicResearchStop.self, $0) }, on: route, now: now, requireFresh: true)
        }
        if route.activity == .hiking, let stretches = decoded([RouteStretch].self, result["stretches"]) {
            route.stretches = RouteStretch.checked(stretches, routeMeters: route.distanceKilometers * 1_000)
        }
        if let story = decoded(RouteGuideStory.self, result["guide"]), story.providers.first == provider.rawValue,
           story.validate(stopIDs: Set(route.dynamicResearchStops.map(\.id))) {
            route.guideStory = story
        }
    }
}
