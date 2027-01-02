import XCTest
@testable import TrailMind

@MainActor
final class BuddyTalkTests: XCTestCase {
    private actor Scripted: BuddyTalkServing {
        private var replies: [Result<BuddyTalkAnswer, Error>]
        private(set) var questions: [BuddyTalkQuestion] = []
        init(_ replies: [Result<BuddyTalkAnswer, Error>]) { self.replies = replies }
        func answer(_ question: BuddyTalkQuestion) async throws -> BuddyTalkAnswer {
            questions.append(question)
            return try replies.removeFirst().get()
        }
    }

    private struct Refusing: RouteEditServing {
        func edit(_ route: TrailRoute, points: [RouteEditPoint], change: RouteEditChange, language: AppLanguage) async throws -> RouteEditResult {
            throw RouteEditKept(refusal: .noBetterWay)
        }
    }

    private func plan(_ change: (inout TalkPlan) -> Void = { _ in }) -> TalkPlan {
        var plan = TalkPlan()
        plan.title = "Harz zu viert"
        plan.area = "Harz"
        plan.days = 3
        plan.shape = .severalDays
        change(&plan)
        return plan
    }

    private func answer(_ say: String = "Gut.", ask: String = "", ready: Bool = false, _ action: BuddyTalkAnswer.Action = .talk, change: String? = nil,
                        route: Int? = nil, plan: TalkPlan? = nil) -> Result<BuddyTalkAnswer, Error> {
        .success(BuddyTalkAnswer(say: say, ask: ask, answers: ask.isEmpty ? [] : ["Ja", "Nein"], ready: ready, action: action, change: change, route: route, plan: plan ?? self.plan()))
    }

    private func model(_ replies: [Result<BuddyTalkAnswer, Error>], store: MemoryBuddyTalkStore = MemoryBuddyTalkStore(), allowed: Bool = true) -> (BuddyTalkModel, Scripted) {
        let server = Scripted(replies), model = BuddyTalkModel(store: store, isAllowed: { allowed })
        model.client = server
        model.language = .german
        return (model, server)
    }

