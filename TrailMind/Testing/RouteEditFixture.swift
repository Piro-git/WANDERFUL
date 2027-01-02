#if DEBUG && targetEnvironment(simulator)
import Foundation
import SwiftUI

/// Answers route changes without a network, for UI tests and for looking at screens.
/// Never part of a device build.
struct RouteEditFixture: RouteEditServing {
    var delay: Duration = .milliseconds(900)

    func edit(_ route: TrailRoute, points: [RouteEditPoint], change: RouteEditChange, language: AppLanguage) async throws -> RouteEditResult {
        try await Task.sleep(for: delay)
        switch change {
        case .command(.flatter): throw RouteEditKept(refusal: .noBetterWay)
        case .command(.reverse):
            let last = route.path.count - 1
            let turned = points.reversed().map { point in
                RouteEditPoint(id: point.kind == .start ? "end" : point.kind == .end ? "start" : point.id,
                               kind: point.kind == .start ? .end : point.kind == .end ? .start : point.kind,
                               coordinate: point.coordinate, lineIndex: last - point.lineIndex, name: point.name, category: point.category)
            }
            return result(route, path: route.path.reversed(), points: turned)
        case .command(.fewerDays):
            // The tour ends where its last night was.
            guard let night = points.lastIndex(where: { $0.kind == .night }), points[..<night].contains(where: { $0.kind == .night }) else { throw RouteEditKept(refusal: .noFewerDays) }
            let last = points[night]
            return result(route, path: Array(route.path[...last.lineIndex]), points: points[..<night] + [
                RouteEditPoint(id: "end", kind: .end, coordinate: last.coordinate, lineIndex: last.lineIndex, name: last.name)])
        case .command(.shorter), .words: return removingLongest(route, points: points)
        case .command: return result(route, path: detour(route.path, at: route.path.count / 2, through: beside(route.path[route.path.count / 2])), points: points)
        case let .points(draft):
            var path = route.path, moved = draft.points
            for (index, point) in draft.points.enumerated() where draft.moved.contains(point.id) && point.kind != .end {
                path = detour(path, at: point.lineIndex, through: point.coordinate)
                moved[index].lineIndex = min(point.lineIndex, path.count - 1)
            }
            for leg in draft.openLegs { path = cut(path, from: draft.points[leg].lineIndex, to: draft.points[leg + 1].lineIndex) }
            moved[moved.count - 1].lineIndex = path.count - 1
            return result(route, path: path, points: moved.map { point in
                var point = point; point.lineIndex = min(point.lineIndex, path.count - 1); return point
            })
        }
    }

    private func beside(_ point: GeoPoint) -> DynamicResearchCoordinate { .init(latitude: point.latitude + 0.004, longitude: point.longitude + 0.007) }

    private func removingLongest(_ route: TrailRoute, points: [RouteEditPoint]) -> RouteEditResult {
        guard points.count > 2 else { return result(route, path: route.path, points: points) }
        var points = points
        let gone = points.remove(at: 1), end = points[1].lineIndex
        let path = cut(route.path, from: gone.lineIndex * 2 / 3, to: (gone.lineIndex + end) / 2)
        let removed = route.path.count - path.count
        for index in points.indices.dropFirst() { points[index].lineIndex = max(0, min(path.count - 1, points[index].lineIndex - removed)) }
        return result(route, path: path, points: points)
    }

    private func detour(_ path: [GeoPoint], at index: Int, through place: DynamicResearchCoordinate) -> [GeoPoint] {
        let from = max(0, index - 14), to = min(path.count - 1, index + 14), count = to - from
        guard count > 2 else { return path }
        var path = path
        for step in 0...count {
            let share = Double(step) / Double(count), pull = sin(share * .pi)
            let wave = sin(Double(step) * 1.7) * 0.00025
            let base = path[from + step], middle = path[index]
            path[from + step] = GeoPoint(latitude: base.latitude + (place.latitude - middle.latitude) * pull + wave,
                                         longitude: base.longitude + (place.longitude - middle.longitude) * pull - wave, elevationMeters: base.elevationMeters)
        }
        return path
    }

