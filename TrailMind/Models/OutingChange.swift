import Foundation

/// The part of an outing a group shares. Everybody sees themselves apart from the others.
nonisolated struct OutingContents: Codable, Hashable, Sendable {
    var title: String
    var firstDay: OutingDay?
    var dayCount: Int
    var members: [OutingMember] = []
    var tours: [OutingTour] = []
    var things: [OutingThing] = []

    mutating func apply(_ change: OutingChange) {
        switch change {
        case let .details(title, firstDay, dayCount):
            self.title = title
            self.firstDay = firstDay
            self.dayCount = dayCount
            for index in tours.indices { tours[index].day = min(tours[index].day, dayCount - 1) }
        case let .putMember(member):
            if let index = members.firstIndex(where: { $0.id == member.id }) { members[index] = member } else { members.append(member) }
        case let .removeMember(id):
            members.removeAll { $0.id == id }
            for index in tours.indices { tours[index].votes.remove(id) }
            for index in things.indices where things[index].bringer == id { things[index].bringer = nil }
        case let .putTour(tour):
            var tour = tour
            tour.day = min(tour.day, dayCount - 1)
            let index = tours.firstIndex { $0.id == tour.id }
            tour.votes = index.map { tours[$0].votes } ?? []
            if let index { tours[index] = tour } else { tours.append(tour) }
        case let .removeTour(id):
            tours.removeAll { $0.id == id }
        case let .vote(tour, member, isIn):
            guard let index = tours.firstIndex(where: { $0.id == tour }) else { return }
            if isIn { tours[index].votes.insert(member) } else { tours[index].votes.remove(member) }
        case let .putThing(thing):
            var thing = thing
            let index = things.firstIndex { $0.id == thing.id }
            thing.bringer = index.flatMap { things[$0].bringer }
            if let index { things[index] = thing } else { things.append(thing) }
        case let .removeThing(id):
            things.removeAll { $0.id == id }
        case let .bring(thing, member):
            guard let index = things.firstIndex(where: { $0.id == thing }) else { return }
            things[index].bringer = member
        }
    }

    func applying(_ changes: [OutingChange]) -> OutingContents {
        var contents = self
        changes.forEach { contents.apply($0) }
        return contents
    }
}

/// One step from one state of an outing to the next. Small steps let two people
/// change the same outing without overwriting each other.
nonisolated enum OutingChange: Hashable, Sendable {
    case details(title: String, firstDay: OutingDay?, dayCount: Int)
    case putMember(OutingMember)
    case removeMember(UUID)
    /// Without its votes; they are changes of their own.
    case putTour(OutingTour)
    case removeTour(UUID)
    case vote(tour: UUID, member: UUID, isIn: Bool)
    /// Without who brings it.
    case putThing(OutingThing)
    case removeThing(UUID)
    case bring(thing: UUID, member: UUID?)

    /// Everything that leads from one state to the other.
    static func changes(from old: OutingContents, to new: OutingContents) -> [OutingChange] {
        var state = old
        var changes: [OutingChange] = []
        func add(_ change: OutingChange) { changes.append(change); state.apply(change) }

        for member in old.members where !new.members.contains(where: { $0.id == member.id }) { add(.removeMember(member.id)) }
        for tour in old.tours where !new.tours.contains(where: { $0.id == tour.id }) { add(.removeTour(tour.id)) }
        for thing in old.things where !new.things.contains(where: { $0.id == thing.id }) { add(.removeThing(thing.id)) }
        if (state.title, state.dayCount) != (new.title, new.dayCount) || state.firstDay != new.firstDay {
            add(.details(title: new.title, firstDay: new.firstDay, dayCount: new.dayCount))
        }
        for member in new.members where state.members.first(where: { $0.id == member.id }) != member { add(.putMember(member)) }
        for tour in new.tours {
            var plain = tour
            plain.votes = state.tours.first { $0.id == tour.id }?.votes ?? []
            if state.tours.first(where: { $0.id == tour.id }) != plain { add(.putTour(plain)) }
            let votes = state.tours.first { $0.id == tour.id }?.votes ?? []
            for member in votes.subtracting(tour.votes).sorted(by: { $0.uuidString < $1.uuidString }) { add(.vote(tour: tour.id, member: member, isIn: false)) }
            for member in tour.votes.subtracting(votes).sorted(by: { $0.uuidString < $1.uuidString }) { add(.vote(tour: tour.id, member: member, isIn: true)) }
        }
        for thing in new.things {
            let known = state.things.first { $0.id == thing.id }
            if known?.kind != thing.kind || known?.label != thing.label { add(.putThing(thing)) }
            if known?.bringer != thing.bringer { add(.bring(thing: thing.id, member: thing.bringer)) }
        }
        return changes
    }

    /// The tour this change adds or belongs to.
    var tour: UUID? {
        switch self {
        case let .putTour(tour): tour.id
        case let .vote(tour, _, _): tour
        default: nil
        }
    }
}

/// What this phone knows about an outing that is planned together.
nonisolated struct OutingSharing: Codable, Hashable, Sendable {
    var isOwner: Bool
    /// Whether a link is in use.
    var isInviting: Bool
    /// How the others see this person.
    var ownName: String
    var ownLook: BuddyLook
    /// Everybody else who plans with their own app. The rest are guests.
    var accounts: Set<UUID>
    /// The last state from the service. The difference to it still has to be sent.
    var confirmed: OutingContents
    var revision: Int
    /// The newest version of every tour's path, and the one this phone has.
    var latestRoutes: [UUID: Int]
    var ownRoutes: [UUID: Int] = [:]
    /// Tours adjusted here that the others do not have yet.
    var unsentRoutes: Set<UUID> = []
}

nonisolated extension Outing {
    var contents: OutingContents {
        get { OutingContents(title: title, firstDay: firstDay, dayCount: dayCount, members: members, tours: tours, things: things) }
        set {
            title = newValue.title
            firstDay = newValue.firstDay
            dayCount = newValue.dayCount
            members = newValue.members
            tours = newValue.tours
            things = newValue.things
        }
    }

    /// Somebody who votes and packs with their own app. Nobody answers for them here.
    func answersAlone(_ member: UUID) -> Bool { sharing?.accounts.contains(member) == true }
}
