import Foundation

/// Outings on Wanderful's own server, only for people who share one.
protocol SharedOutingServing: Sendable {
    func list(_ token: String) async throws -> [SharedOuting]
    func create(_ outing: Outing, me: OutingMember, token: String) async throws -> SharedOuting
    func sync(_ id: UUID, sending step: SharedOutingStep, token: String) async throws -> SharedOuting
    func route(_ route: UUID, in id: UUID, token: String) async throws -> String
    func invitation(_ id: UUID, action: SharedOutingLinkAction, token: String) async throws -> String?
    func invited(_ link: String, token: String?) async throws -> InvitedOuting
    func join(_ link: String, name: String, look: BuddyLook, as guest: UUID?, token: String) async throws -> SharedOuting
    func leave(_ id: UUID, token: String) async throws
    func delete(_ id: UUID, token: String) async throws
}

nonisolated enum SharedOutingLinkAction: String, Sendable { case current, renew, off }

nonisolated enum SharedOutingError: Error, Equatable, Sendable {
    case signedOut, gone, linkEnded, full, offline, unavailable
}

/// Changes for one request, with the routes of the tours that are new.
nonisolated struct SharedOutingStep: Sendable, Equatable {
    struct Summary: Hashable, Sendable { let title: String; let distanceMeters: Int; let durationSeconds: Int; let ascentMeters: Int }

    var changes: [OutingChange] = []
    var me: OutingMember?
    var summaries: [UUID: Summary] = [:]
    var routes: [UUID: String] = [:]
}

/// An outing as the service sees it. It knows who asked.
nonisolated struct SharedOuting: Sendable, Hashable {
    let id: UUID
    let me: OutingMember
    let isOwner: Bool
    let isInviting: Bool
    let accounts: Set<UUID>
    /// Without the person who asked.
    let contents: OutingContents
    let revision: Int
    /// Counts up whenever somebody adjusts the path of a tour.
    let routeVersions: [UUID: Int]

    var sharing: OutingSharing {
        OutingSharing(isOwner: isOwner, isInviting: isInviting, ownName: me.name, ownLook: me.look, accounts: accounts, confirmed: contents,
                      revision: revision, latestRoutes: routeVersions)
    }
}

/// What a link leads to, before joining.
nonisolated struct InvitedOuting: Sendable, Hashable, Decodable {
    struct Tour: Sendable, Hashable, Decodable {
        let day: Int
        let startMinutes: Int?
        let title: String
        let distanceMeters: Int
        let durationSeconds: Int
        let ascentMeters: Int
    }

    var id: UUID?
    let title: String
    let firstDay: OutingDay?
    let dayCount: Int
    let people: Int
    let tours: [Tour]
    /// Only for signed-in people.
    var isMember = false
    var guests: [OutingMember] = []

    private enum CodingKeys: CodingKey { case id, title, firstDay, dayCount, people, tours, isMember, guests }

    init(id: UUID? = nil, title: String, firstDay: OutingDay?, dayCount: Int, people: Int, tours: [Tour], guests: [OutingMember] = []) {
        self.id = id
        self.title = title
        self.firstDay = firstDay
        self.dayCount = dayCount
        self.people = people
        self.tours = tours
        self.guests = guests
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        firstDay = try values.decodeIfPresent(String.self, forKey: .firstDay).flatMap(OutingDay.init(iso:))
        dayCount = try values.decode(Int.self, forKey: .dayCount)
        people = try values.decode(Int.self, forKey: .people)
        tours = try values.decode([Tour].self, forKey: .tours)
        isMember = try values.decodeIfPresent(Bool.self, forKey: .isMember) ?? false
        guests = try values.decodeIfPresent([OutingMember].self, forKey: .guests) ?? []
    }
}

nonisolated extension OutingDay {
    var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }

    init?(iso: String) {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }
}

/// The link friends get. The part after the # never reaches a web server or a link preview.
nonisolated enum OutingLink {
    static func url(_ token: String) -> URL? { URL(string: "https://getwanderful.app/ausflug#\(token)") }

    static func token(in url: URL) -> String? {
        let isPage = url.scheme == "https" && url.host() == "getwanderful.app" && url.path() == "/ausflug"
        let isApp = url.scheme == "wanderful" && url.host() == "ausflug"
        guard isPage || isApp, let token = url.fragment(), token.wholeMatch(of: /[A-Za-z0-9_-]{32}/) != nil else { return nil }
        return token
    }
}

