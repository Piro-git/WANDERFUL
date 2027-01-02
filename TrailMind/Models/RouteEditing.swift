import Foundation

enum RouteEditing {
    /// Finished routes can be changed in place, hikes over several days as well.
    static func isOffered(for route: TrailRoute) -> Bool {
        guard route.path.count > 1 else { return false }
        if let days = route.hikingDayCount {
            guard route.activity == .hiking, (2...14).contains(days), route.distanceKilometers >= Double(days) else { return false }
        } else if route.routeType == .multiDay {
            return false
        }
        return route.isVerifiedRoutedResult
    }

    /// A tour over several days can end where it began as well.
    static func isLoop(_ route: TrailRoute) -> Bool {
        if route.routeType == .loop { return true }
        guard route.routeType == .multiDay, let first = route.path.first, let last = route.path.last else { return false }
        return RouteGeometry.meters(.init(latitude: first.latitude, longitude: first.longitude), last) <= 30
    }

    static let maximumStops = 6
    static let maximumOwnPoints = 6
    static let maximumPoints = 22
}

/// One place the route is led through: its ends, its stops and points set by hand.
struct RouteEditPoint: Identifiable, Hashable, Sendable {
    /// A night is where one day of a longer hike ends and the next one starts.
    enum Kind: String, Hashable, Sendable { case start, stop, via, night, end }

    /// "start", "end", "night-1", the id of the stop, or a local id for a point set by hand.
    let id: String
    let kind: Kind
    /// Where the marker stands. A stop can lie a little beside the way.
    var coordinate: DynamicResearchCoordinate
    /// The nearest point of the present line, in walking order.
    var lineIndex: Int
    var name: String?
    var category: String?
    /// The mapped village or lodging of a night.
    var town: String?

    static func nightID(_ day: Int) -> String { "night-\(day)" }
    /// The day that ends here. Nil for everything but a night.
    var endsDay: Int? { kind == .night ? Int(id.dropFirst("night-".count)) : nil }

    static func own(at coordinate: DynamicResearchCoordinate, lineIndex: Int) -> RouteEditPoint {
        RouteEditPoint(id: "via-" + UUID().uuidString, kind: .via, coordinate: coordinate, lineIndex: lineIndex)
    }
}

/// The same route with one thing changed, before the routing service has answered.
struct RouteEditDraft: Hashable, Sendable {
    var points: [RouteEditPoint]
    /// Points that lead somewhere new.
    var moved: Set<String> = []
    /// Legs that may be routed freely, by the index of their first point.
    var openLegs: Set<Int> = []
}

enum RouteEditCommand: String, CaseIterable, Identifiable, Sendable {
    case shorter, flatter, woods, reverse, longer
    /// Only for a hike over several days.
    case fewerDays = "fewer_days"
    var id: Self { self }
}

enum RouteEditChange: Hashable, Sendable {
    case points(RouteEditDraft)
    case command(RouteEditCommand)
    case words(String)

    /// Every other change keeps the number of days.
    var canTakeADayAway: Bool {
        switch self {
        case .command(.fewerDays), .words: true
        case .command, .points: false
        }
    }
}

/// Why the present route stayed as it is.
enum RouteEditRefusal: String, Error, Sendable {
    case noBetterWay = "no_better_way"
    case woodsUnknown = "woods_unknown"
    case wordsUnavailable = "words_unavailable"
    case notUnderstood = "not_understood"
    case stopNotFound = "stop_not_found"
    case placeNotFound = "place_not_found"
    case placeUnclear = "place_unclear"
    case placeTooFar = "place_too_far"
    case alreadyThere = "already_there"
    case tooManyPoints = "too_many_points"
    case noWayThere = "no_way_there"
    case noConnection = "no_connection"
    case pointOffPaths = "point_off_paths"
    case dayOrder = "day_order"
    case noOtherDayEnd = "no_other_day_end"
    case noFewerDays = "no_fewer_days"
}

struct RouteEditResult: Sendable {
    let route: TrailRoute
    let points: [RouteEditPoint]
    /// The part of a sentence that could not be done, with the name it was about.
    var left: RouteEditLeftover?
}

struct RouteEditLeftover: Hashable, Sendable {
    let refusal: RouteEditRefusal
    let detail: String?
}

// MARK: Changing the points

