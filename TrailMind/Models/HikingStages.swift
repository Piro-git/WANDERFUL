import Foundation
import CoreLocation

/// A contiguous slice of the verified polyline. A break is a planning point,
/// never a claim about a bed, permission, or a connection to a nearby hut.
struct HikingStage: Identifiable, Hashable {
    let id: Int
    let range: ClosedRange<Int>
    let kilometers: Double
    let finishKilometers: Double
    let ascent: Int?
    let nearbyStay: String?
    var town: StageTown? = nil

    static func plan(path: [GeoPoint], days: Int, stays: [RouteStays.Candidate] = [], towns: [StageTown] = []) -> [Self] {
        guard MultiDayPromptReading.dayRange.contains(days), path.count > days,
              path.count <= 20_000, path.allSatisfy({ abs($0.latitude) <= 90 && abs($0.longitude) <= 180 }) else { return [] }
        let locations = path.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
        let hasElevation = path.allSatisfy { abs($0.elevationMeters ?? .infinity) < 20_000 }
        var distance = [0.0], climb = [0.0], effort = [0.0]
        for i in 1..<path.count {
            let gain = hasElevation ? max(0, (path[i].elevationMeters ?? 0) - (path[i-1].elevationMeters ?? 0)) : 0
            distance.append(distance[i-1] + locations[i].distance(from: locations[i-1]))
            climb.append(climb[i-1] + gain)
            // Balance effort using 100 m of ascent per equivalent kilometre.
            // This heuristic never enters the displayed distance or duration.
            effort.append(distance[i] + 10 * climb[i])
        }
        let last = path.count - 1
        let unit = effort[last] / Double(days)
        guard distance[last] >= Double(days) * 100, unit.isFinite else { return [] }
        let options = stays.filter { $0.nameKnown && ($0.category == .hut || $0.category == .campsite) }
            .map { ($0, CLLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)) }
        var used = Set<String>(), result = [Self](), start = 0
        for day in 1...days {
            var end = last
            var stay: RouteStays.Candidate?
            var town: StageTown?
            if day < days {
                let target = unit * Double(day)
                var best = Double.infinity
                // A village with lodgings close to the even share wins: leave the
                // route where it comes as close as measured. Otherwise keep the even split.
                if let mapped = towns.first(where: { $0.day == day }) {
                    let place = CLLocation(latitude: mapped.coordinate.latitude, longitude: mapped.coordinate.longitude)
                    for i in (start + 1)...(last - (days - day)) {
                        if effort[i] > target + unit * 0.4 { break }
                        guard abs(effort[i] - target) <= unit * 0.4, distance[i] - distance[start] >= 100 else { continue }
                        let meters = locations[i].distance(from: place)
                        if meters <= Double(mapped.offsetMeters) + 300, meters < best { best = meters; end = i; town = mapped }
                    }
                }
                if town == nil {
                    for i in (start + 1)...(last - (days - day)) {
                        let delta = abs(effort[i] - target)
                        // On sparse geometry use the nearest actual vertex even if it
                        // falls just outside the tighter lodging window.
                        if effort[i] > target + unit * 0.4 { break }
                        guard delta <= unit * 0.4, distance[i] - distance[start] >= 100 else { continue }
                        let nearby = options.filter { delta <= unit * 0.25 && !used.contains($0.0.id) && locations[i].distance(from: $0.1) <= 100 }
                            .min { locations[i].distance(from: $0.1) < locations[i].distance(from: $1.1) }
                        let score = delta - (nearby == nil ? 0 : unit * 0.25)
                        if score < best { best = score; end = i; stay = nearby?.0 }
                    }
                }
                guard end < last else { return [] }
            }
            guard distance[end] - distance[start] >= 100 else { return [] }
            if let stay { used.insert(stay.id) }
            result.append(Self(id: day, range: start...end, kilometers: (distance[end] - distance[start]) / 1000,
                               finishKilometers: distance[end] / 1000,
                               ascent: hasElevation ? Int((climb[end] - climb[start]).rounded()) : nil,
                               nearbyStay: stay?.name, town: town))
            start = end
        }
        return result
    }
}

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

    /// Optional context: anything unexpected falls back to the even split.
    static func checked(_ towns: [Self], days: Int, path: [GeoPoint]) -> [Self] {
        guard (2...14).contains(days), towns.count < days, Set(towns.map(\.day)).count == towns.count,
              Set(towns.map(\.id)).count == towns.count, (2...20_000).contains(path.count) else { return [] }
        return towns.filter { town in
            (1..<days).contains(town.day) && town.coordinate.isValid && (1...1000).contains(town.lodgings)
                && PlanningEvidenceDate.validLabel(town.name, maximum: 180)
                && town.id.range(of: "^osm:(node|way|relation):[1-9][0-9]*$", options: .regularExpression) != nil
                && (0...Int(maximumOffsetMeters)).contains(town.offsetMeters)
                && RouteStays.distanceToPath(town.coordinate, path: path) <= maximumOffsetMeters + 20
        }.sorted { $0.day < $1.day }
    }
}

nonisolated struct MappedTrailLine: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let version: Int
    let snapshotAt: String
    let points: [[Double]]

    static func checked(_ lines: [Self], now: Date) -> [Self] {
        guard lines.count <= 48, Set(lines.map(\.id)).count == lines.count,
              lines.reduce(0, { $0 + $1.points.count }) <= 800 else { return [] }
        return lines.filter { line in
            guard line.id.range(of: #"^[1-9][0-9]{0,15}\.[0-9]{1,4}$"#, options: .regularExpression) != nil,
                  line.version > 0, (2...100).contains(line.points.count),
                  let time = PlanningEvidenceDate.parse(line.snapshotAt),
                  (-300...604800).contains(now.timeIntervalSince(time)) else { return false }
            return line.points.allSatisfy { $0.count == 2 && abs($0[0]) <= 180 && abs($0[1]) <= 90 }
        }
    }
}
