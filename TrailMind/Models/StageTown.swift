import Foundation

/// A mapped village, or a lodging where no village is mapped, at which a day can
/// end. The lodgings are counted on the map, never checked for free beds.
nonisolated struct StageTown: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case place, lodging }
    static let maximumOffsetMeters = 1500.0
    let day: Int
    let id: String
    let name: String
    let kind: Kind
    let coordinate: DynamicResearchCoordinate
    let lodgings: Int
    let offsetMeters: Int
    /// Where on the way the day ends there. Nil in older plans.
    var alongMeters: Int? = nil
    /// Places to sleep with a name, nearest first. Nil when nobody could look.
    var stays: [StageStay]? = nil

    /// Optional context: anything unexpected falls back to the even split. An end that
    /// somebody chose may lie at a place without a mapped lodging.
    static func checked(_ towns: [Self], days: Int, path: [GeoPoint], chosen: Bool = false) -> [Self] {
        guard towns.count < days, Set(towns.map(\.day)).count == towns.count else { return [] }
        return valid(towns, days: days, path: path, lodgings: chosen ? 0...1000 : 1...1000)
    }

    /// Other places each day could end at, in walking order.
    static func checkedOptions(_ towns: [Self], days: Int, path: [GeoPoint]) -> [Self] {
        guard towns.count <= 60 else { return [] }
        var seen: Set<String> = []
        return valid(towns, days: days, path: path, lodgings: 0...1000)
            .filter { $0.alongMeters != nil && seen.insert("\($0.day) \($0.id)").inserted }
            .sorted { ($0.day, $0.alongMeters ?? 0) < ($1.day, $1.alongMeters ?? 0) }
    }

    private static func valid(_ towns: [Self], days: Int, path: [GeoPoint], lodgings: ClosedRange<Int>) -> [Self] {
        guard (2...14).contains(days), (2...20_000).contains(path.count) else { return [] }
        return towns.filter { town in
            (1..<days).contains(town.day) && town.coordinate.isValid && lodgings.contains(town.lodgings)
                && PlanningEvidenceDate.validLabel(town.name, maximum: 180)
                && town.id.range(of: "^osm:(node|way|relation):[1-9][0-9]*$", options: .regularExpression) != nil
                && (0...Int(maximumOffsetMeters)).contains(town.offsetMeters)
                && (0...2_000_000).contains(town.alongMeters ?? 0)
                && RouteStays.distanceToPath(town.coordinate, path: path) <= maximumOffsetMeters + 20
        }.map { town in
            var town = town
            town.stays = town.stays.map(StageStay.checked)
            return town
        }.sorted { $0.day < $1.day }
    }

    func moved(toDay day: Int) -> StageTown {
        StageTown(day: day, id: id, name: name, kind: kind, coordinate: coordinate, lodgings: lodgings,
                  offsetMeters: offsetMeters, alongMeters: alongMeters, stays: stays)
    }
}

/// A place to sleep as the map knows it. Whether it is open, free or suits anyone is never known.
nonisolated struct StageStay: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        case hotel, hostel, motel
        case guestHouse = "guest_house", hut = "alpine_hut", campsite = "camp_site"
    }
    let id: String
    let name: String
    let kind: Kind
    let coordinate: DynamicResearchCoordinate
    var website: URL? = nil
    var phone: String? = nil
    /// Straight line from where the day ends.
    let meters: Int

    /// Whatever does not read as a lodging is left out, never repaired.
    static func checked(_ stays: [Self]) -> [Self] {
        var seen: Set<String> = []
        return stays.prefix(8).filter { stay in
            stay.coordinate.isValid && (0...10_000).contains(stay.meters) && seen.insert(stay.id).inserted
                && PlanningEvidenceDate.validLabel(stay.name, maximum: 180)
                && stay.id.range(of: "^osm:(node|way|relation):[1-9][0-9]*$", options: .regularExpression) != nil
        }.map { stay in
            var stay = stay
            if let site = stay.website, !(["http", "https"].contains(site.scheme?.lowercased() ?? "") && site.host()?.contains(".") == true
                && site.user() == nil && site.absoluteString.count <= 300) { stay.website = nil }
            if stay.phone?.range(of: #"^\+?[0-9][0-9 ()/.\-]{4,38}$"#, options: .regularExpression) == nil { stay.phone = nil }
            return stay
        }
    }
}