    private func settle(_ model: BuddyTalkModel, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<400 where model.isBusy { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertFalse(model.isBusy, file: file, line: line)
    }

    private func route(_ kilometers: Double = 12, days: Int? = nil) -> TrailRoute {
        var route = ReviewRoutes.routes[0]
        if let days { route = ReviewRoutes.oneWay(days: days) ?? route }
        return route
    }

    // MARK: Talking

    func testATalkIsKeptAndContinued() async throws {
        let store = MemoryBuddyTalkStore()
        let (model, server) = model([answer("Der Harz passt.", ask: "Wie fit seid ihr?")], store: store)
        model.open(nil)
        XCTAssertTrue(store.load().isEmpty, "Nothing was said yet.")
        model.say("  Drei Tage <Harz>\nzu viert ")
        XCTAssertTrue(model.isThinking)
        model.say("Und noch was")
        await settle(model)
        let talk = try XCTUnwrap(model.current)
        XCTAssertEqual(talk.lines.map(\.all), ["Drei Tage Harz zu viert", "Der Harz passt. Wie fit seid ihr?"])
        XCTAssertEqual(talk.answers, ["Ja", "Nein"])
        XCTAssertEqual(talk.plan.area, "Harz")
        let asked = await server.questions
        XCTAssertEqual(asked.count, 1, "One sentence at a time.")

        // Closed and opened again after a restart.
        let (later, _) = self.model([], store: store)
        later.open(nil)
        XCTAssertEqual(later.current, talk)
        XCTAssertTrue(later.routes.isEmpty)
    }

    func testEveryTripHasItsOwnTalkWhichGoesWithIt() async {
        let store = MemoryBuddyTalkStore()
        let (model, _) = model([answer(), answer()], store: store)
        let trip = Outing(title: "Harz im Mai", area: "Harz", firstDay: OutingDay(year: 2090, month: 5, day: 14), dayCount: 3)
        model.open(trip)
        XCTAssertEqual(model.current?.plan.area, "Harz")
        XCTAssertEqual(model.current?.plan.days, 3)
        XCTAssertEqual(model.current?.plan.date, "2090-05-14")
        XCTAssertEqual(model.current?.plan.people, 0, "Alone so far.")
        model.say("Wasser und Felsen")
        await settle(model)
        model.open(nil)
        model.say("Etwas anderes")
        await settle(model)
        XCTAssertEqual(Set(store.load().map(\.outing)), [trip.id, nil])
        model.prune(keeping: [])
        XCTAssertEqual(store.load().map(\.outing), [nil])

        // Taken from Home, the talk moves into the new trip and Home is free for the next one.
        model.attach(to: trip.id)
        XCTAssertNil(model.talk(of: nil))
        XCTAssertNotNil(model.talk(of: trip.id))
        model.startOver(trip)
        XCTAssertFalse(model.current?.hasBegun ?? true)
        XCTAssertTrue(store.load().isEmpty)
    }

    func testAFailureLosesNothingAndCanBeAskedAgain() async {
        let (model, server) = model([.failure(URLError(.notConnectedToInternet)), .failure(OutdoorAdventurePlanningClientFailure.rateLimited), answer("Da bin ich.")])
        model.open(nil)
        model.say("Hallo")
        await settle(model)
        XCTAssertEqual(model.problem, .offline)
        model.retry()
        await settle(model)
        XCTAssertEqual(model.problem, .busy)
        model.retry()
        await settle(model)
        XCTAssertNil(model.problem)
        XCTAssertEqual(model.current?.lines.map(\.text), ["Hallo", "Da bin ich."])
        let asked = await server.questions
        XCTAssertEqual(asked.map(\.lines.count), [1, 1, 1])
    }

    /// A message the AI turned down must not stand in the way of everything that follows.
    func testWordsThatWereTurnedDownAreNotSentAgain() async throws {
        func declined() -> Result<BuddyTalkAnswer, Error> {
            .success(BuddyTalkAnswer(say: "Dazu kann ich nichts sagen.", ask: "", answers: [], ready: false, action: .talk, plan: TalkPlan(), declined: true))
        }
        let store = MemoryBuddyTalkStore()
        let (model, server) = model([answer("Der Harz passt.", ready: true), declined(), answer("Gern."), declined(), declined(), answer("Gut.")], store: store)
        model.open(nil)
        for words in ["Harz", "Unsinn", "Mit Wald", "Quatsch", "Zu viert", "Drei Tage"] {
            model.say(words)
            await settle(model)
            XCTAssertNil(model.problem)
        }
        let sent = try await server.questions.map { question in
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: BackendBuddyTalkClient.requestBody(question)) as? [String: Any])
            return try XCTUnwrap(body["messages"] as? [[String: String]]).map { $0["text"] ?? "" }
        }
        XCTAssertEqual(sent[2], ["Harz", "Der Harz passt.", "Mit Wald"])
        XCTAssertEqual(sent[4], ["Harz", "Der Harz passt.", "Mit Wald", "Gern.", "Zu viert"])
        XCTAssertEqual(sent[5], ["Drei Tage"], "Twice in a row: the reason lies further back.")
        XCTAssertEqual(model.current?.lines.count, 12, "Everything can still be read.")
        XCTAssertEqual(model.current?.plan.area, "Harz", "What was agreed stays.")
        XCTAssertEqual(try store.load().first?.lines.filter(\.isSent).map(\.text), ["Drei Tage", "Gut."])
    }

    func testARestingBuddyStillLetsPlan() async {
        let (model, _) = model([answer("Der Harz passt."), .failure(BuddyIsResting())])
        model.open(nil)
        model.say("Harz")
        await settle(model)
        model.say("Mit Wald")
        await settle(model)
        XCTAssertEqual(model.problem, .resting)
        model.planNow()
        XCTAssertNil(model.problem)
        XCTAssertEqual(model.request?.kind, .build)
    }

    func testNothingIsSentWithoutPermission() async {
        let (model, server) = model([], allowed: false)
        model.open(nil)
        model.say("Hallo")
        XCTAssertTrue(model.needsPermission)
        XCTAssertFalse(model.isBusy)
        model.needsPermission = false
        model.permissionClosed()
        XCTAssertEqual(model.problem, .notAllowed)
        let asked = await server.questions
        XCTAssertTrue(asked.isEmpty)
    }

    func testAClosedTalkTakesNoLateAnswer() async {
        let (model, _) = model([answer("Zu spät.")])
        model.open(nil)
        model.say("Hallo")
        model.close()
        try? await Task.sleep(for: .milliseconds(40))
        XCTAssertNil(model.current)
        model.open(nil)
        XCTAssertEqual(model.current?.lines.map(\.text), ["Hallo"])
    }

    // MARK: From the talk to a tour and back

    func testAgreeingPlansTheTourAndBuddySeesTheResult() async throws {
        let (model, server) = model([answer("Mach ich.", ready: true, .build), answer("Gleichmäßig.", ask: "Passt sie?", ready: true), answer("Viel Spaß!", ready: true, .take, route: 2)])
        model.open(nil)
        model.say("Plan das")
        await settle(model)
        XCTAssertEqual(model.request?.kind, .build)
        let tours = [ReviewRoutes.routes[0], ReviewRoutes.routes[1]]
        model.built(tours)
        await settle(model)
        XCTAssertEqual(model.chosen?.id, tours[0].id)
        XCTAssertEqual(model.current?.lines.last?.question, "Passt sie?")
        let asked = await server.questions
        XCTAssertEqual(asked[1].event, .built)
        XCTAssertEqual(asked[1].routes.map(\.name), ["Tour 1", "Tour 2"])
        XCTAssertEqual(asked[1].routes[0].kilometers, tours[0].distanceKilometers, accuracy: 0.06)

        model.choose(tours[0].id)
        model.say("Wir nehmen die zweite")
        await settle(model)
        XCTAssertEqual(model.request?.kind, .take(tours[1]))
        XCTAssertEqual(model.chosen?.id, tours[1].id)
    }

    func testPlanningNowNeedsARegionAndNoExtraQuestion() async {
        let (model, server) = model([answer()])
        model.open(nil)
        model.planNow()
        XCTAssertNil(model.request)
        model.say("Harz")
        await settle(model)
        model.planNow()
        XCTAssertEqual(model.request?.kind, .build)
        XCTAssertEqual(model.current?.lines.last?.text, "Jetzt planen")
        let asked = await server.questions
        XCTAssertEqual(asked.count, 1)
        model.notBuilt("Das hat noch nicht geklappt.")
        XCTAssertEqual(model.current?.lines.last?.from, .buddy)
    }

    func testAChangeIsMeasuredBeforeBuddyTalksAboutIt() async throws {
        let (model, server) = model([answer(), answer("Mach ich.", ready: true, .change, change: "Kürzer"), answer("Jetzt kürzer.", ready: true)])
        model.editClient = RouteEditFixture(delay: .zero)
        model.open(nil)
        model.built([ReviewRoutes.routes[0]])
        await settle(model)
        model.say("Kürzer bitte")
        await settle(model)
        guard case let .changed(old, new) = model.request?.kind else { return XCTFail("The change has to reach the app.") }
        XCTAssertEqual(old, ReviewRoutes.routes[0].id)
        XCTAssertLessThan(new.distanceKilometers, ReviewRoutes.routes[0].distanceKilometers)
        XCTAssertEqual(model.chosen, new)
        let asked = await server.questions
        XCTAssertEqual(asked.last?.event, .changed)
        XCTAssertEqual(asked.last?.before?.kilometers ?? 0, ReviewRoutes.routes[0].distanceKilometers, accuracy: 0.06, "Buddy compares instead of guessing.")
        XCTAssertEqual(asked.last?.routes.first?.kilometers ?? 0, new.distanceKilometers, accuracy: 0.06)
    }

    func testARefusedChangeIsSaidAndKeepsTheTour() async {
        let (model, server) = model([answer(), answer("Mach ich.", ready: true, .change, change: "Flacher")])
        model.editClient = Refusing()
        model.open(nil)
        model.built([ReviewRoutes.routes[0]])
        await settle(model)
        model.say("Flacher")
        await settle(model)
        XCTAssertEqual(model.chosen, ReviewRoutes.routes[0])
        XCTAssertEqual(model.current?.lines.last?.text, "Dafür finde ich hier keinen besseren Weg.")
        let asked = await server.questions
        XCTAssertEqual(asked.count, 2)
    }

    // MARK: What goes to the server, and what comes back

    func testTheRequestFitsTheContract() throws {
        var question = BuddyTalkQuestion(lines: [.init(from: .person, text: String(repeating: "ä", count: 700)), .init(from: .buddy, text: "Gut.", question: "Wie weit?"), .init(from: .person, text: "15 km")],
                                         plan: plan(), language: .german, today: OutingDay(year: 2027, month: 1, day: 2))
        var body = try XCTUnwrap(JSONSerialization.jsonObject(with: BackendBuddyTalkClient.requestBody(question)) as? [String: Any])
        XCTAssertEqual(Set(body.keys), ["schemaVersion", "locale", "today", "messages", "plan"])
        XCTAssertEqual(body["today"] as? String, "2027-01-02")
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages.map { $0["from"] }, ["person", "buddy", "person"])
        XCTAssertEqual(messages[0]["text"]?.utf16.count, 600)
        XCTAssertEqual(messages[1]["text"], "Gut. Wie weit?")
        XCTAssertEqual((body["plan"] as? [String: Any])?["shape"] as? String, "several_days")

        question.routes = [.init(ReviewRoutes.oneWay(days: 3) ?? ReviewRoutes.routes[0], number: 1, language: .german)]
        question.event = .built
        body = try XCTUnwrap(JSONSerialization.jsonObject(with: BackendBuddyTalkClient.requestBody(question)) as? [String: Any])
        XCTAssertEqual(Set(body.keys), ["schemaVersion", "locale", "today", "messages", "plan", "routes", "chosen", "event"])
        let route = try XCTUnwrap((body["routes"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(route.keys), ["name", "kilometers", "ascentMeters", "hours", "days", "stops"], "Numbers and names only, never the line.")
        XCTAssertEqual((route["days"] as? [Any])?.count, 3)
    }

    func testAnAnswerIsRead() throws {
        let json = #"{"schemaVersion":1,"say":"Gut.","ask":"Wie weit?","answers":["15 km"],"ready":false,"action":"talk","plan":{"title":"Harz","area":"Harz","center":{"latitude":51.7,"longitude":10.6,"kilometers":40},"start":"","finish":"","shape":"several_days","activity":"hiking","days":3,"kilometers":15,"effort":"easy","people":4,"lodging":"hotel","wishes":["water"],"places":["Brocken"],"note":"","date":"2027-05-14"}}"#
        let answer = try JSONDecoder().decode(BuddyTalkAnswer.self, from: Data(json.utf8))
        XCTAssertEqual(answer.plan.center?.kilometers, 40)
        XCTAssertEqual(answer.plan.firstDay, OutingDay(year: 2027, month: 5, day: 14))
        XCTAssertEqual(answer.plan.facts(.german).map(\.text), ["Harz", "3 Tage", "14. Mai", "zu viert", "etwa 15 km am Tag", "gemütlich", "Hotel oder Gasthof", "Brocken", "Wasser"])
    }

    // MARK: The agreed plan as a wish

    func testTheAgreedPlanBecomesAnOrdinaryWish() {
        let tour = plan { $0.kilometers = 15; $0.effort = .easy; $0.lodging = .hotel; $0.places = ["Brocken", "Wurmberg"]; $0.wishes = [.water]; $0.date = "2090-05-14" }
        let draft = PlanDraft(tour, profile: nil, language: .german)
        XCTAssertEqual(draft.prompt(here: "", language: .german),
                       "3-tägige Wanderung in der Region Harz, am Wasser entlang. Über Brocken und Wurmberg, etwa 15 km am Tag, gemütlich, Übernachtung im Hotel")
        XCTAssertNotNil(draft.plannedStart)

        let day = PlanDraft(plan { $0.days = 1; $0.shape = .open; $0.kilometers = 12; $0.start = "Ilsenburg" }, profile: nil, language: .english)
        XCTAssertEqual(day.prompt(here: "", language: .english), "Hiking loop from Ilsenburg, about 12 km")

        let way = PlanDraft(plan { $0.start = "Thale"; $0.finish = "Wernigerode" }, profile: nil, language: .german)
        XCTAssertEqual(way.prompt(here: "", language: .german), "3-tägige Wanderung von Thale nach Wernigerode")
    }

    func testTooManyWishesAreLeftOutWhole() {
        let long = plan { $0.places = (1...6).map { "Ein ziemlich langer Ortsname \($0)" }; $0.kilometers = 15; $0.effort = .easy }
        let draft = PlanDraft(long, profile: nil, language: .german)
        XCTAssertLessThanOrEqual(draft.extraWish.count, PlanDraft.maximumWishLength)
        XCTAssertTrue(draft.extraWish.hasSuffix("gemütlich"))
    }

    func testTheStoreKeepsTalksAndNeverWritesOverAnUnreadableFile() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileBuddyTalkStore(directory: directory)
        XCTAssertEqual(try store.load(), [])
        var talk = BuddyTalk(plan: plan())
        talk.add(.init(from: .person, text: "Hallo"))
        try store.save([talk])
        XCTAssertEqual(try store.load().map(\.lines), [talk.lines])

        let file = directory.appending(path: "talks.json"), broken = Data("kaputt".utf8)
        try broken.write(to: file)
        let model = BuddyTalkModel(store: store, isAllowed: { false })
        model.open(nil)
        model.say("Neu")
        XCTAssertEqual(try Data(contentsOf: file), broken)
    }
}
