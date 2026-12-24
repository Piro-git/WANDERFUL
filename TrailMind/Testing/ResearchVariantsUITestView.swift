#if DEBUG && targetEnvironment(simulator)
import SwiftUI

/// Reads one synthetic response; no planning/provider request and no owner storage.
struct ResearchVariantsUITestView: View {
    private let result: DynamicResearchPlanningResult
    init() {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("TrailMindTests/Fixtures/dynamic-research-variants-offline.json")
        let multiDay = ProcessInfo.processInfo.arguments.contains("--trailmind-ui-trip-variants")
        let end = multiDay ? Coordinate(latitude: 57.201, longitude: -4.705) : nil
        let request = RoutePlanningRequest(routeType: multiDay ? .multiDay : .loop, startQuery: "Offline village",
            endQuery: multiDay ? "Offline end" : nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [])
        let webUnavailable = ProcessInfo.processInfo.arguments.contains("--trailmind-ui-web-unavailable")
        result = try! BackendDynamicResearchPlanningClient.validate(Self.fixture(at: url, webUnavailable: webUnavailable, end: end), request: request,
            start: Coordinate(latitude: 57.2, longitude: -4.7), end: end, context: .unspecified,
            now: PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!, requiresWebResearch: webUnavailable)
    }

    private static func fixture(at url: URL, webUnavailable: Bool, end: Coordinate?) throws -> Data {
        let data = try Data(contentsOf: url)
        guard webUnavailable || end != nil else { return data }
        var response = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var route = response["route"] as! [String: Any]
        if let end {
            func openPath(_ input: [String: Any]) -> [String: Any] {
                var item = input, path = input["path"] as! [String: Any], points = path["points"] as! [String: Any]
                var coordinates = points["coordinates"] as! [[Double]]
                coordinates[coordinates.count - 1] = [end.longitude, end.latitude]
                points["coordinates"] = coordinates
                path["points"] = points
                item["path"] = path
                if let first = (input["places"] as? [[String: Any]])?.first,
                   var source = first["source"] as? [String: Any] {
                    source["url"] = "https://www.openstreetmap.org/node/9001"
                    item["nearbyHighlights"] = [["id": "osm:node:9001", "name": "Ridge overlook",
                        "source": source, "category": "viewpoint",
                        "coordinate": ["latitude": 57.205, "longitude": -4.69]]] as [[String: Any]]
                }
                return item
            }
            route = openPath(route)
            route["alternatives"] = (route["alternatives"] as! [[String: Any]]).prefix(1).map(openPath)
        }
        if webUnavailable {
            route.removeValue(forKey: "webResearch")
            route["webResearchStatus"] = "unavailable"
            route["limitations"] = ["Web sources could not be verified. This route is based on map data and GraphHopper routing."]
        }
        response["route"] = route
        return try JSONSerialization.data(withJSONObject: response)
    }
    var body: some View {
        NavigationStack {
            RouteSuggestionsView(prompt: "Synthetic offline route alternatives", suggestions: result.suggestions,
                                 notice: nil, onStartOver: {})
        }
    }
}
#endif