nonisolated struct BackendSharedOutingService: SharedOutingServing {
    let baseURL: URL
    var session: URLSession = .shared

    private struct One: Decodable { let outing: WireOuting }
    private struct Many: Decodable { let outings: [WireOuting] }
    private struct Empty: Codable {}

    func list(_ token: String) async throws -> [SharedOuting] {
        let reply: Many = try await post("list", Empty(), token)
        return reply.outings.compactMap(\.value)
    }

    func create(_ outing: Outing, me: OutingMember, token: String) async throws -> SharedOuting {
        struct Body: Encodable {
            struct Start: Encodable { let id: UUID; let title: String; let firstDay: String?; let dayCount: Int; let me: OutingMember }
            let outing: Start
        }
        return try one(await post("create", Body(outing: .init(id: outing.id, title: outing.title, firstDay: outing.firstDay?.iso, dayCount: outing.dayCount, me: me)), token))
    }

    func sync(_ id: UUID, sending step: SharedOutingStep, token: String) async throws -> SharedOuting {
        struct Body: Encodable { let id: UUID; let changes: [WireChange]; let routes: [String: String] }
        let own = step.me.map { [WireChange(change: .putMember($0))] } ?? []
        let changes = own + step.changes.map { WireChange(change: $0, summary: $0.tour.flatMap { step.summaries[$0] }) }
        let routes = Dictionary(uniqueKeysWithValues: step.routes.map { ($0.key.uuidString.lowercased(), $0.value) })
        return try one(await post("sync", Body(id: id, changes: changes, routes: routes), token))
    }

    func route(_ route: UUID, in id: UUID, token: String) async throws -> String {
        struct Body: Encodable { let id: UUID; let routeID: UUID }
        struct Reply: Decodable { let route: String }
        let reply: Reply = try await post("route", Body(id: id, routeID: route), token)
        return reply.route
    }

    func invitation(_ id: UUID, action: SharedOutingLinkAction, token: String) async throws -> String? {
        struct Body: Encodable { let id: UUID; let action: String }
        struct Reply: Decodable { let token: String? }
        let reply: Reply = try await post("invitation", Body(id: id, action: action.rawValue), token)
        return reply.token
    }

    func invited(_ link: String, token: String?) async throws -> InvitedOuting {
        struct Reply: Decodable { let invitation: InvitedOuting }
        let reply: Reply = try await post(token == nil ? "preview" : "invited", ["token": link], token)
        return reply.invitation
    }

    func join(_ link: String, name: String, look: BuddyLook, as guest: UUID?, token: String) async throws -> SharedOuting {
        struct Body: Encodable { let token: String; let name: String; let look: BuddyLook; let guest: UUID? }
        return try one(await post("join", Body(token: link, name: name, look: look, guest: guest), token))
    }

    func leave(_ id: UUID, token: String) async throws { let _: Empty = try await post("leave", ["id": id.uuidString], token) }
    func delete(_ id: UUID, token: String) async throws { let _: Empty = try await post("delete", ["id": id.uuidString], token) }

    private func one(_ reply: One) throws -> SharedOuting {
        guard let value = reply.outing.value else { throw SharedOutingError.unavailable }
        return value
    }

    private func post<Body: Encodable, Reply: Decodable>(_ action: String, _ body: Body, _ token: String?) async throws -> Reply {
        var request = URLRequest(url: baseURL.appending(path: "api/account/outings/\(action)"))
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.timeoutInterval = 30
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONEncoder().encode(body)
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch let error as URLError where error.code == .cancelled { throw CancellationError() }
        catch is URLError { throw SharedOutingError.offline }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 401: throw SharedOutingError.signedOut
        case 403, 404: throw SharedOutingError.gone
        case 409: throw SharedOutingError.full
        case 410: throw SharedOutingError.linkEnded
        default: throw SharedOutingError.unavailable
        }
        do { return try JSONDecoder().decode(Reply.self, from: data) } catch { throw SharedOutingError.unavailable }
    }
}

// MARK: On the wire

