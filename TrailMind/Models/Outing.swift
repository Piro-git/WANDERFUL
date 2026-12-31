import Foundation

/// A day in the calendar, without a time or a time zone.
nonisolated struct OutingDay: Codable, Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    func date(minutes: Int = 0, calendar: Calendar = .current) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: minutes / 60, minute: minutes % 60))
    }

    func adding(_ days: Int, calendar: Calendar = .current) -> OutingDay {
        // Noon exists on every day, also when the clocks change.
        guard let noon = date(minutes: 720, calendar: calendar), let later = calendar.date(byAdding: .day, value: days, to: noon) else { return self }
        return OutingDay(later, calendar: calendar)
    }

    func days(until other: OutingDay, calendar: Calendar = .current) -> Int {
        guard let from = date(minutes: 720, calendar: calendar), let to = other.date(minutes: 720, calendar: calendar) else { return 0 }
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    static func < (a: OutingDay, b: OutingDay) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

/// Somebody who comes along.
nonisolated struct OutingMember: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var look: BuddyLook

    static let nameLimit = 40
}

/// A saved route on one of the days.
nonisolated struct OutingTour: Codable, Identifiable, Hashable, Sendable {
    /// The id of the saved route.
    let id: UUID
    /// Counted from the first day of the outing.
    var day: Int
    /// A suggestion until the group has settled on it.
    var isFixed: Bool
    var startMinutes: Int?
    var meetingMinutes: Int?
    var meetingPlace: String?
    var votes: Set<UUID> = []

    static let placeLimit = 80
    static let defaultStartMinutes = 10 * 60
}

/// Something only one person has to carry.
nonisolated struct OutingThing: Codable, Identifiable, Hashable, Sendable {
    /// Things with their own drawing and name in both languages.
    enum Kind: String, Codable, CaseIterable, Sendable { case aid, pot, power, food, bottle, light, sun, map, tent }

    let id: UUID
    var kind: Kind?
    /// The person's own words, when it is none of the known things.
    var label: String?
    var bringer: UUID?

    init(id: UUID = UUID(), kind: Kind) { self.id = id; self.kind = kind }
    init(id: UUID = UUID(), label: String) { self.id = id; self.label = label }

    static let labelLimit = 40
}

/// One or more days out, alone or together: tours, who comes along and who brings what.
nonisolated struct Outing: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var title: String
    /// Where it goes, a region or a place. Stays on this phone and only helps with planning.
    var area: String?
    /// Open until the group has found a date.
    var firstDay: OutingDay?
    var dayCount: Int
    /// The person this phone belongs to. The name and Buddy come from the profile.
    let ownID: UUID
    /// Everybody else.
    var members: [OutingMember] = []
    var tours: [OutingTour] = []
    var things: [OutingThing] = []
    /// Set while friends plan along with their own app.
    var sharing: OutingSharing?
    let createdAt: Date
    var updatedAt: Date

    static let titleLimit = 60
    static let areaLimit = 60
    static let dayLimit = 14
    static let memberLimit = 12
    static let tourLimit = 30
    static let thingLimit = 24

    init(id: UUID = UUID(), title: String, area: String? = nil, firstDay: OutingDay? = nil, dayCount: Int = 1, ownID: UUID = UUID(), now: Date = .now) {
        self.id = id
        self.title = Self.clean(title, limit: Self.titleLimit)
        self.area = Self.cleanArea(area)
        self.firstDay = firstDay
        self.dayCount = min(max(1, dayCount), Self.dayLimit)
        self.ownID = ownID
        createdAt = now
        updatedAt = now
        things = (dayCount > 1 ? [.aid, .pot, .power] : [.aid, .food, .power]).map { OutingThing(kind: $0) }
    }

    var lastDay: OutingDay? { firstDay?.adding(dayCount - 1) }
    var isTogether: Bool { !members.isEmpty }

    func day(_ index: Int) -> OutingDay? { firstDay?.adding(index) }

    /// Settled tours first, then the ones most people like.
    func tours(on day: Int) -> [OutingTour] {
        tours.enumerated().filter { $0.element.day == day }.sorted { a, b in
            if a.element.isFixed != b.element.isFixed { return a.element.isFixed }
            if a.element.votes.count != b.element.votes.count { return a.element.votes.count > b.element.votes.count }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// When a tour sets off. Nil while the date is open.
    func start(of tour: OutingTour, calendar: Calendar = .current) -> Date? {
        day(tour.day)?.date(minutes: tour.startMinutes ?? OutingTour.defaultStartMinutes, calendar: calendar)
    }

    // MARK: Changes

    /// A tour alone is settled at once; in a group it starts as a suggestion the person who added it likes.
    mutating func add(route: UUID, day: Int, spanning days: Int = 1, startMinutes: Int? = nil) {
        tours.removeAll { $0.id == route }
        guard tours.count < Self.tourLimit else { return }
        let day = min(max(0, day), Self.dayLimit - 1)
        dayCount = min(Self.dayLimit, max(dayCount, day + max(1, days)))
        tours.append(OutingTour(id: route, day: day, isFixed: !isTogether, startMinutes: startMinutes, votes: [ownID]))
    }

    mutating func setDays(_ count: Int) {
        dayCount = min(max(1, count), Self.dayLimit)
        for index in tours.indices { tours[index].day = min(tours[index].day, dayCount - 1) }
    }

    /// Votes and things of somebody who does not come along are open again.
    mutating func remove(member: UUID) {
        members.removeAll { $0.id == member }
        for index in tours.indices { tours[index].votes.remove(member) }
        for index in things.indices where things[index].bringer == member { things[index].bringer = nil }
    }

    mutating func toggleVote(for tour: UUID, by member: UUID) {
        guard let index = tours.firstIndex(where: { $0.id == tour }) else { return }
        if tours[index].votes.remove(member) == nil { tours[index].votes.insert(member) }
    }

    static func cleanArea(_ text: String?) -> String? {
        let area = clean(text ?? "", limit: areaLimit)
        return area.isEmpty ? nil : area
    }

    static func clean(_ text: String, limit: Int) -> String {
        String(text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces).prefix(limit))
    }
}
