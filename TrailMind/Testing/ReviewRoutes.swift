#if DEBUG && targetEnvironment(simulator)
import Foundation

/// Example tours for looking at screens in the simulator. Never part of a device build.
enum ReviewRoutes {
    private struct File: Decodable {
        struct Stop: Decodable { let name: String; let category: String; let at: [Double] }
        struct Route: Decodable {
            let id: String; let distance: Double; let climb: Int; let hours: Double; let forest: Int; let water: Int
            let points: [[Double]]; let stops: [Stop]
        }
        let routes: [Route]
    }

    static let suggestions: [RouteSuggestion] = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("TrailMindTests/Fixtures/review-routes.json")
        guard let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.routes.enumerated().map { index, item in
            RouteSuggestion(id: UUID(uuidString: "77777777-7777-4777-8777-77777777770\(index)")!, route: route(item, index: index), explanation: "")
        }
    }()

    static var routes: [TrailRoute] { suggestions.map(\.route) }

    /// An example from one place to another, over one or several days. With a detour it leaves
    /// the first example in the middle and comes back to it.
    static func oneWay(days: Int = 1, detour: Bool = false) -> TrailRoute? {
        guard let loop = routes.first, let first = loop.path.first else { return nil }
        var path = Array(loop.path.prefix(loop.path.count * 4 / 5))
        if detour {
            let from = path.count * 3 / 10, to = path.count * 6 / 10
            for index in from...to {
                let pull = sin(Double(index - from) / Double(to - from) * .pi) * 0.014, point = path[index]
                path[index] = GeoPoint(latitude: point.latitude + pull, longitude: point.longitude + pull * 0.6, elevationMeters: point.elevationMeters)
            }
        }
        guard let last = path.last else { return nil }
        let distance = loop.distanceKilometers * (detour ? 1.04 : 0.8), type: TrailRouteType = days > 1 ? .multiDay : .pointToPoint
        let provenance = RouteProvenance.routingEngineOutput(
            provider: .openRouteService, strategy: .backend, activity: .hiking, routeType: type, distanceKilometers: distance,
            elevationGainMeters: loop.elevationGainMeters, elevationLossMeters: loop.elevationLossMeters, durationHours: loop.durationHours,
            difficulty: loop.difficulty, path: path, routeInstructions: [], verifiedCharacteristics: nil)
        func place(_ name: String, _ kilometers: Double, _ kind: WaypointKind, _ point: GeoPoint) -> Waypoint {
            Waypoint(name: name, detail: "", distanceKilometers: kilometers, kind: kind, coordinate: point)
        }
        var route = TrailRoute(
            id: UUID(uuidString: "88888888-8888-4888-8888-8888888888\(detour ? 7 : 9)\(days % 10)")!, provenance: provenance, title: "Wehlen – Schmilka", location: "Wehlen",
            activity: .hiking, distanceKilometers: distance, elevationGainMeters: loop.elevationGainMeters, elevationLossMeters: loop.elevationLossMeters,
            durationHours: loop.durationHours, difficulty: loop.difficulty, routeType: type, summary: "Example", whyItMatches: "Example",
            highlights: [], waypoints: [place("Wehlen", 0, .start, first), place("Schmilka", distance, .finish, last)], days: [], safetyNotes: [],
            elevationProfile: path.compactMap(\.elevationMeters), path: path)
        guard days > 1 else { return route }
        route.hikingDayCount = days
        let names = ["Rathen", "Hohnstein", "Bad Schandau", "Königstein"]
        let along = HikingStage.distances(on: path), others = ["Altendorf", "Porschdorf"]
        func town(_ day: Int, _ name: String, id: Int, at index: Int, lodgings: Int) -> StageTown {
            let point = path[index]
            let kinds: [(String, StageStay.Kind)] = [("Example guest house", .guestHouse), ("Example hostel", .hostel), ("Example campsite", .campsite)]
            let stays = kinds.prefix(lodgings).enumerated().map { number, item in
                StageStay(id: "osm:node:\(id * 10 + number)", name: item.0, kind: item.1,
                          coordinate: .init(latitude: point.latitude + 0.001, longitude: point.longitude),
                          website: number == 0 ? URL(string: "https://example.org") : nil, phone: number == 0 ? "+49 30 000000" : nil, meters: 110 + number * 260)
            }
            return StageTown(day: day, id: "osm:node:\(id)", name: name, kind: .place, coordinate: .init(latitude: point.latitude, longitude: point.longitude),
                             lodgings: lodgings, offsetMeters: 60, alongMeters: Int(along[index]), stays: stays)
        }
        for day in 1..<days {
            let even = path.count * day / days, step = path.count / (days * 4)
            route.stageTowns.append(town(day, names[(day - 1) % names.count], id: 987_500 + day, at: even, lodgings: 3))
            route.stageOptions.append(town(day, others[0], id: 987_600 + day * 10, at: even - step, lodgings: 0))
            route.stageOptions.append(town(day, others[1], id: 987_601 + day * 10, at: even + step, lodgings: 1))
        }
        return route
    }

    /// Days nobody has looked up yet, as in plans from before.
    static var unsearchedTrip: TrailRoute? {
        var trip = oneWay(days: 3)
        trip?.stageTowns = []
        trip?.stageOptions = []
        return trip
    }

    private static func route(_ item: File.Route, index: Int) -> TrailRoute {
        let path = item.points.map { GeoPoint(latitude: $0[1], longitude: $0[0], elevationMeters: $0[2]) }
        let meters = item.distance * 1_000
        func share(_ value: String, _ ratio: Double) -> VerifiedRouteCharacteristicValue { .init(value: value, distanceMeters: ratio * meters) }
        let ways = VerifiedRouteCharacteristics(
            routeDistanceMeters: meters,
            surfaceBreakdown: [share("ground", 0.52), share("gravel", 0.3), share("asphalt", 0.12)],
            roadClassBreakdown: [share("path", 0.58), share("track", 0.3), share("residential", 0.08)],
            hikeRatingBreakdown: [share("1", 0.6), share("2", 0.2)],
            surfaceCoverageMeters: 0.94 * meters, roadClassCoverageMeters: 0.96 * meters, hikeRatingCoverageMeters: 0.8 * meters)
        let difficulty = RouteDifficulty.estimated(distanceKilometers: item.distance, elevationGainMeters: item.climb)
        let provenance = RouteProvenance.routingEngineOutput(
            provider: .openRouteService, strategy: .backend, activity: .hiking, routeType: .loop, distanceKilometers: item.distance,
            elevationGainMeters: item.climb, elevationLossMeters: item.climb, durationHours: item.hours, difficulty: difficulty,
            path: path, routeInstructions: [], verifiedCharacteristics: ways)
        var route = TrailRoute(
            id: UUID(uuidString: "88888888-8888-4888-8888-88888888880\(index)")!, provenance: provenance, title: "Ilsenburg", location: "Ilsenburg",
            activity: .hiking, distanceKilometers: item.distance, elevationGainMeters: item.climb, elevationLossMeters: item.climb,
            durationHours: item.hours, difficulty: difficulty, routeType: .loop, summary: "Example", whyItMatches: "Example",
            highlights: [], waypoints: [], days: [], safetyNotes: [], elevationProfile: path.compactMap(\.elevationMeters), path: path,
            planningMetadata: RoutePlanningMetadata(routeType: .loop, activityType: .hiking, targetDistanceKm: 15, targetDurationMinutes: nil,
                                                    difficulty: nil, desiredFeatures: [.water, .viewpoint], avoidFeatures: [], seed: nil,
                                                    variantLabel: nil, loopSearchOutcome: nil, routeShapingSummary: nil),
            verifiedCharacteristics: ways)
        route.dynamicRouteOutcome = DynamicRouteOutcome(isPartial: false, hasUnresolvedWishes: false)
        route.guideStory = RouteGuideStory(schemaVersion: 1, language: "de", narratedBy: "application", sections: [], providers: [],
                                           forestPercent: item.forest, waterPercent: item.water)
        route.dynamicResearchStops = item.stops.enumerated().map { number, stop in
            let id = 987_100 + index * 10 + number
            return DynamicResearchStop(
                id: "osm:node:\(id)", name: stop.name, category: stop.category, wikidataId: nil,
                coordinate: .init(latitude: stop.at[1], longitude: stop.at[0]),
                source: .init(provider: "openstreetmap", url: URL(string: "https://www.openstreetmap.org/node/\(id)")!, license: "ODbL-1.0",
                              attribution: "© OpenStreetMap contributors", version: 1, updatedAt: "2026-11-10T00:00:00Z",
                              retrievedAt: "2026-11-10T00:00:00Z", snapshotAt: "2026-11-10T00:00:00Z"),
                photo: nil)
        }
        route.nearbyHighlights = nearby(route.path, index: index)
        return route
    }

    private static func nearby(_ path: [GeoPoint], index: Int) -> [DynamicResearchStop] {
        [("Example rock", "rock", 0.32), ("Example spring", "spring", 0.72)].enumerated().map { number, item in
            let point = path[Int(Double(path.count - 1) * item.2)], id = 987_900 + index * 10 + number
            return DynamicResearchStop(
                id: "osm:node:\(id)", name: item.0, category: item.1, wikidataId: nil,
                coordinate: .init(latitude: point.latitude + 0.0012, longitude: point.longitude + 0.0016),
                source: .init(provider: "openstreetmap", url: URL(string: "https://www.openstreetmap.org/node/\(id)")!, license: "ODbL-1.0",
                              attribution: "© OpenStreetMap contributors", version: 1, updatedAt: "2026-11-10T00:00:00Z",
                              retrievedAt: "2026-11-10T00:00:00Z", snapshotAt: "2026-11-10T00:00:00Z"),
                photo: nil)
        }
    }
}
#endif
