import XCTest
@testable import TrailMind

/// Answers with a prepared result and remembers what was asked.
private final class ScriptedEditClient: RouteEditServing, @unchecked Sendable {
    var answers: [Result<RouteEditResult, Error>]
    private(set) var changes: [RouteEditChange] = []

    init(_ answers: [Result<RouteEditResult, Error>]) { self.answers = answers }

    func edit(_ route: TrailRoute, points: [RouteEditPoint], change: RouteEditChange, language: AppLanguage) async throws -> RouteEditResult {
        changes.append(change)
        return try answers.removeFirst().get()
    }
}

@MainActor
final class RouteEditingTests: XCTestCase {
    private struct Contract {
        let request: NSDictionary
        let answer: Data
        let line: [GeoPoint]
    }

    /// The same file is checked against the real service code in backend/test/routeEditing.test.js.
    private func contract(_ name: String = "route-edit-contract") throws -> Contract {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json")
        let file = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let request = try XCTUnwrap(file["request"] as? NSDictionary)
        let line = try XCTUnwrap(request["line"] as? [[Double]]).map { GeoPoint(latitude: $0[1], longitude: $0[0], elevationMeters: $0[2]) }
        return Contract(request: request, answer: try JSONSerialization.data(withJSONObject: XCTUnwrap(file["answer"])), line: line)
    }

    private func castle(_ id: String = "osm:node:7", at point: GeoPoint, name: String = "Alte Burg", category: String = "castle") -> DynamicResearchStop {
        DynamicResearchStop(
            id: id, name: name, category: category, wikidataId: nil, coordinate: .init(latitude: point.latitude, longitude: point.longitude),
            source: .init(provider: "openstreetmap", url: URL(string: "https://www.openstreetmap.org/node/7")!, license: "ODbL-1.0",
                          attribution: "© OpenStreetMap contributors", version: 1, updatedAt: "2026-11-10T00:00:00Z",
                          retrievedAt: "2026-11-10T00:00:00Z", snapshotAt: "2026-11-10T00:00:00Z"), photo: nil)
    }

    private func loop() throws -> TrailRoute {
        let line = try contract().line
        let ways = VerifiedRouteCharacteristics(
            routeDistanceMeters: 14_000, surfaceBreakdown: [.init(value: "gravel", distanceMeters: 14_000)],
            roadClassBreakdown: [.init(value: "path", distanceMeters: 14_000)], hikeRatingBreakdown: [.init(value: "1", distanceMeters: 14_000)],
            surfaceCoverageMeters: 14_000, roadClassCoverageMeters: 14_000, hikeRatingCoverageMeters: 14_000)
        let difficulty = RouteDifficulty.estimated(distanceKilometers: 14, elevationGainMeters: 300)
        let provenance = RouteProvenance.routingEngineOutput(
            provider: .openRouteService, strategy: .backend, activity: .hiking, routeType: .loop, distanceKilometers: 14,
            elevationGainMeters: 300, elevationLossMeters: 300, durationHours: 4, difficulty: difficulty, path: line, routeInstructions: [],
            verifiedCharacteristics: ways)
        var route = TrailRoute(
            id: UUID(uuidString: "11111111-2222-4333-8444-555555555555")!, provenance: provenance, title: "Dorf", location: "Dorf", activity: .hiking,
            distanceKilometers: 14, elevationGainMeters: 300, elevationLossMeters: 300, durationHours: 4, difficulty: difficulty, routeType: .loop,
            summary: "", whyItMatches: "", highlights: [], waypoints: [], days: [], safetyNotes: [],
            elevationProfile: line.compactMap(\.elevationMeters), path: line, verifiedCharacteristics: ways)
        route.dynamicResearchStops = [castle(at: line[35])]
        route.plannedStartAt = Date(timeIntervalSince1970: 1_800_000_000)
        return route
    }

    private func result(_ route: TrailRoute, dropping count: Int = 0) -> RouteEditResult {
        RouteEditResult(route: route, points: RouteEditDraft.points(of: route))
    }

    // MARK: Points

