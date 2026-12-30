import XCTest
@testable import TrailMind

@MainActor
final class SharedOutingTests: XCTestCase {
    private let server = SharedOutingFixture()
    private var suites: [String] = []

    override func tearDown() { suites.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) } }

    /// Somebody's phone.
    private struct Phone {
        let outings: OutingsModel
        let routes: SavedRoutesModel
        let shared: SharedOutingsModel
        let look: BuddyLookStore
    }

    private func phone(_ token: String, look: BuddyLook = .classic) async -> Phone {
        let suite = "SharedOutingTests.\(UUID().uuidString)"
        suites.append(suite)
        let defaults = UserDefaults(suiteName: suite)!
        let outings = OutingsModel(store: MemoryOutingStore(), packing: PreparationStore(defaults: defaults))
        outings.loadIfNeeded()
        let routes = SavedRoutesModel(store: InMemorySavedRouteStore())
        await routes.loadIfNeeded()
        let looks = BuddyLookStore(defaults: defaults)
        looks.choose(look)
        // Changes are sent when a test asks for it.
        let shared = SharedOutingsModel(service: server, account: AccountStore(service: ReviewAccountService(), storage: SignedInFixture(token: token)),
                                        authenticator: AppleAccountAuthenticator(), outings: outings, savedRoutes: routes, ownLook: { looks.look }, defaults: defaults, quiet: .seconds(600))
        return Phone(outings: outings, routes: routes, shared: shared, look: looks)
    }

    /// Kim shares a weekend with one tour, Mia follows the link.
    private func group() async throws -> (kim: Phone, mia: Phone, id: UUID) {
        let kim = await phone("kim"), mia = await phone("mia", look: BuddyPreset.bloom.look)
        let outing = try XCTUnwrap(kim.outings.create(title: "Harz", firstDay: OutingDay(year: 2027, month: 5, day: 8), dayCount: 2))
        await kim.routes.save(ReviewRoutes.routes[0])
        kim.outings.add(ReviewRoutes.routes[0], to: outing.id, day: 0)
        kim.outings.change(outing.id) { $0.members = [OutingMember(id: UUID(), name: "Ben", look: .classic)] }
        let url = try await kim.shared.share(outing.id, as: " Kim ")
        let token = try XCTUnwrap(OutingLink.token(in: url))
        _ = try await mia.shared.join(token, name: "Mia", as: nil)
        await mia.shared.sync(outing.id)
        await kim.shared.sync(outing.id)
        return (kim, mia, outing.id)
    }

    /// The first route on the path of the second.
    private func adjusted(_ route: TrailRoute, along other: TrailRoute) -> TrailRoute {
        TrailRoute(id: route.id, provenance: other.provenance, title: route.title, location: other.location, activity: other.activity, distanceKilometers: other.distanceKilometers,
                   elevationGainMeters: other.elevationGainMeters, elevationLossMeters: other.elevationLossMeters, durationHours: other.durationHours, difficulty: other.difficulty,
                   routeType: other.routeType, summary: other.summary, whyItMatches: other.whyItMatches, highlights: other.highlights, waypoints: other.waypoints, days: other.days,
                   safetyNotes: other.safetyNotes, elevationProfile: other.elevationProfile, path: other.path, routeInstructions: other.routeInstructions,
                   planningMetadata: other.planningMetadata, intentDebugMetadata: nil, verifiedCharacteristics: other.verifiedCharacteristics)
    }

    // MARK: Changes

    func testChangesLeadFromOneStateToTheOther() {
        let anna = OutingMember(id: UUID(), name: "Anna", look: .classic), tim = OutingMember(id: UUID(), name: "Tim", look: .classic)
        var first = Outing(title: "Harz", dayCount: 3)
        first.members = [anna]
        let tours = [UUID(), UUID()]
        tours.forEach { first.add(route: $0, day: 2) }
        first.toggleVote(for: tours[0], by: anna.id)
        first.things[0].bringer = anna.id
        var second = first
        second.title = "Heide"
        second.setDays(2)
        second.remove(member: anna.id)
        second.members.append(tim)
        second.tours.removeAll { $0.id == tours[1] }
        second.add(route: UUID(), day: 1)
        second.tours[0].isFixed = true
        second.toggleVote(for: tours[0], by: tim.id)
        second.things.removeLast()
        second.things.append(OutingThing(label: "Fernglas"))
        second.things[second.things.count - 1].bringer = tim.id

        let changes = OutingChange.changes(from: first.contents, to: second.contents)
        XCTAssertEqual(first.contents.applying(changes), second.contents)
        XCTAssertEqual(OutingChange.changes(from: second.contents, to: second.contents), [])
    }

    func testARouteSurvivesItsWayToFriendsAndBrokenOnesAreRefused() async throws {
        let route = ReviewRoutes.routes[0]
        let packed = await SharedRouteCodec.pack(route)
        let text = try XCTUnwrap(packed)
        XCTAssertLessThan(text.count, SharedRouteCodec.packedLimit)
        let arrived = await SharedRouteCodec.unpack(text)
        XCTAssertEqual(arrived?.id, route.id)
        XCTAssertEqual(arrived?.path, route.path)
        XCTAssertEqual(arrived?.title, route.title)
        for broken in ["", "nonsense", String(text.dropLast(text.count / 2)), Data("{}".utf8).base64EncodedString()] {
            let result = await SharedRouteCodec.unpack(broken)
            XCTAssertNil(result)
        }
    }

    // MARK: Together

    func testAFriendGetsTheToursAndEverybodySeesEachOther() async throws {
        let (kim, mia, id) = try await group()
        let hers = try XCTUnwrap(mia.outings.outing(id)), his = try XCTUnwrap(kim.outings.outing(id))
        XCTAssertEqual(hers.title, "Harz")
        XCTAssertEqual(hers.firstDay, OutingDay(year: 2027, month: 5, day: 8))
        XCTAssertEqual(Set(hers.members.map(\.name)), ["Kim", "Ben"])
        XCTAssertEqual(his.members.map(\.name), ["Ben", "Mia"])
        XCTAssertEqual(his.members.last?.look, BuddyPreset.bloom.look)
        XCTAssertEqual(mia.routes.routes.map(\.id), [ReviewRoutes.routes[0].id], "The tour opens on her phone as well.")
        XCTAssertEqual(hers.sharing?.isOwner, false)
        XCTAssertTrue(his.answersAlone(hers.ownID))
        XCTAssertFalse(his.answersAlone(his.members[0].id), "Ben has no app; anybody may vote for him.")
    }

    func testTwoPeopleChangeAtOnceAndNothingGetsLost() async throws {
        let (kim, mia, id) = try await group()
        let tour = ReviewRoutes.routes[0].id
        mia.outings.change(id) { $0.toggleVote(for: tour, by: $0.ownID) }
        kim.outings.change(id) { $0.title = "Harz im Mai"; $0.things[0].bringer = $0.ownID }
        mia.outings.change(id) { $0.things[1].bringer = $0.ownID }
        await kim.shared.sync(id)
        await mia.shared.sync(id)
        await kim.shared.sync(id)
        let his = try XCTUnwrap(kim.outings.outing(id)), hers = try XCTUnwrap(mia.outings.outing(id))
        for outing in [his, hers] {
            XCTAssertEqual(outing.title, "Harz im Mai")
            XCTAssertEqual(outing.tours[0].votes, [his.ownID, hers.ownID])
            XCTAssertEqual(outing.things[0].bringer, his.ownID)
            XCTAssertEqual(outing.things[1].bringer, hers.ownID)
        }
        XCTAssertNil(kim.shared.notices[id])
    }

    func testANewTourTravelsWithItsRouteAndLeavesForEverybody() async throws {
        let (kim, mia, id) = try await group()
        let route = ReviewRoutes.routes[1]
        await mia.routes.save(route)
        mia.outings.add(route, to: id, day: 1)
        await mia.shared.sync(id)
        await kim.shared.sync(id)
        XCTAssertEqual(kim.outings.outing(id)?.tours.map(\.id), [ReviewRoutes.routes[0].id, route.id])
        XCTAssertTrue(kim.routes.isSaved(route))
        kim.outings.remove(route: route.id)
        await kim.shared.sync(id)
        await mia.shared.sync(id)
        XCTAssertEqual(mia.outings.outing(id)?.tours.count, 1)
        XCTAssertTrue(mia.routes.isSaved(route), "Her saved tour stays hers.")
    }

    func testAnAdjustedTourReachesTheOthers() async throws {
        let (kim, mia, id) = try await group()
        let route = adjusted(ReviewRoutes.routes[0], along: ReviewRoutes.routes[1])
        await kim.routes.updateSaved(route)
        kim.shared.routeAdjusted(route.id)
        await kim.shared.sync(id)
        XCTAssertEqual(kim.outings.outing(id)?.sharing?.unsentRoutes, [])
        await mia.shared.sync(id)
        XCTAssertEqual(mia.routes.routes.first?.path, route.path)
        let requests = await server.requests.filter { $0 == "route" }.count
        await mia.shared.sync(id)
        await kim.shared.sync(id)
        let after = await server.requests.filter { $0 == "route" }.count
        XCTAssertEqual(after, requests, "Nobody downloads a path twice, or their own.")
    }

    func testWithoutAConnectionChangesWaitAndArriveLater() async throws {
        let (kim, mia, id) = try await group()
        await server.fail(with: .offline)
        kim.outings.change(id) { $0.title = "Später" }
        await kim.shared.sync(id)
        XCTAssertEqual(kim.shared.notices[id], .offline)
        XCTAssertEqual(kim.outings.outing(id)?.title, "Später")
        await server.fail(with: nil)
        await kim.shared.sync(id)
        await mia.shared.refresh(isAsked: true)
        XCTAssertNil(kim.shared.notices[id])
        XCTAssertEqual(mia.outings.outing(id)?.title, "Später")
    }

    func testAnotherBuddyShowsUpForTheOthers() async throws {
        let (kim, mia, id) = try await group()
        mia.look.choose(BuddyPreset.winter.look)
        await mia.shared.refresh(isAsked: true)
        await kim.shared.sync(id)
        XCTAssertEqual(kim.outings.outing(id)?.members.last?.look, BuddyPreset.winter.look)
    }

    func testUnsavingATourKeepsItForTheGroup() async throws {
        let (kim, _, id) = try await group()
        let model = AppModel(savedRoutes: kim.routes, outings: kim.outings)
        await model.removeSaved(ReviewRoutes.routes[0].id)
        XCTAssertEqual(kim.outings.outing(id)?.tours.count, 1)
        await kim.shared.sync(id)
        XCTAssertTrue(kim.routes.isSaved(ReviewRoutes.routes[0]), "It comes back from the group.")
    }

    // MARK: Coming and going

    func testLeavingAndStoppingKeepACopyForWhoeverStays() async throws {
        let (kim, mia, id) = try await group()
        try await mia.shared.leave(id)
        XCTAssertNil(mia.outings.outing(id))
        XCTAssertTrue(mia.routes.isSaved(ReviewRoutes.routes[0]))
        await kim.shared.sync(id)
        XCTAssertEqual(kim.outings.outing(id)?.members.map(\.name), ["Ben"])

        _ = try await mia.shared.join(SharedOutingFixture.link, name: "Mia", as: nil)
        try await kim.shared.stop(id)
        XCTAssertNil(kim.outings.outing(id)?.sharing)
        XCTAssertNil(kim.shared.notices[id])
        await mia.shared.refresh(isAsked: true)
        XCTAssertNil(mia.outings.outing(id)?.sharing)
        XCTAssertEqual(mia.outings.outing(id)?.title, "Harz")
        XCTAssertEqual(mia.shared.notices[id], .ended)
    }

    func testTakingAKeptPlaceKeepsItsVotes() async throws {
        let (kim, _, id) = try await group()
        let ben = try XCTUnwrap(kim.outings.outing(id)?.members.first { $0.name == "Ben" })
        kim.outings.change(id) { $0.toggleVote(for: $0.tours[0].id, by: ben.id) }
        await kim.shared.sync(id)
        let phone = await phone("ben")
        let invited = try await phone.shared.invited(SharedOutingFixture.link)
        XCTAssertEqual(invited.guests.map(\.id), [ben.id])
        _ = try await phone.shared.join(SharedOutingFixture.link, name: "Benni", as: ben.id)
        let outing = try XCTUnwrap(phone.outings.outing(id))
        XCTAssertEqual(outing.ownID, ben.id)
        XCTAssertTrue(outing.tours[0].votes.contains(ben.id))
        XCTAssertEqual(phone.shared.suggestedName, "Benni")
    }

    func testWithoutAnAccountAFriendSeesThePreviewAndCannotJoin() async throws {
        let (_, _, id) = try await group()
        let stranger = await phone("")
        let invited = try await stranger.shared.invited(SharedOutingFixture.link)
        XCTAssertNil(invited.id)
        XCTAssertEqual(invited.people, 3)
        XCTAssertEqual(invited.guests, [])
        do { _ = try await stranger.shared.join(SharedOutingFixture.link, name: "Eve", as: nil); XCTFail("Joining needs an account.") } catch {
            XCTAssertEqual(error as? SharedOutingError, .signedOut)
        }
        XCTAssertNil(stranger.outings.outing(id))
    }

    func testTheLinkCanBeRenewedAndTurnedOff() async throws {
        let (kim, _, id) = try await group()
        let next = try await kim.shared.link(for: id, .renew)
        XCTAssertNotEqual(OutingLink.token(in: next), SharedOutingFixture.link)
        try await kim.shared.endLink(for: id)
        XCTAssertEqual(kim.outings.outing(id)?.sharing?.isInviting, false)
    }

    func testOnlyInvitationsOpen() {
        let token = SharedOutingFixture.link
        for good in ["https://getwanderful.app/ausflug#\(token)", "wanderful://ausflug#\(token)"] { XCTAssertEqual(OutingLink.token(in: URL(string: good)!), token) }
        for bad in ["https://getwanderful.app/ausflug", "https://example.com/ausflug#\(token)", "wanderful://profil#\(token)", "wanderful://ausflug#abc", "http://getwanderful.app/ausflug#\(token)"] {
            XCTAssertNil(OutingLink.token(in: URL(string: bad)!), bad)
        }
    }

    func testSharingStaysOffUnlessTheBuildAsksForIt() {
        XCTAssertFalse(SharedOutingsModel.isEnabled(info: [:]))
        XCTAssertFalse(SharedOutingsModel.isEnabled(info: ["WANDERFUL_SHARED_OUTINGS_ENABLED": "$(WANDERFUL_SHARED_OUTINGS_ENABLED)"]))
        XCTAssertTrue(SharedOutingsModel.isEnabled(info: ["WANDERFUL_SHARED_OUTINGS_ENABLED": "true"]))
        XCTAssertNil(AppModel().sharedOutings)
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "WANDERFUL_SHARED_OUTINGS_ENABLED") as? String, "false")
    }

    // MARK: On the wire

    /// The same request is part of the server's tests (`backend/test/sharedOutings.test.js`).
    func testTheRequestLooksAsTheServerExpects() async throws {
        let route = UUID(uuidString: "AAAAAAAA-1111-4111-8111-111111111111")!, ben = UUID(uuidString: "BBBBBBBB-2222-4222-8222-222222222222")!
        let pot = UUID(uuidString: "CCCCCCCC-3333-4333-8333-333333333333")!, me = UUID(uuidString: "DDDDDDDD-4444-4444-8444-444444444444")!
        var tour = OutingTour(id: route, day: 1, isFixed: false, startMinutes: 600)
        tour.meetingPlace = "Marktplatz"
        let step = SharedOutingStep(
            changes: [.details(title: "Harz", firstDay: OutingDay(year: 2027, month: 5, day: 8), dayCount: 2), .putMember(OutingMember(id: ben, name: "Ben", look: .classic)),
                      .putTour(tour), .vote(tour: route, member: me, isIn: true), .putThing(OutingThing(id: pot, kind: .pot)), .bring(thing: pot, member: me), .bring(thing: pot, member: nil)],
            summaries: [route: .init(title: "Runde", distanceMeters: 12_300, durationSeconds: 14_400, ascentMeters: 420)], routes: [route: "Um91dGU="])
        StubProtocol.reply = (200, Data(Self.reply.utf8))
        let outing = try await service().sync(route, sending: step, token: "secret")
        let request = try XCTUnwrap(StubProtocol.last)
        XCTAssertEqual(request.url?.absoluteString, "https://backend.example/api/account/outings/sync")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        let expected = try JSONSerialization.jsonObject(with: Data(Self.request.utf8)) as? NSDictionary
        XCTAssertEqual(try JSONSerialization.jsonObject(with: StubProtocol.body) as? NSDictionary, expected)

        XCTAssertEqual(outing.me.name, "Kim")
        XCTAssertEqual(outing.contents.members.map(\.name), ["Ben"])
        XCTAssertEqual(outing.accounts, [])
        XCTAssertEqual(outing.contents.tours.first?.votes, [me])
        XCTAssertEqual(outing.routeVersions, [route: 3])
        XCTAssertEqual(outing.contents.things.map(\.kind), [.pot, nil])
        XCTAssertEqual(outing.contents.things.last?.label, "drone", "A thing only newer apps know keeps its name.")
    }

    func testAnswersOfTheServerBecomePlainReasons() async {
        for (status, reason) in [(401, SharedOutingError.signedOut), (403, .gone), (404, .gone), (409, .full), (410, .linkEnded), (429, .unavailable), (503, .unavailable)] {
            StubProtocol.reply = (status, Data("{}".utf8))
            do { _ = try await service().list("x"); XCTFail("\(status)") } catch { XCTAssertEqual(error as? SharedOutingError, reason) }
        }
        StubProtocol.reply = (200, Data("[]".utf8))
        do { _ = try await service().list("x"); XCTFail("Not an answer.") } catch { XCTAssertEqual(error as? SharedOutingError, .unavailable) }
    }

    private func service() -> BackendSharedOutingService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return BackendSharedOutingService(baseURL: URL(string: "https://backend.example")!, session: URLSession(configuration: configuration))
    }

    private static let look = #"{"color":"meadow","outfit":"neckerchief","companion":"bird"}"#
    private static let request = """
    {"id":"AAAAAAAA-1111-4111-8111-111111111111","routes":{"aaaaaaaa-1111-4111-8111-111111111111":"Um91dGU="},"changes":[
    {"type":"details","title":"Harz","firstDay":"2027-05-08","dayCount":2},
    {"type":"member.put","member":{"id":"BBBBBBBB-2222-4222-8222-222222222222","name":"Ben","look":\(look)}},
    {"type":"tour.put","tour":{"id":"AAAAAAAA-1111-4111-8111-111111111111","day":1,"isFixed":false,"startMinutes":600,"meetingPlace":"Marktplatz",
     "summary":{"title":"Runde","distanceMeters":12300,"durationSeconds":14400,"ascentMeters":420}}},
    {"type":"vote","tour":"AAAAAAAA-1111-4111-8111-111111111111","member":"DDDDDDDD-4444-4444-8444-444444444444","on":true},
    {"type":"thing.put","thing":{"id":"CCCCCCCC-3333-4333-8333-333333333333","kind":"pot"}},
    {"type":"bring","thing":"CCCCCCCC-3333-4333-8333-333333333333","member":"DDDDDDDD-4444-4444-8444-444444444444"},
    {"type":"bring","thing":"CCCCCCCC-3333-4333-8333-333333333333"}]}
    """
    private static let reply = """
    {"outing":{"id":"eeeeeeee-5555-4555-8555-555555555555","revision":4,"me":"dddddddd-4444-4444-8444-444444444444","isOwner":true,"isInviting":false,
    "title":"Harz","firstDay":"2027-05-08","dayCount":2,"members":[
    {"id":"dddddddd-4444-4444-8444-444444444444","name":"Kim","look":{"color":"meadow","headwear":null,"outfit":null,"companion":null},"hasAccount":true,"isOwner":true},
    {"id":"bbbbbbbb-2222-4222-8222-222222222222","name":"Ben","look":{"color":"meadow","headwear":null,"outfit":null,"companion":null},"hasAccount":false,"isOwner":false}],
    "tours":[{"id":"aaaaaaaa-1111-4111-8111-111111111111","day":1,"isFixed":false,"startMinutes":600,"meetingMinutes":null,"meetingPlace":"Marktplatz","votes":["dddddddd-4444-4444-8444-444444444444"],"routeVersion":3}],
    "things":[{"id":"cccccccc-3333-4333-8333-333333333333","kind":"pot","label":null,"bringer":null},{"id":"cccccccc-3333-4333-8333-333333333334","kind":"drone","label":null,"bringer":null}]}}
    """
}

/// Answers every request with one prepared reply.
private final class StubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var reply: (Int, Data) = (200, Data())
    nonisolated(unsafe) static var last: URLRequest?
    nonisolated(unsafe) static var body = Data()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.last = request
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data(), buffer = [UInt8](repeating: 0, count: 4_096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(contentsOf: buffer[..<count]) }
            stream.close()
            Self.body = data
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.reply.0, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.reply.1)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