private nonisolated struct WireOuting: Decodable {
    struct Member: Decodable { let id: UUID; let name: String; let look: BuddyLook; let hasAccount: Bool }
    struct Tour: Decodable { let id: UUID; let day: Int; let isFixed: Bool; let startMinutes: Int?; let meetingMinutes: Int?; let meetingPlace: String?; let votes: [UUID]; let routeVersion: Int }
    struct Thing: Decodable { let id: UUID; let kind: String?; let label: String?; let bringer: UUID? }

    let id: UUID, me: UUID
    let revision: Int
    let isOwner: Bool, isInviting: Bool
    let title: String
    let firstDay: String?
    let dayCount: Int
    let members: [Member]
    let tours: [Tour]
    let things: [Thing]

    /// Nil when it breaks the app's own limits. Names and places come from other people.
    var value: SharedOuting? {
        guard let own = members.first(where: { $0.id == me }), (1...Outing.dayLimit).contains(dayCount), tours.allSatisfy({ (0..<dayCount).contains($0.day) }) else { return nil }
        func member(_ wire: Member) -> OutingMember { OutingMember(id: wire.id, name: Outing.clean(wire.name, limit: OutingMember.nameLimit), look: wire.look) }
        let others = members.filter { $0.id != me }
        return SharedOuting(
            id: id, me: member(own), isOwner: isOwner, isInviting: isInviting, accounts: Set(others.filter(\.hasAccount).map(\.id)),
            contents: OutingContents(
                title: Outing.clean(title, limit: Outing.titleLimit), firstDay: firstDay.flatMap(OutingDay.init(iso:)), dayCount: dayCount,
                members: others.map(member),
                tours: tours.map {
                    OutingTour(id: $0.id, day: $0.day, isFixed: $0.isFixed, startMinutes: $0.startMinutes, meetingMinutes: $0.meetingMinutes,
                               meetingPlace: $0.meetingPlace.map { Outing.clean($0, limit: OutingTour.placeLimit) }, votes: Set($0.votes))
                },
                things: things.map { wire in
                    // A newer app may know more things. Its name for them still says what is meant.
                    let kind = wire.kind.flatMap(OutingThing.Kind.init)
                    var thing = kind.map { OutingThing(id: wire.id, kind: $0) } ?? OutingThing(id: wire.id, label: Outing.clean(wire.label ?? wire.kind ?? "", limit: OutingThing.labelLimit))
                    thing.bringer = wire.bringer
                    return thing
                }),
            revision: revision, routeVersions: Dictionary(tours.map { ($0.id, $0.routeVersion) }, uniquingKeysWith: max))
    }
}

nonisolated struct WireChange: Encodable {
    let change: OutingChange
    var summary: SharedOutingStep.Summary?

    private enum Key: String, CodingKey { case type, title, firstDay, dayCount, member, id, tour, on, thing }
    private enum TourKey: CodingKey { case id, day, isFixed, startMinutes, meetingMinutes, meetingPlace, summary }
    private enum SummaryKey: CodingKey { case title, distanceMeters, durationSeconds, ascentMeters }
    private enum ThingKey: CodingKey { case id, kind, label }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: Key.self)
        switch change {
        case let .details(title, firstDay, dayCount):
            try values.encode("details", forKey: .type)
            try values.encode(title, forKey: .title)
            try values.encodeIfPresent(firstDay?.iso, forKey: .firstDay)
            try values.encode(dayCount, forKey: .dayCount)
        case let .putMember(member):
            try values.encode("member.put", forKey: .type)
            try values.encode(member, forKey: .member)
        case let .removeMember(id):
            try values.encode("member.remove", forKey: .type)
            try values.encode(id, forKey: .id)
        case let .putTour(tour):
            try values.encode("tour.put", forKey: .type)
            var wire = values.nestedContainer(keyedBy: TourKey.self, forKey: .tour)
            try wire.encode(tour.id, forKey: .id)
            try wire.encode(tour.day, forKey: .day)
            try wire.encode(tour.isFixed, forKey: .isFixed)
            try wire.encodeIfPresent(tour.startMinutes, forKey: .startMinutes)
            try wire.encodeIfPresent(tour.meetingMinutes, forKey: .meetingMinutes)
            try wire.encodeIfPresent(tour.meetingPlace, forKey: .meetingPlace)
            if let summary {
                var facts = wire.nestedContainer(keyedBy: SummaryKey.self, forKey: .summary)
                try facts.encode(summary.title, forKey: .title)
                try facts.encode(summary.distanceMeters, forKey: .distanceMeters)
                try facts.encode(summary.durationSeconds, forKey: .durationSeconds)
                try facts.encode(summary.ascentMeters, forKey: .ascentMeters)
            }
        case let .removeTour(id):
            try values.encode("tour.remove", forKey: .type)
            try values.encode(id, forKey: .id)
        case let .vote(tour, member, isIn):
            try values.encode("vote", forKey: .type)
            try values.encode(tour, forKey: .tour)
            try values.encode(member, forKey: .member)
            try values.encode(isIn, forKey: .on)
        case let .putThing(thing):
            try values.encode("thing.put", forKey: .type)
            var wire = values.nestedContainer(keyedBy: ThingKey.self, forKey: .thing)
            try wire.encode(thing.id, forKey: .id)
            try wire.encodeIfPresent(thing.kind, forKey: .kind)
            try wire.encodeIfPresent(thing.label, forKey: .label)
        case let .removeThing(id):
            try values.encode("thing.remove", forKey: .type)
            try values.encode(id, forKey: .id)
        case let .bring(thing, member):
            try values.encode("bring", forKey: .type)
            try values.encode(thing, forKey: .thing)
            try values.encodeIfPresent(member, forKey: .member)
        }
    }
}