    func testAFinishedRouteIsHeldByItsEndsAndStops() throws {
        let points = RouteEditDraft.points(of: try loop())
        XCTAssertEqual(points.map(\.kind), [.start, .stop, .end])
        XCTAssertEqual(points.map(\.lineIndex), [0, 35, 70])
        XCTAssertEqual(points.map(\.name), ["Dorf", "Alte Burg", "Dorf"])
        XCTAssertEqual(points[0].coordinate, points[2].coordinate)
    }

    func testDraggingAStopLeavesItsNameBehindAndDraggingTheStartMovesBothEndsOfALoop() throws {
        let points = RouteEditDraft.points(of: try loop()), place = DynamicResearchCoordinate(latitude: 50.02, longitude: 10.06)
        let stop = try XCTUnwrap(RouteEditDraft.moving("osm:node:7", to: place, in: points, isLoop: true))
        XCTAssertEqual(stop.points[1].kind, .via)
        XCTAssertNil(stop.points[1].name)
        XCTAssertEqual(stop.moved, [stop.points[1].id])
        XCTAssertEqual(stop.points[1].coordinate, place)

        let start = try XCTUnwrap(RouteEditDraft.moving("start", to: place, in: points, isLoop: true))
        XCTAssertEqual(start.moved, ["start", "end"])
        XCTAssertEqual(start.points[0].coordinate, place)
        XCTAssertEqual(start.points[2].coordinate, place)
        XCTAssertEqual(try XCTUnwrap(RouteEditDraft.moving("start", to: place, in: points, isLoop: false)).moved, ["start"])
        XCTAssertNil(RouteEditDraft.moving("unknown", to: place, in: points, isLoop: true))
    }

    func testAddingRemovingAndReorderingKeepTheWalkingOrder() throws {
        let route = try loop(), points = RouteEditDraft.points(of: route)
        let own = RouteEditPoint.own(at: .init(latitude: 50.01, longitude: 10.06), lineIndex: 25)
        let added = try XCTUnwrap(RouteEditDraft.adding(own, to: points))
        XCTAssertEqual(added.points.map(\.lineIndex), [0, 25, 35, 70])
        XCTAssertEqual(added.moved, [own.id])
        XCTAssertNil(RouteEditDraft.adding(points[1], to: points), "A stop is on the way only once.")

        let removed = try XCTUnwrap(RouteEditDraft.removing(own.id, from: added.points))
        XCTAssertEqual(removed.points.map(\.id), points.map(\.id))
        XCTAssertEqual(removed.openLegs, [0])
        XCTAssertNil(RouteEditDraft.removing("start", from: points))
        XCTAssertNil(RouteEditDraft.removing("end", from: points))

        let turned = try XCTUnwrap(RouteEditDraft.reordering(from: 1, to: 2, in: added.points, path: route.path))
        XCTAssertEqual(turned.points.map(\.id), ["start", "osm:node:7", own.id, "end"])
        XCTAssertEqual(turned.moved, [own.id])
        XCTAssertEqual(turned.points.map(\.lineIndex), turned.points.map(\.lineIndex).sorted())
        XCTAssertTrue(turned.openLegs.allSatisfy { (0..<turned.points.count - 1).contains($0) })
        XCTAssertNil(RouteEditDraft.reordering(from: 1, to: 3, in: added.points, path: route.path), "The finish stays last.")
    }

    func testOnlyTheStretchThatRunsElsewhereCountsAsChanged() throws {
        let old = try loop().path
        XCTAssertTrue(RouteGeometry.parts(of: old, awayFrom: old).isEmpty)
        XCTAssertTrue(RouteGeometry.parts(of: old.reversed(), awayFrom: old).isEmpty)
        var new = old
        for index in 24...28 { new[index] = GeoPoint(latitude: old[index].latitude, longitude: old[index].longitude + 0.004, elevationMeters: 300) }
        let parts = RouteGeometry.parts(of: new, awayFrom: old)
        XCTAssertEqual(parts.count, 1)
        XCTAssertEqual(parts[0].first, old[23])
        XCTAssertEqual(parts[0].last, old[29])
        XCTAssertEqual(RouteGeometry.kilometers(to: 70, on: old), 14, accuracy: 0.05)
    }

    // MARK: The service