extension RouteEditDraft {
    /// The points a finished route is held by.
    static func points(of route: TrailRoute) -> [RouteEditPoint] {
        let path = route.path
        guard let first = path.first, let last = path.last else { return [] }
        func at(_ point: GeoPoint) -> DynamicResearchCoordinate { .init(latitude: point.latitude, longitude: point.longitude) }
        let start = route.waypoints.first { $0.kind == .start }?.name ?? route.location
        let finish = route.waypoints.last { $0.kind == .finish }?.name ?? start
        var points = [RouteEditPoint(id: "start", kind: .start, coordinate: at(first), lineIndex: 0, name: start.isEmpty ? nil : start)]
        var from = 0
        for stop in route.dynamicResearchStops {
            let index = index(of: stop.routeCoordinate, on: path, from: from)
            from = index
            points.append(.init(id: stop.id, kind: .stop, coordinate: stop.coordinate, lineIndex: index, name: stop.name, category: stop.category))
        }
        points.append(.init(id: "end", kind: .end, coordinate: RouteEditing.isLoop(route) ? at(first) : at(last), lineIndex: path.count - 1, name: finish.isEmpty ? nil : finish))
        return placingNights(of: route, among: points)
    }

    private static func night(_ stage: HikingStage, on path: [GeoPoint]) -> RouteEditPoint {
        let end = path[stage.range.upperBound]
        return RouteEditPoint(id: RouteEditPoint.nightID(stage.id), kind: .night, coordinate: .init(latitude: end.latitude, longitude: end.longitude),
                              lineIndex: stage.range.upperBound, name: stage.town?.name, town: stage.town?.id)
    }

    /// The same points with the nights where the days of the route end now.
    static func placingNights(of route: TrailRoute, among points: [RouteEditPoint]) -> [RouteEditPoint] {
        HikingStage.of(route).dropLast().reduce(points.filter { $0.kind != .night }) { inserting(night($1, on: route.path), into: $0) }
    }

    /// Puts a point where the walk passes it. An end that is already there stays last.
    private static func inserting(_ point: RouteEditPoint, into points: [RouteEditPoint]) -> [RouteEditPoint] {
        var points = points
        let index = points.indices.dropFirst().first { points[$0].lineIndex > point.lineIndex || points[$0].kind == .end } ?? points.count
        points.insert(point, at: index)
        return points
    }

    /// The nearest point of the line, not before `from`. On a way walked twice the first pass counts.
    static func index(of coordinate: DynamicResearchCoordinate, on path: [GeoPoint], from: Int = 0) -> Int {
        var best = from, nearest = Double.infinity
        for index in path.indices.dropFirst(from) {
            let distance = RouteGeometry.meters(coordinate, path[index])
            if distance < nearest - 1 { nearest = distance; best = index }
        }
        return best
    }

    /// A marker dragged somewhere else. A named stop stays behind: its place did not move.
    static func moving(_ id: String, to coordinate: DynamicResearchCoordinate, in points: [RouteEditPoint], isLoop: Bool, path: [GeoPoint] = []) -> RouteEditDraft? {
        guard let index = points.firstIndex(where: { $0.id == id }) else { return nil }
        var draft = RouteEditDraft(points: points)
        switch points[index].kind {
        case .stop:
            let own = RouteEditPoint.own(at: coordinate, lineIndex: points[index].lineIndex)
            draft.points[index] = own
            draft.moved = [own.id]
        case .via:
            draft.points[index].coordinate = coordinate
            draft.moved = [id]
        case .night:
            return movingNight(at: index, to: coordinate, in: points, path: path)
        case .start, .end:
            draft.points[index].coordinate = coordinate
            draft.moved = [id]
            // A loop ends where it starts.
            if isLoop, let first = points.indices.first, let last = points.indices.last {
                draft.points[first].coordinate = coordinate
                draft.points[last].coordinate = coordinate
                draft.moved = [points[first].id, points[last].id]
            }
        }
        return draft
    }

    /// Days closer together than this are no days.
    private static let shortestDayMeters = 1_000.0

    /// A day ends somewhere else, between the nights beside it. On the way itself nothing has to be led there.
    private static func movingNight(at index: Int, to coordinate: DynamicResearchCoordinate, in points: [RouteEditPoint], path: [GeoPoint]) -> RouteEditDraft? {
        let along = HikingStage.distances(on: path)
        guard let last = along.last else { return nil }
        let before = points[..<index].last { $0.kind == .night }.map { along[min($0.lineIndex, along.count - 1)] } ?? 0
        let after = points[(index + 1)...].first { $0.kind == .night }.map { along[min($0.lineIndex, along.count - 1)] } ?? last
        var nearest = -1, meters = Double.infinity
        for position in path.indices where along[position] >= before + shortestDayMeters && along[position] <= after - shortestDayMeters {
            let distance = RouteGeometry.meters(coordinate, path[position])
            if distance < meters { meters = distance; nearest = position }
        }
        guard nearest >= 0 else { return nil }
        var draft = RouteEditDraft(points: points)
        var night = draft.points.remove(at: index)
        night.lineIndex = nearest
        night.name = nil
        night.town = nil
        if meters <= 60 {
            night.coordinate = .init(latitude: path[nearest].latitude, longitude: path[nearest].longitude)
        } else {
            night.coordinate = coordinate
            draft.moved = [night.id]
        }
        draft.points = inserting(night, into: draft.points)
        return draft
    }