    private func cut(_ path: [GeoPoint], from: Int, to: Int) -> [GeoPoint] {
        guard to - from > 12 else { return path }
        let a = path[from], b = path[to], keep = max(4, (to - from) / 3)
        let bridge = (1..<keep).map { step -> GeoPoint in
            let share = Double(step) / Double(keep), wave = sin(Double(step) * 1.3) * 0.0004
            return GeoPoint(latitude: a.latitude + (b.latitude - a.latitude) * share + wave,
                            longitude: a.longitude + (b.longitude - a.longitude) * share - wave,
                            elevationMeters: a.elevationMeters.flatMap { low in b.elevationMeters.map { low + ($0 - low) * share } })
        }
        return Array(path[...from]) + bridge + Array(path[to...])
    }

    private func result(_ route: TrailRoute, path: [GeoPoint], points: [RouteEditPoint]) -> RouteEditResult {
        let old = RouteGeometry.kilometers(to: route.path.count - 1, on: route.path), new = RouteGeometry.kilometers(to: path.count - 1, on: path)
        let share = old > 0 ? new / old : 1
        let known = Dictionary((route.dynamicResearchStops + route.nearbyHighlights).map { ($0.id, $0) }) { first, _ in first }
        let distance = route.distanceKilometers * share, climb = Int(Double(route.elevationGainMeters) * share), hours = route.durationHours * share
        let ways = route.verifiedCharacteristics
        let provenance = RouteProvenance.routingEngineOutput(
            provider: .openRouteService, strategy: .backend, activity: route.activity, routeType: route.routeType, distanceKilometers: distance,
            elevationGainMeters: climb, elevationLossMeters: climb, durationHours: hours, difficulty: route.difficulty,
            path: path, routeInstructions: [], verifiedCharacteristics: ways)
        var changed = TrailRoute(
            id: route.id, provenance: provenance, title: route.title, location: route.location, activity: route.activity,
            distanceKilometers: distance, elevationGainMeters: climb, elevationLossMeters: climb, durationHours: hours, difficulty: route.difficulty,
            routeType: route.routeType, summary: route.summary, whyItMatches: route.whyItMatches, highlights: route.highlights, waypoints: route.waypoints,
            days: [], safetyNotes: route.safetyNotes, elevationProfile: path.compactMap(\.elevationMeters), path: path,
            planningMetadata: route.planningMetadata, verifiedCharacteristics: ways)
        changed.dynamicRouteOutcome = route.dynamicRouteOutcome
        changed.guideStory = route.guideStory
        changed.nearbyHighlights = route.nearbyHighlights
        changed.plannedStartAt = route.plannedStartAt
        changed.dynamicResearchStops = points.compactMap { $0.kind == .stop ? known[$0.id] : nil }
        if route.hikingDayCount != nil {
            let nights = points.filter { $0.kind == .night }
            changed.hikingDayCount = nights.count + 1
            changed.stageEnds = nights.map(\.lineIndex)
            changed.stageTowns = route.stageTowns.filter { town in nights.contains { $0.town == town.id } }
            changed.stageOptions = route.stageOptions
        }
        return RouteEditResult(route: changed, points: points)
    }
}

/// The editor right after a change, without a tap.
struct EditorReview: View {
    let screen: String
    private var route: TrailRoute? { screen.contains("trip") ? ReviewRoutes.oneWay(days: 3) : ReviewRoutes.routes.first }
    @Environment(AppLanguageController.self) private var languageController

    var body: some View {
        if let route {
            RouteEditorView(route: route, client: RouteEditFixture(delay: screen == "editor-working" ? .seconds(600) : .milliseconds(50)),
                            language: languageController.language, firstCommand: command, firstSelection: screen == "editor-trip-night" ? "night-1" : nil) { _ in } onClose: {}
        }
    }

    private var command: RouteEditCommand? {
        switch screen {
        case "editor-changed": .shorter
        case "editor-refused": .flatter
        case "editor-working": .woods
        default: nil
        }
    }
}
#endif
