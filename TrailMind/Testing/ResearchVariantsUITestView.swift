#if DEBUG && targetEnvironment(simulator)
import SwiftUI

/// Reads one synthetic response; no planning/provider request and no owner storage.
struct ResearchVariantsUITestView: View {
    private let result: DynamicResearchPlanningResult
    init() {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("TrailMindTests/Fixtures/dynamic-research-variants-offline.json")
        let request = RoutePlanningRequest(routeType: .loop, startQuery: "Offline village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [])
        let webUnavailable = ProcessInfo.processInfo.arguments.contains("--trailmind-ui-web-unavailable")
        result = try! BackendDynamicResearchPlanningClient.validate(Self.fixture(at: url, webUnavailable: webUnavailable), request: request,
            start: Coordinate(latitude: 57.2, longitude: -4.7), end: nil, context: .unspecified,
            now: PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!, requiresWebResearch: webUnavailable)
    }

    private static func fixture(at url: URL, webUnavailable: Bool) throws -> Data {
        let data = try Data(contentsOf: url)
        guard webUnavailable else { return data }
        var response = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var route = response["route"] as! [String: Any]
        route.removeValue(forKey: "webResearch")
        route["webResearchStatus"] = "unavailable"
        route["limitations"] = ["Web sources could not be verified. This route is based on map data and GraphHopper routing."]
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