    /// A new point between the ones before and after it on the line.
    static func adding(_ point: RouteEditPoint, to points: [RouteEditPoint]) -> RouteEditDraft? {
        guard points.count >= 2, !points.contains(where: { $0.id == point.id }) else { return nil }
        let index = points.indices.dropFirst().first { points[$0].lineIndex >= point.lineIndex } ?? points.count - 1
        var draft = RouteEditDraft(points: points)
        draft.points.insert(point, at: index)
        draft.moved = [point.id]
        return draft
    }

    static func removing(_ id: String, from points: [RouteEditPoint]) -> RouteEditDraft? {
        guard let index = points.firstIndex(where: { $0.id == id }), index > 0, index < points.count - 1 else { return nil }
        var draft = RouteEditDraft(points: points)
        draft.points.remove(at: index)
        draft.openLegs = [index - 1]
        return draft
    }

    /// Another order. The stop that moved is reached on a new way, the gap it leaves is closed.
    static func reordering(from: Int, to: Int, in points: [RouteEditPoint], path: [GeoPoint]) -> RouteEditDraft? {
        let inner = 1..<(points.count - 1)
        guard inner.contains(from), inner.contains(to), from != to, path.indices.contains(points[from].lineIndex) else { return nil }
        var draft = RouteEditDraft(points: points)
        var point = draft.points.remove(at: from)
        draft.points.insert(point, at: to)
        // Led to the spot where the route passed it before, not to a place beside the way.
        let passed = path[point.lineIndex]
        point.coordinate = .init(latitude: passed.latitude, longitude: passed.longitude)
        point.lineIndex = (draft.points[to - 1].lineIndex + draft.points[to + 1].lineIndex) / 2
        draft.points[to] = point
        draft.moved = [point.id]
        let gap = to > from ? from - 1 : from
        draft.openLegs = [gap, to - 1, to]
        return draft
    }
}

// MARK: What changed on the map

enum RouteGeometry {
    nonisolated static func meters(_ a: DynamicResearchCoordinate, _ b: GeoPoint) -> Double {
        let scale = 111_195.0
        let x = (b.longitude - a.longitude).remainder(dividingBy: 360) * cos((a.latitude + b.latitude) / 2 * .pi / 180) * scale
        return hypot(x, (b.latitude - a.latitude) * scale)
    }

    /// Kilometres along the line up to a point of it.
    nonisolated static func kilometers(to index: Int, on path: [GeoPoint]) -> Double {
        zip(path, path.dropFirst()).prefix(max(0, index)).reduce(0) {
            $0 + meters(.init(latitude: $1.0.latitude, longitude: $1.0.longitude), $1.1)
        } / 1_000
    }

    /// The stretches of `path` that run away from `other`. Each keeps one point on the
    /// common way at both ends, so the lines meet.
    nonisolated static func parts(of path: [GeoPoint], awayFrom other: [GeoPoint], tolerance: Double = 28) -> [[GeoPoint]] {
        guard path.count > 1, let first = other.first else { return path.count > 1 ? [path] : [] }
        let scale = 111_195.0, east = scale * cos(first.latitude * .pi / 180)
        struct Cell: Hashable { let x: Int; let y: Int }
        func cell(_ latitude: Double, _ longitude: Double) -> Cell {
            Cell(x: Int(floor((longitude - first.longitude) * east / tolerance)), y: Int(floor((latitude - first.latitude) * scale / tolerance)))
        }
        var covered: Set<Cell> = []
        for (a, b) in zip(other, other.dropFirst()) {
            let length = hypot((b.longitude - a.longitude) * east, (b.latitude - a.latitude) * scale)
            let steps = max(1, min(4_000, Int(length / (tolerance / 2))))
            for step in 0...steps {
                let share = Double(step) / Double(steps)
                covered.insert(cell(a.latitude + (b.latitude - a.latitude) * share, a.longitude + (b.longitude - a.longitude) * share))
            }
        }
        func isCommon(_ point: GeoPoint) -> Bool {
            let own = cell(point.latitude, point.longitude)
            return (-1...1).contains { x in (-1...1).contains { y in covered.contains(Cell(x: own.x + x, y: own.y + y)) } }
        }
        var parts: [[GeoPoint]] = [], current: [GeoPoint] = []
        for (index, point) in path.enumerated() {
            if isCommon(point) {
                if !current.isEmpty { parts.append(current + [point]); current = [] }
            } else {
                if current.isEmpty, index > 0 { current = [path[index - 1]] }
                current.append(point)
            }
        }
        if current.count > 1 { parts.append(current) }
        return parts
    }
}