    func testTheRequestIsTheOneTheServiceChecks() throws {
        let contract = try contract(), route = try loop()
        var via = RouteEditPoint(id: "via-1", kind: .via, coordinate: .init(latitude: 0, longitude: 0), lineIndex: 25)
        let sent = try XCTUnwrap((contract.request["points"] as? [[String: Any]])?[1])
        via.coordinate = .init(latitude: try XCTUnwrap(sent["latitude"] as? Double), longitude: try XCTUnwrap(sent["longitude"] as? Double))
        let draft = try XCTUnwrap(RouteEditDraft.adding(via, to: RouteEditDraft.points(of: route)))
        let body = try BackendRouteEditClient.requestBody(route: route, points: draft.points, change: .points(draft), language: .german)
        XCTAssertEqual(try JSONSerialization.jsonObject(with: body) as? NSDictionary, contract.request)
    }

    func testAnAnswerBecomesAVerifiedRouteWithTheSameIdentity() throws {
        let contract = try contract(), route = try loop()
        let via = RouteEditPoint(id: "via-1", kind: .via, coordinate: .init(latitude: 50.008993, longitude: 10.064358), lineIndex: 25)
        let draft = try XCTUnwrap(RouteEditDraft.adding(via, to: RouteEditDraft.points(of: route)))
        let result = try BackendRouteEditClient.read(contract.answer, original: route, sent: draft.points, now: .now)
        XCTAssertTrue(result.route.isVerifiedRoutedResult)
        XCTAssertEqual(result.route.id, route.id)
        XCTAssertEqual(result.route.routeType, .loop)
        XCTAssertEqual(result.route.distanceKilometers, 14.14, accuracy: 0.01)
        XCTAssertEqual(result.route.plannedStartAt, route.plannedStartAt)
        XCTAssertEqual(result.route.dynamicResearchStops.map(\.name), ["Alte Burg"])
        XCTAssertEqual(result.points.map(\.id), ["start", "via-1", "osm:node:7", "end"])
        XCTAssertNotEqual(result.route.path, route.path)
        XCTAssertNil(result.left)
        XCTAssertTrue(RouteEditing.isOffered(for: result.route), "A changed route can be changed again.")
    }

    func testAnAnswerIsRefusedWhenItDoesNotFitTheRequest() throws {
        let contract = try contract(), route = try loop(), points = RouteEditDraft.points(of: route)
        func reading(_ change: (inout [String: Any]) -> Void) throws -> RouteEditResult {
            var answer = try XCTUnwrap(JSONSerialization.jsonObject(with: contract.answer) as? [String: Any])
            change(&answer)
            return try BackendRouteEditClient.read(JSONSerialization.data(withJSONObject: answer), original: route, sent: points, now: .now)
        }
        XCTAssertThrowsError(try reading { $0["state"] = "maybe" })
        XCTAssertThrowsError(try reading { $0["geometryProvider"] = "someone" })
        XCTAssertThrowsError(try reading { answer in
            // A stop nobody knows must not appear on the route.
            var rows = answer["points"] as! [[String: Any]]
            rows[2]["id"] = "osm:node:999"
            answer["points"] = rows
        })
        XCTAssertThrowsError(try reading { answer in
            var rows = answer["points"] as! [[String: Any]]
            rows[1]["lineIndex"] = 90
            answer["points"] = rows
        })
    }

