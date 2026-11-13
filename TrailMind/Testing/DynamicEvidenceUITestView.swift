#if DEBUG && targetEnvironment(simulator)
import SwiftUI

/// Synthetic data only. Reachable only through the existing explicit simulator test launch.
struct DynamicEvidenceUITestView: View {
    @Environment(TrailTheme.self) private var theme
    private let route: TrailRoute = {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("TrailMindTests/Fixtures/dynamic-evidence-revised-offline.json")
        let request = RoutePlanningRequest(routeType: .loop, startQuery: "Offline village", endQuery: nil,
            activityType: .hiking, graphHopperProfile: "foot", targetDistanceKm: 6,
            targetDurationMinutes: nil, difficulty: .moderate, desiredFeatures: [])
        let fixtureDate = ISO8601DateFormatter().date(from: "2026-09-07T01:00:00Z")!
        var route = try! BackendDynamicResearchPlanningClient.validate(Data(contentsOf: file), request: request,
            start: Coordinate(latitude: 57.2, longitude: -4.7), end: nil, context: .unspecified, now: fixtureDate).suggestion.route
        if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-evidence-source-only"), let web = route.dynamicWebResearch {
            // Preserve route geometry/IDs while exercising documented optional metadata.
            let blocks = web.blocks.map { block in
                DynamicWebResearch.Block(text: block.text, citations: block.citations.map {
                    .init(url: $0.url, title: $0.title, scope: .source)
                })
            }
            let claims = web.routeEvidence?.claims.map {
                DynamicRouteEvidence.Claim(id: $0.id, blockIndex: $0.blockIndex, citationIndex: $0.citationIndex,
                    placeId: nil, relationship: "unconfirmed")
            } ?? []
            let mapping = web.routeEvidence.map {
                DynamicRouteEvidence(schemaVersion: $0.schemaVersion, routeId: $0.routeId, places: $0.places, claims: claims)
            }
            route.dynamicWebResearch = DynamicWebResearch(provider: web.provider, retrievedAt: web.retrievedAt,
                blocks: blocks, searchSuggestions: [], retrievedSourceURLs: web.retrievedSourceURLs,
                observedSearchQueries: nil, observedSearchCalls: 1, routeEvidence: mapping)
        }
        if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-evidence-missing") {
            route.dynamicWebResearch = nil
        } else if !ProcessInfo.processInfo.arguments.contains("--trailmind-ui-evidence-expired"), let web = route.dynamicWebResearch {
            route.dynamicWebResearch = DynamicWebResearch(provider: web.provider,
                retrievedAt: ISO8601DateFormatter().string(from: .now), blocks: web.blocks,
                searchSuggestions: web.searchSuggestions, retrievedSourceURLs: web.retrievedSourceURLs,
                observedSearchQueries: web.observedSearchQueries, observedSearchCalls: web.observedSearchCalls, routeEvidence: web.routeEvidence)
        }
        if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-preparation-persistence") {
            // Dedicated synthetic identity; exercise the real store without touching saved routes.
            return TrailRoute(id: UUID(uuidString: "E8AC8640-04F5-4D99-A646-85EFB2880917")!,
                provenance: route.provenance, title: route.title, location: route.location,
                activity: route.activity, distanceKilometers: route.distanceKilometers,
                elevationGainMeters: route.elevationGainMeters, durationHours: route.durationHours,
                difficulty: route.difficulty, routeType: route.routeType, summary: route.summary,
                whyItMatches: route.whyItMatches, highlights: route.highlights, waypoints: route.waypoints,
                days: route.days, safetyNotes: route.safetyNotes, elevationProfile: route.elevationProfile,
                path: route.path)
        }
        return route
    }()

    /// Synthetic late start with rain and wind, so the route highlights can be reviewed.
    private static var preparationContext: PreparationRouteContext? {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--trailmind-ui-preparation-no-start") { return PreparationRouteContext() }
        guard arguments.contains("--trailmind-ui-preparation-context") else { return nil }
        let start = Date.now.addingTimeInterval(3_600)
        return PreparationRouteContext(
            plannedStart: start, dark: start.addingTimeInterval(1_800), timeZone: .current,
            weather: .init(minimumC: 2, maximumC: 8, maximumWindKmh: 35, maximumPrecipitationMmPerHour: 0.6,
                           rainFromKm: 4, checkedAt: .now))
    }

    /// Synthetic wish check covering every row state for layout verification.
    private static let syntheticWishCoverage = RouteWishCoverage(schemaVersion: 1, language: "de", items: [
        .init(id: "kind:waterfall", type: .kind, wish: "waterfall", status: .onRoute, reason: nil,
              place: .init(id: "osm:node:1", name: "Offline source fixture 1", category: "waterfall", role: .stop, alongRouteMeters: 3_160, distanceFromRouteMeters: 0)),
        .init(id: "kind:viewpoint", type: .kind, wish: "viewpoint", status: .onRoute, reason: nil,
              place: .init(id: "osm:node:9", name: "Synthetic passed viewpoint", category: "viewpoint", role: .passed, alongRouteMeters: 5_400, distanceFromRouteMeters: 70)),
        .init(id: "kind:food", type: .kind, wish: "food", status: .notFound, reason: .notMappedInSearchArea, place: nil),
        .init(id: "kind:castle", type: .kind, wish: "castle", status: .notOnRoute, reason: .outsideDistance,
              place: .init(id: "osm:node:8", name: "Synthetic ruin", category: "castle", role: .candidate, alongRouteMeters: nil, distanceFromRouteMeters: 4_200)),
        .init(id: "place:0", type: .place, wish: "Synthetic summit", status: .notFound, reason: .ambiguousMatch, place: nil),
        .init(id: "trail:0", type: .trail, wish: "Synthetic Trail Way", status: .notChecked, reason: .trailNotChecked, place: nil)])

    /// Synthetic guide story covering every section kind for layout verification.
    private static let syntheticGuideStory = RouteGuideStory(schemaVersion: 1, language: "de", narratedBy: "application", sections: [
        .init(kind: .start, placeId: nil, text: "Du startest in Synthetic Start auf 242 m. Bis zum ersten Stopp sind es 4,4 km mit 285 m bergauf, vor allem über Synthetic Way."),
        .init(kind: .stop, placeId: "osm:node:1", text: "Bei km 4,4 erreichst du den Wasserfall Offline source fixture 1 auf 519 m. Wikidata beschreibt den Ort als „Synthetic description“."),
        .init(kind: .stop, placeId: "osm:node:2", text: "Weiter geht es 4,0 km mit 137 m bergauf und 155 m bergab. Bei km 8,4 erreichst du den Aussichtspunkt Offline source fixture 2 auf 501 m."),
        .init(kind: .finish, placeId: nil, text: "Nach 15,3 km und insgesamt 1.064 m bergauf erreichst du dein Ziel Synthetic Summit auf 1.141 m. GraphHopper rechnet mit etwa 5 Std. 5 Min. reiner Gehzeit, ohne Pausen."),
        .init(kind: .open, placeId: nil, text: "Mit Kartendaten nicht prüfbar: viele Highlights."),
        .init(kind: .hints, placeId: nil, text: "Kartierte Orte sind keine Garantie für Aussicht, Zugang oder Sicherheit; prüfe vor dem Start Wetter und Wegzustand.")],
        providers: ["graphhopper", "openstreetmap", "wikidata"])

    private var stayEvidence: RouteStays? {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("TrailMindTests/Fixtures/route-stays-offline.json")
        guard let data = try? Data(contentsOf: file),
              let fixture = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              var evidence = fixture["evidence"] as? [String: Any] else { return nil }
        for state in ["empty", "unavailable"] where ProcessInfo.processInfo.arguments.contains("--trailmind-ui-stays-" + state) {
            evidence["state"] = state
            evidence["candidates"] = []
        }
        if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-stays-stale") {
            evidence["checkedAt"] = "2020-01-01T00:00:00Z"
            if var candidates = evidence["candidates"] as? [[String: Any]] {
                for index in candidates.indices {
                    if var source = candidates[index]["source"] as? [String: Any] {
                        source["snapshotAt"] = "2020-01-01T00:00:00Z"
                        source["retrievedAt"] = "2020-01-01T00:00:00Z"
                        source["updatedAt"] = "2019-01-01T00:00:00Z"
                        candidates[index]["source"] = source
                    }
                }
                evidence["candidates"] = candidates
            }
        }
        guard let encoded = try? JSONSerialization.data(withJSONObject: evidence) else { return nil }
        return try? JSONDecoder().decode(RouteStays.self, from: encoded)
    }

    var body: some View {
        if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-understanding") {
            IntentUnderstandingPreview()
        } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-card-photo") {
            RouteCardPhotoUITestView(route: route)
        } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-photo-source") {
            // Source sheet only: no image or metadata request, no real place/photo claim.
            CommonsPhotoSourceView(photo: CommonsRoutePhoto(stopID: "synthetic-ui-credit", wikidataID: nil,
                imageURL: URL(string: "https://fixture.invalid/photo.jpg")!,
                sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Synthetic_UI_fixture.jpg")!,
                licence: "CC BY-SA 4.0", licenceURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!,
                author: String(repeating: "Synthetic attribution for layout verification. ", count: 8) + "Credit ends here.",
                retrievedAt: .distantPast))
        } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-terrain") {
            RouteTerrainPreviewView(route: route)
        } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-preparation") {
            HikePreparationView(route: route, context: Self.preparationContext)
        } else {
            NavigationStack {
                ScrollView {
                    if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-guide") {
                        RouteGuideStoryView(story: Self.syntheticGuideStory,
                            copy: RouteLocalizedCopy(route: route, language: ProcessInfo.processInfo.arguments.contains("--trailmind-ui-guide-de") ? .german : .english))
                            .padding(20)
                    } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-wishes") {
                        RouteWishCoverageView(coverage: Self.syntheticWishCoverage,
                            copy: RouteLocalizedCopy(route: route, language: ProcessInfo.processInfo.arguments.contains("--trailmind-ui-wishes-de") ? .german : .english))
                            .padding(20)
                    } else if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-stays") {
                        RouteStaysView(evidence: stayEvidence)
                            .environment(\.locale, Locale(identifier: ProcessInfo.processInfo.arguments.contains("--trailmind-ui-stays-de") ? "de_DE" : "en_US"))
                            .padding(20)
                    } else {
                        DynamicRouteEvidenceView(stops: route.dynamicResearchStops,
                            explanation: nil, research: route.dynamicWebResearch)
                            .padding(20)
                    }
                }
                .background(theme.mint)
                .navigationTitle("Offline evidence check")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
/// Synthetic restatement for layout checks of the planning and results presentations.
private struct IntentUnderstandingPreview: View {
    @Environment(TrailTheme.self) private var theme
    private let understanding = IntentUnderstanding(
        summary: "Rundwanderung ab Ilsenburg über die Ilsefälle zum Brocken, höchstens 20 km, mit Hund und Einkehr.",
        mustVisitPlaces: ["Ilsefälle", "Brocken"], companions: [.dog, .children],
        wishes: ["Einkehr", "Badestelle"], maximumDistanceKm: 20)

    var body: some View {
        VStack(spacing: 40) {
            IntentUnderstandingView(understanding: understanding)
                .padding(.horizontal, 30)
            VStack(alignment: .leading, spacing: 10) {
                Text("3 routes to compare").font(.trailTitle)
                Text("Built around “Rundtour von Ilsenburg …”").font(.body).foregroundStyle(theme.secondaryText)
                IntentUnderstandingView(understanding: understanding, style: .results)
            }
            .padding(TrailSpacing.page)
        }
        .frame(maxHeight: .infinity)
        .background(TrailBackground())
    }
}
#endif