/// Another place one day could end at, and what the days beside it become.
struct DayEndChoice: Identifiable, Hashable {
    let town: StageTown
    /// The last point of the day on the path.
    let index: Int
    let isCurrent: Bool
    /// Length of the day that ends here and of the one that starts here.
    let kilometers: Double
    let nextKilometers: Double
    var id: String { town.id }
}

/// The next places at which one day gets shorter or longer. The night before decides for the last day.
struct DayMoves: Hashable {
    /// The day whose end moves.
    let night: Int
    let shorter: DayEndChoice?
    let longer: DayEndChoice?
}

extension TrailRoute {
    /// What a tap on minus or plus does for each day.
    var dayMoves: [Int: DayMoves] {
        let stages = HikingStage.of(self)
        guard stages.count > 1 else { return [:] }
        var moves: [Int: DayMoves] = [:]
        for night in 1..<stages.count {
            let choices = dayEndChoices(for: night), now = stages[night - 1].range.upperBound
            let earlier = choices.last { !$0.isCurrent && $0.index < now }, later = choices.first { !$0.isCurrent && $0.index > now }
            moves[night] = DayMoves(night: night, shorter: earlier, longer: later)
            if night == stages.count - 1 { moves[stages.count] = DayMoves(night: night, shorter: later, longer: earlier) }
        }
        return moves
    }

    /// Changes whenever the days could be split differently.
    var stagesID: Int {
        var hasher = Hasher()
        hasher.combine(id)
        hasher.combine(distanceKilometers)
        hasher.combine(path.count)
        hasher.combine(stageEnds)
        hasher.combine(stageTowns)
        return hasher.finalize()
    }

    /// Days closer together than this are no days.
    private static let shortestDayMeters = 1_000.0

    /// Everywhere the day could end, in walking order, with the present place among them.
    func dayEndChoices(for day: Int) -> [DayEndChoice] {
        let stages = HikingStage.of(self)
        guard (1..<stages.count).contains(day) else { return [] }
        let along = HikingStage.distances(on: path), stage = stages[day - 1], next = stages[day]
        let from = along[stage.range.lowerBound], to = along[next.range.upperBound], now = along[stage.range.upperBound]
        func choice(_ town: StageTown, at index: Int, isCurrent: Bool) -> DayEndChoice {
            DayEndChoice(town: town, index: index, isCurrent: isCurrent, kilometers: (along[index] - from) / 1_000, nextKilometers: (to - along[index]) / 1_000)
        }
        var choices = stageOptions.filter { $0.day == day && $0.id != stage.town?.id }.compactMap { town -> DayEndChoice? in
            guard let meters = town.alongMeters else { return nil }
            let index = HikingStage.index(at: Double(meters), in: along)
            guard along[index] - from >= Self.shortestDayMeters, to - along[index] >= Self.shortestDayMeters,
                  abs(along[index] - now) >= 100 else { return nil }
            return choice(town, at: index, isCurrent: false)
        }
        if let town = stage.town { choices.append(choice(town, at: stage.range.upperBound, isCurrent: true)) }
        return choices.sorted { ($0.index, $0.id) < ($1.index, $1.id) }
    }

    /// The same way with another end for one day. Nothing is routed again, because the place lies on the way.
    func endingDay(_ day: Int, at choice: DayEndChoice) -> TrailRoute {
        let stages = HikingStage.of(self)
        guard (1..<stages.count).contains(day), !choice.isCurrent,
              choice.index > stages[day - 1].range.lowerBound, choice.index < stages[day].range.upperBound else { return self }
        var result = self
        let along = HikingStage.distances(on: path), before = stages[day - 1]
        // The place the day ended at stays within reach.
        if var left = before.town {
            left.alongMeters = Int(along[before.range.upperBound].rounded())
            result.stageOptions.append(left)
        }
        result.stageOptions.removeAll { $0.day == day && $0.id == choice.town.id }
        result.stageOptions.sort { ($0.day, $0.alongMeters ?? 0) < ($1.day, $1.alongMeters ?? 0) }
        result.stageTowns = stages.compactMap(\.town).filter { $0.day != day } + [choice.town]
        result.stageTowns.sort { $0.day < $1.day }
        result.stageEnds = stages.dropLast().map(\.range.upperBound)
        result.stageEnds[day - 1] = choice.index
        return result
    }
}