    func testARouteThatStaysAsItIsSaysWhy() throws {
        let kept = Data(#"{"schemaVersion":1,"state":"kept","reason":"place_not_found","detail":"Waldsee"}"#.utf8)
        XCTAssertThrowsError(try BackendRouteEditClient.read(kept, original: loop(), sent: [], now: .now)) {
            XCTAssertEqual($0 as? RouteEditKept, RouteEditKept(refusal: .placeNotFound, detail: "Waldsee"))
        }
        for refusal in ["no_better_way", "woods_unknown", "words_unavailable", "not_understood", "stop_not_found", "place_not_found", "place_unclear",
                        "place_too_far", "already_there", "too_many_points", "no_way_there", "no_connection", "point_off_paths", "day_order", "no_other_day_end", "no_fewer_days"] {
            let value = try XCTUnwrap(RouteEditRefusal(rawValue: refusal))
            for language in AppLanguage.allCases {
                XCTAssertFalse(RouteEditorWords(language: language).refusal(value, detail: nil, command: nil).isEmpty)
            }
        }
    }

    // MARK: Several days

    /// 36 km in three days with one stop on the second one.
    private func trek() throws -> TrailRoute {
        let line = try contract("route-edit-days-contract").line, difficulty = RouteDifficulty.estimated(distanceKilometers: 36, elevationGainMeters: 0)
        let provenance = RouteProvenance.routingEngineOutput(
            provider: .openRouteService, strategy: .backend, activity: .hiking, routeType: .multiDay, distanceKilometers: 36, elevationGainMeters: 0,
            elevationLossMeters: 0, durationHours: 9, difficulty: difficulty, path: line, routeInstructions: [], verifiedCharacteristics: nil)
        var route = TrailRoute(
            id: UUID(uuidString: "11111111-2222-4333-8444-666666666666")!, provenance: provenance, title: "Anfang – Ende", location: "Anfang", activity: .hiking,
            distanceKilometers: 36, elevationGainMeters: 0, elevationLossMeters: 0, durationHours: 9, difficulty: difficulty, routeType: .multiDay,
            summary: "", whyItMatches: "", highlights: [],
            waypoints: [Waypoint(name: "Anfang", detail: "", distanceKilometers: 0, kind: .start, coordinate: line[0]),
                        Waypoint(name: "Ende", detail: "", distanceKilometers: 36, kind: .finish, coordinate: line[120])],
            days: [], safetyNotes: [], elevationProfile: line.compactMap(\.elevationMeters), path: line)
        route.hikingDayCount = 3
        route.stageEnds = [40, 80]
        route.stageTowns = [(1, 11, "Talheim", 40), (2, 12, "Waldheim", 80)].map { day, id, name, index in
            StageTown(day: day, id: "osm:node:\(id)", name: name, kind: .place,
                      coordinate: .init(latitude: line[index].latitude, longitude: line[index].longitude), lodgings: 2, offsetMeters: 0, alongMeters: index * 300)
        }
        route.dynamicResearchStops = [castle(at: line[60])]
        return route
    }
    /// The village the contract leads the first night to, 900 m beside the way.
    private func village() throws -> DynamicResearchCoordinate {
        let row = try XCTUnwrap((contract("route-edit-days-contract").request["points"] as? [[String: Any]])?[1])
        return .init(latitude: try XCTUnwrap(row["latitude"] as? Double), longitude: try XCTUnwrap(row["longitude"] as? Double))
    }

    func testNightsArePointsThatStayBetweenTheOnesBesideThem() throws {
        let route = try trek(), points = RouteEditDraft.points(of: route)
        XCTAssertEqual(points.map(\.kind), [.start, .night, .stop, .night, .end])
        XCTAssertEqual(points.map(\.name), ["Anfang", "Talheim", "Alte Burg", "Waldheim", "Ende"])
        XCTAssertEqual(points.map(\.endsDay), [nil, 1, nil, 2, nil])

        func moved(to index: Int) -> RouteEditDraft? {
            let spot = route.path[index]
            return RouteEditDraft.moving("night-1", to: .init(latitude: spot.latitude, longitude: spot.longitude), in: points, isLoop: false, path: route.path)
        }
        let later = try XCTUnwrap(moved(to: 70))
        XCTAssertEqual(later.points.map(\.id), ["start", "osm:node:7", "night-1", "night-2", "end"], "It passes the stop, which now belongs to the first day.")
        XCTAssertTrue(later.moved.isEmpty, "On the way itself nothing has to be led there.")
        XCTAssertNil(later.points[2].name)
        XCTAssertEqual(try XCTUnwrap(moved(to: 110)).points.first { $0.id == "night-1" }?.lineIndex, 76, "Never beyond the next night, and not closer than a kilometre.")

        let beside = try XCTUnwrap(RouteEditDraft.moving("night-1", to: village(), in: points, isLoop: false, path: route.path))
        XCTAssertEqual(beside.moved, ["night-1"])
        XCTAssertEqual(beside.points[1].lineIndex, 37)
    }

    func testTheServiceGetsAndReturnsTheNights() throws {
        let contract = try contract("route-edit-days-contract"), route = try trek()
        let draft = try XCTUnwrap(RouteEditDraft.moving("night-1", to: village(), in: RouteEditDraft.points(of: route), isLoop: false, path: route.path))
        let body = try BackendRouteEditClient.requestBody(route: route, points: draft.points, change: .points(draft), language: .german)
        XCTAssertEqual(try JSONSerialization.jsonObject(with: body) as? NSDictionary, contract.request)

        let result = try BackendRouteEditClient.read(contract.answer, original: route, sent: draft.points, now: .now), changed = result.route
        XCTAssertTrue(changed.isVerifiedRoutedResult)
        XCTAssertEqual(changed.routeType, .multiDay)
        XCTAssertEqual(changed.hikingDayCount, 3)
        XCTAssertEqual(result.points.map(\.name), ["Anfang", "Neudorf", "Alte Burg", "Waldheim", "Ende"])
        XCTAssertEqual(changed.stageEnds, result.points.filter { $0.kind == .night }.map(\.lineIndex))
        let stages = HikingStage.of(changed)
        XCTAssertEqual(stages.map(\.town?.name), ["Neudorf", "Waldheim", nil])
        XCTAssertEqual(stages[0].town?.stays?.map(\.name), ["Gasthof Linde"])
        XCTAssertEqual(changed.stageOptions.map(\.name), ["Altdorf"])
        XCTAssertTrue(RouteEditing.isOffered(for: changed))
        XCTAssertTrue(changed.dayRoutes(language: .german).allSatisfy { RouteGuidanceEligibility(route: $0).isEligible })
    }

    func testWithoutNewsAboutVillagesTheKnownOnesStay() throws {
        let contract = try contract("route-edit-days-contract"), route = try trek()
        var answer = try XCTUnwrap(JSONSerialization.jsonObject(with: contract.answer) as? [String: Any])
        answer["stageTowns"] = nil
        func read(_ change: RouteEditChange? = nil) throws -> TrailRoute {
            try BackendRouteEditClient.read(JSONSerialization.data(withJSONObject: answer), original: route, sent: RouteEditDraft.points(of: route), change: change, now: .now).route
        }
        XCTAssertEqual(HikingStage.of(try read()).map(\.town?.name), [nil, "Waldheim", nil])
        // A tour must not lose a day on the way, only when somebody asked for that.
        answer["points"] = (answer["points"] as? [[String: Any]])?.filter { $0["id"] as? String != "night-2" }
        XCTAssertThrowsError(try read())
        XCTAssertThrowsError(try read(.command(.shorter)))
        for change in [RouteEditChange.command(.fewerDays), .words("ein Tag weniger")] {
            let shorter = try read(change)
            XCTAssertEqual(shorter.hikingDayCount, 2)
            XCTAssertEqual(HikingStage.of(shorter).count, 2)
        }
        answer["points"] = (answer["points"] as? [[String: Any]])?.filter { $0["kind"] as? String != "night" }
        XCTAssertEqual(try read(.command(.fewerDays)).hikingDayCount, 3, "Without any night the planned days stay and are split evenly.")
    }

    /// A tour that takes one day less ends somewhere else, and the answer says where.
    func testATourWithOneDayLessSaysWhereItEnds() async throws {
        let route = try XCTUnwrap(ReviewRoutes.oneWay(days: 3))
        let model = RouteEditorModel(route: route, client: RouteEditFixture(delay: .zero), language: .german, isAllowed: { true })
        model.command(.fewerDays)
        await finished(model)
        XCTAssertEqual(model.stages.count, 2)
        XCTAssertEqual(model.points.last?.name, "Hohnstein")
        let remark = try XCTUnwrap(model.remark), copy = RouteLocalizedCopy(route: model.route, language: .german)
        XCTAssertEqual(RouteEditorWords(language: .german).speech(remark, before: model.previous, after: model.step).title,
                       "Jetzt 2 Tage und \(copy.distance), Ende in Hohnstein.")
        model.undo()
        XCTAssertEqual(model.stages.count, 3)
        XCTAssertEqual(model.points.last?.name, "Schmilka")
    }

    func testMinusAndPlusMoveTheEndOfADayAndSaySo() throws {
        let route = try XCTUnwrap(ReviewRoutes.oneWay(days: 3))
        let model = RouteEditorModel(route: route, client: nil, language: .german, isAllowed: { true })
        let words = RouteEditorWords(language: .german), before = model.stages
        model.makeDay(1, longer: true)
        XCTAssertEqual(model.stages.map(\.town?.name), ["Porschdorf", "Hohnstein", nil])
        XCTAssertEqual(words.speech(try XCTUnwrap(model.remark), before: model.previous, after: model.step).title,
                       "Tag 1 endet jetzt in Porschdorf, nach \(words.length(model.stages[0].kilometers)).")
        model.makeDay(1, longer: false)
        XCTAssertEqual(model.stages.map(\.range), before.map(\.range), "One step back is the way it was.")
        XCTAssertTrue(model.canUndo)
        let count = model.steps.count
        model.makeDay(7, longer: true)
        XCTAssertEqual(model.steps.count, count, "A day that does not exist changes nothing.")
    }

    func testTheAnswerNamesTheNumberThatChanged() async throws {
        let route = try loop(), words = RouteEditorWords(language: .german)
        let model = RouteEditorModel(route: route, client: RouteEditFixture(delay: .zero), language: .german, isAllowed: { true })
        model.command(.shorter)
        await finished(model)
        let speech = words.speech(try XCTUnwrap(model.remark), before: model.previous, after: model.step)
        XCTAssertEqual(speech.title, "Jetzt \(RouteLocalizedCopy(route: model.route, language: .german).distance) statt 14 km.")
        XCTAssertEqual(speech.detail, "Dafür ohne Alte Burg.")
        model.command(.reverse)
        await finished(model)
        XCTAssertEqual(words.speech(try XCTUnwrap(model.remark), before: model.previous, after: model.step).title, "Jetzt andersherum.")
    }

    // MARK: The editor

    private func finished(_ model: RouteEditorModel) async {
        for _ in 0..<200 where model.isWorking { try? await Task.sleep(for: .milliseconds(5)) }
    }

    func testEveryStepCanBeTakenBackAndForth() async throws {
        let route = try loop()
        var shorter = route
        shorter.dynamicResearchStops = []
        let client = ScriptedEditClient([.success(result(shorter)), .success(result(route))])
        let model = RouteEditorModel(route: route, client: client, language: .german, isAllowed: { true })
        XCTAssertFalse(model.canUndo)
        model.command(.shorter)
        XCTAssertTrue(model.isWorking)
        await finished(model)
        XCTAssertEqual(model.remark?.kind, .done(.shorter, lost: ["Alte Burg"], gained: []))
        XCTAssertTrue(model.hasChanges && model.canUndo && !model.canRedo)
        model.undo()
        XCTAssertEqual(model.route, route)
        XCTAssertTrue(model.canRedo && !model.hasChanges)
        model.redo()
        XCTAssertEqual(model.route, shorter)
        model.undo()
        model.say("  mit der Burg  ")
        await finished(model)
        XCTAssertEqual(client.changes.last, .words("mit der Burg"))
        XCTAssertFalse(model.canRedo, "A new change replaces the ones that were taken back.")
        model.say("   ")
        XCTAssertFalse(model.isWorking)
    }

    func testARefusalKeepsTheRoute() async throws {
        let route = try loop()
        let model = RouteEditorModel(route: route, client: ScriptedEditClient([.failure(RouteEditKept(refusal: .noBetterWay)), .failure(URLError(.notConnectedToInternet))]),
                                     language: .english, isAllowed: { true })
        model.command(.flatter)
        await finished(model)
        XCTAssertEqual(model.remark?.kind, .refused(RouteEditKept(refusal: .noBetterWay), .flatter))
        XCTAssertFalse(model.hasChanges)
        model.command(.woods)
        await finished(model)
        XCTAssertEqual(model.remark?.kind, .offline)
        XCTAssertEqual(model.route, route)
    }

    func testNothingIsSentBeforePlanningOnlineIsAllowed() async throws {
        let route = try loop(), client = ScriptedEditClient([.success(result(route))])
        nonisolated(unsafe) var allowed = false
        let model = RouteEditorModel(route: route, client: client, language: .german, isAllowed: { allowed })
        model.move("osm:node:7", to: .init(latitude: 50.02, longitude: 10.06))
        XCTAssertTrue(model.needsPermission)
        XCTAssertEqual(model.points.map(\.kind), [.start, .via, .end], "The point waits where it was put.")
        XCTAssertTrue(client.changes.isEmpty)
        model.declinePermission()
        XCTAssertEqual(model.points.map(\.kind), [.start, .stop, .end])
        model.command(.reverse)
        allowed = true
        model.continueAfterPermission()
        await finished(model)
        XCTAssertEqual(client.changes, [.command(.reverse)])
    }

    func testTheNumberOfOwnPointsIsLimited() throws {
        let route = try loop()
        let model = RouteEditorModel(route: route, client: nil, language: .german, isAllowed: { true })
        model.add(castle(at: route.path[35]))
        XCTAssertEqual(model.remark?.kind, .refused(RouteEditKept(refusal: .alreadyThere), nil))
        model.command(.shorter)
        XCTAssertEqual(model.remark?.kind, .failed(.unavailable), "Without a service the editor says so.")
    }

    func testOnlyVerifiedRoutesAreOfferedAlsoOverSeveralDays() throws {
        XCTAssertTrue(RouteEditing.isOffered(for: try loop()))
        XCTAssertTrue(RouteEditing.isOffered(for: try trek()))
        XCTAssertFalse(RouteEditing.isOffered(for: TestRouteFixtures.legacyRoute))
    }

    // MARK: Words for comparing

    func testRoutesAreComparedByTheirOwnNumbers() throws {
        var first = try loop()
        first.dynamicRouteOutcome = DynamicRouteOutcome(isPartial: false, hasUnresolvedWishes: false)
        first.dynamicResearchStops.append(castle("osm:node:8", at: first.path[50], name: "Mühle", category: "mill"))
        let copy = RouteLocalizedCopy(route: first, language: .german)
        XCTAssertEqual(copy.headline, "Alte Burg und Mühle")
        XCTAssertEqual(copy.reason, "2 Stopps, 100\u{00A0}% Pfade und Feldwege")
        XCTAssertEqual(RouteLocalizedCopy(route: TestRouteFixtures.luneburgLoop, language: .german).switchLabel(among: [TestRouteFixtures.luneburgLoop]),
                       RouteLocalizedCopy(route: TestRouteFixtures.luneburgLoop, language: .german).routeType)
    }

    /// Wanderful may have chosen both ends, so the result says where they are and where each day ends.
    func testATourOverSeveralDaysNamesItsEndsAndItsDays() throws {
        let trip = try XCTUnwrap(ReviewRoutes.oneWay(days: 3))
        XCTAssertEqual(RouteLocalizedCopy(route: trip, language: .german).reason, "3 Tage", "The title already names both ends.")
        var named = trip
        named.dynamicRouteOutcome = DynamicRouteOutcome(isPartial: false, hasUnresolvedWishes: false)
        named.dynamicResearchStops = [castle("osm:node:9", at: trip.path[50], name: "Bastei", category: "viewpoint")]
        XCTAssertEqual(RouteLocalizedCopy(route: named, language: .german).headline, "Bastei")
        XCTAssertEqual(RouteLocalizedCopy(route: named, language: .german).reason, "3 Tage von Wehlen bis Schmilka, 1 Stopp")
        XCTAssertEqual(RouteLocalizedCopy(route: named, language: .english).reason, "3 days from Wehlen to Schmilka, 1 stop")
        let stages = HikingStage.of(trip)
        let copy = TripStageCopy(route: trip, stages: stages, language: .german)
        XCTAssertEqual(stages.map(copy.way), ["Wehlen bis Rathen", "Rathen bis Hohnstein", "Hohnstein bis Schmilka"])
        XCTAssertEqual(copy.dayEnds, "Tagesziele: Rathen und Hohnstein")
        XCTAssertTrue(HikingStage.of(try loop()).isEmpty)
        XCTAssertEqual(RouteLocalizedCopy.shortPlace("Königstein (Sächsische Schweiz)"), "Königstein")
        XCTAssertNil(RouteLocalizedCopy.shortPlace(nil))
    }
}
