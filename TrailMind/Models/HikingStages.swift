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

    /// The days of a finished route. Empty for a tour of one day.
    static func of(_ route: TrailRoute) -> [Self] {
        guard let days = route.hikingDayCount, days > 1 else { return [] }
        let stages = plan(path: route.path, days: days, stays: route.routeStays?.isStale() == false ? (route.routeStays?.candidates ?? []) : [],
                          towns: route.stageTowns, ends: route.stageEnds)
        // Every small bump of the line counts here. The days share the climb the route is shown with.
        let bumps = stages.reduce(0) { $0 + ($1.ascent ?? 0) }
        guard bumps > 0, route.elevationGainMeters > 0 else { return stages }
        return stages.map { stage in
            Self(id: stage.id, range: stage.range, kilometers: stage.kilometers, finishKilometers: stage.finishKilometers,
                 ascent: stage.ascent.map { Int((Double($0) * Double(route.elevationGainMeters) / Double(bumps)).rounded()) },
                 nearbyStay: stage.nearbyStay, town: stage.town)
        }
    }

    /// Metres walked up to each point of a path.
    static func distances(on path: [GeoPoint]) -> [Double] {
        var total = 0.0, previous: CLLocation?
        return path.map { point in
            let location = CLLocation(latitude: point.latitude, longitude: point.longitude)
            total += previous.map { location.distance(from: $0) } ?? 0
            previous = location
            return total
        }
    }

    static func index(at meters: Double, in distances: [Double]) -> Int {
        let next = distances.firstIndex { $0 >= meters } ?? distances.count - 1
        return next > 0 && meters - distances[next - 1] < distances[next] - meters ? next - 1 : next
    }

    /// Ends that run along the path with a real day between them.
    private static func areValid(_ ends: [Int], days: Int, distance: [Double]) -> Bool {
        ends.count == days - 1 && zip([0] + ends, ends + [distance.count - 1]).allSatisfy { from, to in
            from < to && to < distance.count && distance[to] - distance[from] >= 100
        }
    }

    /// `ends` are the ends somebody chose. Without them every day takes an even share of the effort.
    static func plan(path: [GeoPoint], days: Int, stays: [RouteStays.Candidate] = [], towns: [StageTown] = [], ends: [Int] = []) -> [Self] {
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
        if areValid(ends, days: days, distance: distance) {
            return zip([0] + ends, ends + [last]).enumerated().map { index, span in
                Self(id: index + 1, range: span.0...span.1, kilometers: (distance[span.1] - distance[span.0]) / 1000,
                     finishKilometers: distance[span.1] / 1000,
                     ascent: hasElevation ? Int((climb[span.1] - climb[span.0]).rounded()) : nil,
                     nearbyStay: nil, town: index < days - 1 ? towns.first { $0.day == index + 1 } : nil)
            }
        }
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
                        // A way can pass a village twice. The plan says which time it means.
                        if let along = mapped.alongMeters, abs(distance[i] - Double(along)) > 600 + distance[i] * 0.01 { continue }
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
