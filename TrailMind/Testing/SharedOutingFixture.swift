#if DEBUG && targetEnvironment(simulator)
import Foundation

/// A small outings server in memory for tests and review screens. Every token is a person.
actor SharedOutingFixture: SharedOutingServing {
    private struct Record {
        /// Everybody, the owner first.
        var contents: OutingContents
        var people: [String: UUID]
        var owner: String
        var link: String?
        var routes: [UUID: String] = [:]
        var versions: [UUID: Int] = [:]
        var revision = 1
    }

    private var records: [UUID: Record] = [:]
    private(set) var requests: [String] = []
    private var failure: SharedOutingError?

    nonisolated static let link = String(repeating: "k", count: 32)

    func fail(with error: SharedOutingError?) { failure = error }

    func list(_ token: String) throws -> [SharedOuting] {
        try note("list")
        return records.keys.compactMap { try? view($0, token) }
    }

    func create(_ outing: Outing, me: OutingMember, token: String) throws -> SharedOuting {
        try note("create")
        if records[outing.id] == nil {
            records[outing.id] = Record(contents: OutingContents(title: outing.title, firstDay: outing.firstDay, dayCount: outing.dayCount, members: [me]), people: [token: me.id], owner: token)
        }
        return try view(outing.id, token)
    }

    func sync(_ id: UUID, sending step: SharedOutingStep, token: String) throws -> SharedOuting {
        try note("sync")
        _ = try view(id, token)
        guard var record = records[id], let me = record.people[token] else { throw SharedOutingError.gone }
        let changes = (step.me.map { [.putMember($0)] } ?? []) + step.changes
        guard !changes.isEmpty else { return try view(id, token) }
        let known = Set(record.contents.tours.map(\.id))
        let accounts = Set(record.people.values)
        for change in changes {
            if case let .vote(_, member, _) = change, member != me, accounts.contains(member) { continue }
            if case let .bring(_, member?) = change, member != me, accounts.contains(member) { continue }
            if case let .removeMember(member) = change {
                guard member != me, !accounts.contains(member) || record.owner == token else { continue }
                record.people = record.people.filter { $0.value != member }
            }
            record.contents.apply(change)
        }
        record.contents.tours.removeAll { !known.contains($0.id) && step.routes[$0.id] == nil }
        for (route, packed) in step.routes where record.contents.tours.contains(where: { $0.id == route }) {
            record.routes[route] = packed
            record.versions[route, default: 0] += 1
        }
        record.revision += 1
        records[id] = record
        return try view(id, token)
    }

    func route(_ route: UUID, in id: UUID, token: String) throws -> String {
        try note("route")
        guard records[id]?.people[token] != nil, let packed = records[id]?.routes[route] else { throw SharedOutingError.gone }
        return packed
    }

    func invitation(_ id: UUID, action: SharedOutingLinkAction, token: String) throws -> String? {
        try note("invitation")
        guard records[id]?.people[token] != nil else { throw SharedOutingError.gone }
        switch action {
        case .current: if records[id]?.owner == token, records[id]?.link == nil { records[id]?.link = Self.link }
        case .renew: records[id]?.link = String(repeating: "n", count: 32)
        case .off: records[id]?.link = nil
        }
        return records[id]?.link
    }

    func invited(_ link: String, token: String?) throws -> InvitedOuting {
        try note(token == nil ? "preview" : "invited")
        guard let (id, record) = records.first(where: { $0.value.link == link }) else { throw SharedOutingError.linkEnded }
        let contents = record.contents
        let accounts = Set(record.people.values)
        var invited = InvitedOuting(
            title: contents.title, firstDay: contents.firstDay, dayCount: contents.dayCount, people: contents.members.count,
            tours: contents.tours.enumerated().map { index, tour in
                .init(day: tour.day, startMinutes: tour.startMinutes, title: index == 0 ? "Rundwanderung um Ilsenburg" : "Zum Brocken über den Eckerstausee",
                      distanceMeters: 12_300 + index * 4_100, durationSeconds: 14_400 + index * 3_600, ascentMeters: 420 + index * 260)
            })
        guard let token else { return invited }
        invited.id = id
        invited.isMember = record.people[token] != nil
        invited.guests = contents.members.filter { !accounts.contains($0.id) }
        return invited
    }

    func join(_ link: String, name: String, look: BuddyLook, as guest: UUID?, token: String) throws -> SharedOuting {
        try note("join")
        guard let (id, _) = records.first(where: { $0.value.link == link }), var record = records[id] else { throw SharedOutingError.linkEnded }
        if record.people[token] == nil {
            let member = OutingMember(id: guest ?? UUID(), name: name, look: look)
            record.contents.apply(.putMember(member))
            record.people[token] = member.id
            record.revision += 1
            records[id] = record
        }
        return try view(id, token)
    }

    func leave(_ id: UUID, token: String) throws {
        try note("leave")
        guard var record = records[id], let me = record.people.removeValue(forKey: token) else { throw SharedOutingError.gone }
        record.contents.apply(.removeMember(me))
        record.revision += 1
        records[id] = record
    }

    func delete(_ id: UUID, token: String) throws {
        try note("delete")
        guard records[id]?.owner == token else { throw SharedOutingError.gone }
        records[id] = nil
    }

    private func note(_ request: String) throws {
        requests.append(request)
        if let failure { throw failure }
    }

    private func view(_ id: UUID, _ token: String) throws -> SharedOuting {
        guard let record = records[id], let me = record.people[token], let own = record.contents.members.first(where: { $0.id == me }) else { throw SharedOutingError.gone }
        var contents = record.contents
        contents.members.removeAll { $0.id == me }
        return SharedOuting(id: id, me: own, isOwner: record.owner == token, isInviting: record.link != nil,
                            accounts: Set(record.people.values).subtracting([me]), contents: contents, revision: record.revision, routeVersions: record.versions)
    }
}

/// A person who is already signed in.
struct SignedInFixture: AccountSessionStoring {
    let token: String
    nonisolated func load() throws -> WanderfulAccountSession? { token.isEmpty ? nil : WanderfulAccountSession(accountID: token, token: token) }
    nonisolated func save(_ session: WanderfulAccountSession) throws {}
    nonisolated func clear() throws {}
}
#endif
