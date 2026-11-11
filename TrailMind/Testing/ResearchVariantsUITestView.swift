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
        result = try! BackendDynamicResearchPlanningClient.validate(Data(contentsOf: url), request: request,
            start: Coordinate(latitude: 57.2, longitude: -4.7), end: nil, context: .unspecified,
            now: PlanningEvidenceDate.parse("2026-09-07T01:00:00Z")!)
    }
    var body: some View {
        NavigationStack {
            RouteSuggestionsView(prompt: "Synthetic offline route alternatives", suggestions: result.suggestions,
                                 notice: nil, onStartOver: {})
        }
    }
}
#endif
