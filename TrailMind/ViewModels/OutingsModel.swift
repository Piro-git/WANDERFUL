import Foundation
import Observation

/// Every outing on this phone. Changes are written at once.
@Observable
final class OutingsModel {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    enum Failure: Equatable { case unreadable, notSaved }

    private(set) var outings: [Outing] = []
    private(set) var failure: Failure?
    /// The outing a tour is being planned for right now.
    var target: Target?
    /// An outing that should come up on the Trips tab.
    var opening: UUID?
    /// A tour just went into this outing.
    private(set) var celebrated: UUID?

    struct Target: Hashable {
        let outing: UUID
        let day: Int
        /// The whole trip at once instead of one day.
        var isWholeTrip = false
        /// Talked over with Buddy first.
        var isTalk = false
        /// Asking again for the same day is a new request.
        let id = UUID()
    }

    /// Tells the shared outings that something here still has to be sent.
    @ObservationIgnored var onChange: ((UUID) -> Void)?

    private let store: any OutingStoring
    private let packing: PreparationStore
    private var hasLoaded = false
    /// Nothing may be written over a file that could not be read.
    private var isBlocked = false

    init(store: any OutingStoring = FileOutingStore.application, packing: PreparationStore = PreparationStore()) {
        self.store = store
        self.packing = packing
    }

    func loadIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        do { outings = try store.load() } catch {
            isBlocked = true
            failure = .unreadable
        }
    }

    // MARK: Finding

    func outing(_ id: UUID) -> Outing? { outings.first { $0.id == id } }
    func outing(with route: UUID) -> Outing? { outings.first { outing in outing.tours.contains { $0.id == route } } }

    /// Dated ones in order, then those without a date. Past outings are kept apart.
    func upcoming(from today: OutingDay = OutingDay(.now)) -> [Outing] {
        outings.filter { ($0.lastDay ?? today) >= today }.sorted { a, b in
            switch (a.firstDay, b.firstDay) {
            case let (first?, second?) where first != second: first < second
            case (_?, nil): true
            case (nil, _?): false
            default: a.createdAt > b.createdAt
            }
        }
    }

    func past(before today: OutingDay = OutingDay(.now)) -> [Outing] {
        outings.filter { ($0.lastDay ?? today) < today }.sorted { ($0.firstDay ?? today) > ($1.firstDay ?? today) }
    }

    func next(from today: OutingDay = OutingDay(.now)) -> Outing? { upcoming(from: today).first }

    /// When the route sets off, if its outing has a date.
    func start(of route: UUID) -> Date? {
        guard let outing = outing(with: route), let tour = outing.tours.first(where: { $0.id == route }) else { return nil }
        return outing.start(of: tour)
    }

    // MARK: Changing

    @discardableResult
    func create(title: String, area: String? = nil, firstDay: OutingDay?, dayCount: Int) -> Outing? {
        guard !isBlocked else { return nil }
        let outing = Outing(title: title, area: area, firstDay: firstDay, dayCount: dayCount)
        outings.append(outing)
        persist()
        return outing
    }

    func change(_ id: UUID, _ change: (inout Outing) -> Void) {
        guard !isBlocked, let index = outings.firstIndex(where: { $0.id == id }) else { return }
        var outing = outings[index]
        change(&outing)
        guard outing != outings[index] else { return }
        outing.updatedAt = .now
        outings[index] = outing
        persist()
        if outing.sharing != nil { onChange?(id) }
    }

    /// Takes over what came from friends. Nothing is sent back because of it.
    func take(_ outing: Outing) {
        guard !isBlocked else { return }
        if let index = outings.firstIndex(where: { $0.id == outing.id }) {
            guard outings[index] != outing else { return }
            outings[index] = outing
        } else {
            outings.append(outing)
        }
        persist()
    }

    /// Puts a saved route on a day. It leaves the outing it was in before, and what was
    /// already packed for it counts here as well.
    func add(_ route: TrailRoute, to id: UUID, day: Int) {
        guard !isBlocked, outing(id) != nil else { return }
        for other in outings where other.id != id && other.tours.contains(where: { $0.id == route.id }) {
            change(other.id) { $0.tours.removeAll { $0.id == route.id } }
        }
        let minutes = route.plannedStartAt.map { Calendar.current.component(.hour, from: $0) * 60 + Calendar.current.component(.minute, from: $0) }
        change(id) { $0.add(route: route.id, day: day, spanning: route.hikingDayCount ?? 1, startMinutes: minutes) }
        packing.adopt(from: route.id, into: id)
        if target?.outing == id { target = nil }
        celebrated = id
    }

    func remove(route: UUID) {
        for outing in outings where outing.tours.contains(where: { $0.id == route }) {
            change(outing.id) { $0.tours.removeAll { $0.id == route } }
        }
    }

    /// The tours stay saved.
    func delete(_ id: UUID) {
        guard !isBlocked else { return }
        outings.removeAll { $0.id == id }
        if target?.outing == id { target = nil }
        packing.remove(id)
        persist()
    }

    /// Moves the start of a tour. A single tour takes the date of its outing along, and gives
    /// an open outing its date; otherwise the tour stays within the days of the outing.
    /// Returns the new start.
    @discardableResult
    func setStart(_ date: Date, of route: UUID) -> Date? {
        guard let outing = outing(with: route) else { return nil }
        let day = OutingDay(date)
        let minutes = Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
        change(outing.id) { outing in
            guard let index = outing.tours.firstIndex(where: { $0.id == route }) else { return }
            let offset = outing.firstDay.map { $0.days(until: day) }
            if let offset, (0..<outing.dayCount).contains(offset) {
                outing.tours[index].day = offset
            } else if offset == nil || outing.tours.count == 1 {
                outing.firstDay = day.adding(-outing.tours[index].day)
            } else if let offset {
                outing.tours[index].day = min(max(0, offset), outing.dayCount - 1)
            }
            outing.tours[index].startMinutes = minutes
        }
        return start(of: route)
    }

    /// When a tour that shares its outing with others may set off. Nil when it is free to move.
    func days(of route: UUID) -> ClosedRange<Date>? {
        guard let outing = outing(with: route), outing.tours.count > 1, let first = outing.firstDay?.date(),
              let end = outing.lastDay?.adding(1).date(), first < end else { return nil }
        return first...end.addingTimeInterval(-60)
    }

    func finishCelebration() { celebrated = nil }

    func dismissFailure() { failure = nil }

    private func persist() {
        do { try store.save(outings); failure = nil } catch { failure = .notSaved }
    }
}
