#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import UIKit

/// Explicit offline UI fixture. The image is a labeled test pattern, never a place photograph.
struct RouteCardPhotoUITestView: View {
    private let suggestion: RouteSuggestion
    private let service: RouteCardStopPhotoService
    @State private var transportStatus = "waiting"
    @State private var showContentionCard = false
    @State private var contentionWaiters = 0

    init(route: TrailRoute) {
        let args = ProcessInfo.processInfo.arguments
        // Manual preview only: the synthetic route drawn along the Ilse valley (Harz), with live Commons photos.
        if args.contains("--card-photo-live") {
            let valley = [(51.8668, 10.6795), (51.8610, 10.6752), (51.8545, 10.6712), (51.8478, 10.6688),
                          (51.8415, 10.6668), (51.8352, 10.6648)].map { GeoPoint(latitude: $0.0, longitude: $0.1) }
            let preview = TrailRoute(id: route.id, provenance: route.provenance, title: route.title, location: route.location,
                activity: route.activity, distanceKilometers: route.distanceKilometers,
                elevationGainMeters: route.elevationGainMeters, durationHours: route.durationHours,
                difficulty: route.difficulty, routeType: route.routeType, summary: route.summary,
                whyItMatches: route.whyItMatches, highlights: route.highlights, waypoints: route.waypoints,
                days: route.days, safetyNotes: route.safetyNotes, elevationProfile: route.elevationProfile,
                path: valley)
            suggestion = RouteSuggestion(route: preview, explanation: "Closest Match")
            service = .shared
            return
        }
        var route = route
        if args.contains("--card-photo-map-stops") {
            let loop = !args.contains("--card-photo-point-to-point")
            let path = [(51.8668,10.6795),(51.858,10.675),(51.85,10.69),(51.86,10.70)]
                .map { GeoPoint(latitude: $0.0, longitude: $0.1) }
            let originalStops = route.dynamicResearchStops
            route = TrailRoute(id: route.id, provenance: route.provenance, title: "Synthetic stop map fixture", location: route.location,
                activity: route.activity, distanceKilometers: route.distanceKilometers, elevationGainMeters: route.elevationGainMeters,
                durationHours: route.durationHours, difficulty: route.difficulty, routeType: args.contains("--card-photo-stages") ? .multiDay : (loop ? .loop : .pointToPoint),
                summary: route.summary, whyItMatches: route.whyItMatches, highlights: [], waypoints: [], days: [], safetyNotes: [],
                elevationProfile: [], path: loop ? path + [path[0]] : path)
            route.dynamicResearchStops = originalStops
            if args.contains("--card-photo-stages") {
                route.hikingDayCount = 2
                route.stageTowns = [StageTown(day: 1, id: "osm:node:987010", name: "Testdorf", kind: .place,
                    coordinate: .init(latitude: 51.8515, longitude: 10.6915), lodgings: 21, offsetMeters: 190)]
                route.mappedTrailLines = [MappedTrailLine(id: "123.0", version: 1,
                    snapshotAt: ISO8601DateFormatter().string(from: .now),
                    points: [[10.6795,51.8668],[10.68,51.86],[10.675,51.858]])]
            }
        }
        let original = route.dynamicResearchStops[0]
        let point = route.path[args.contains("--card-photo-map-stops") ? 1 : 0]
        let name = "Synthetic stop · offline image fixture"
        route.dynamicWebResearch = nil
        route.dynamicResearchStops = [DynamicResearchStop(id: original.id, name: name,
            category: original.category, wikidataId: nil, commonsFile: "Synthetic_UI_fixture.png",
            coordinate: .init(latitude: point.latitude, longitude: point.longitude), source: original.source,
            photo: .init(url: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/Synthetic_UI_fixture.png/480px-Synthetic_UI_fixture.png")!,
                sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Synthetic_UI_fixture.png")!,
                license: "CC BY 4.0", licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0/")!,
                credit: args.contains("--card-photo-invalid") ? "" : "Synthetic fixture author — no real photograph",
                placeSourceURL: original.source.url))]
        if args.contains("--card-photo-map-stops") {
            let first = route.dynamicResearchStops[0]
            func fixture(id: String, name: String, coordinate: DynamicResearchCoordinate) -> DynamicResearchStop {
                DynamicResearchStop(id: id, name: name, category: "named_place", wikidataId: nil,
                    coordinate: coordinate,
                    source: .init(provider: "openstreetmap", url: URL(string: "https://www.openstreetmap.org/node/" + id.split(separator: ":").last!)!,
                        license: "ODbL-1.0", attribution: "© OpenStreetMap contributors", version: 1,
                        updatedAt: "2026-11-10T00:00:00Z", retrievedAt: "2026-11-10T00:00:00Z", snapshotAt: "2026-11-10T00:00:00Z"), photo: nil)
            }
            route.dynamicResearchStops = [first,
                fixture(id: "osm:node:987002", name: "Synthetic stop · no coordinate", coordinate: .init(latitude: 91, longitude: 0)),
                fixture(id: "osm:node:987003", name: "Synthetic stop · no photo", coordinate: .init(latitude: route.path[2].latitude, longitude: route.path[2].longitude))]
        }
        if args.contains("--card-photo-none") { route.dynamicResearchStops = [] }
        suggestion = RouteSuggestion(route: route, explanation: "Closest Match")
        CardPhotoFixtureProtocol.imageData = UIGraphicsImageRenderer(size: CGSize(width: 480, height: 320)).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 480, height: 320))
            UIColor.systemYellow.setFill()
            context.fill(CGRect(x: 0, y: 180, width: 480, height: 140))
            ("SYNTHETIC\nUI FIXTURE" as NSString).draw(in: CGRect(x: 30, y: 75, width: 420, height: 170),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 40), .foregroundColor: UIColor.black])
        }
        URLProtocol.registerClass(CardPhotoFixtureProtocol.self)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CardPhotoFixtureProtocol.self]
        if args.contains("--card-photo-gated") || args.contains("--card-photo-contention") {
            configuration.timeoutIntervalForRequest = 60
            configuration.timeoutIntervalForResource = 60
        }
        service = RouteCardStopPhotoService(nearbySearch: nil, session: URLSession(configuration: configuration))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if !ProcessInfo.processInfo.arguments.contains("--card-photo-contention") || showContentionCard {
                    PhotoFixtureCard(suggestion: suggestion, photoService: service)
                        .padding(20)
                }
            }
            .navigationTitle("Offline card fixture")
        }
        .overlay(alignment: .bottom) {
            if ProcessInfo.processInfo.arguments.contains("--card-photo-gated") || ProcessInfo.processInfo.arguments.contains("--card-photo-contention") {
                HStack {
                    Text(transportStatus + " waiters=\(contentionWaiters)").accessibilityIdentifier("fixture.transport")
                    Button("Release fixture image") { CardPhotoFixtureProtocol.release() }
                        .accessibilityIdentifier("fixture.release")
                }.padding(8).background(.white)
            }
        }
        .task {
            let args = ProcessInfo.processInfo.arguments
            guard args.contains("--card-photo-gated") || args.contains("--card-photo-contention") else { return }
            if args.contains("--card-photo-contention") {
                let stop = suggestion.route.dynamicResearchStops[0]
                let blocker = DynamicResearchStop(id: stop.id, name: stop.name, category: stop.category,
                    wikidataId: nil, commonsFile: "Blocking_UI_fixture.png", coordinate: stop.coordinate, source: stop.source,
                    photo: .init(url: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/Blocking_UI_fixture.png/480px-Blocking_UI_fixture.png")!,
                        sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Blocking_UI_fixture.png")!,
                        license: "CC BY 4.0", licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0/")!,
                        credit: "Synthetic fixture author", placeSourceURL: stop.source.url))
                for _ in 0..<4 {
                    Task { await service.loadGallery(stops: [blocker], path: [], includesNearby: false) }
                }
                // A bounded wait for the actual shared-request waiters, not a timing guess.
                let deadline = Date().addingTimeInterval(10)
                while !Task.isCancelled && Date() < deadline {
                    contentionWaiters = await service.fixtureImageWaiterCount(for: blocker.photo!.url)
                    if contentionWaiters == 4 { break }
                    try? await Task.sleep(for: .milliseconds(50))
                }
                showContentionCard = true
            }
            while !Task.isCancelled {
                transportStatus = CardPhotoFixtureProtocol.status()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
}

/// The photos of a route as the app shows them, above a button that opens it.
private struct PhotoFixtureCard: View {
    let suggestion: RouteSuggestion
    let photoService: RouteCardStopPhotoService
    @State private var photos: [RouteCardGalleryPhoto] = []
    @Environment(AppLanguageController.self) private var languageController

    var body: some View {
        VStack(spacing: 12) {
            RoutePhotos(route: suggestion.route, photos: photos)
            NavigationLink { RouteDetailView(route: suggestion.route, researchPresentation: nil, photoService: photoService) } label: {
                RouteCardSummary(route: suggestion.route).accessibilityElement(children: .ignore).accessibilityLabel(label)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("route.open." + suggestion.route.id.uuidString)
        }
        .task {
            await photoService.loadGalleryUpdates(stops: RouteCardPhotoEligibility.stops(on: suggestion.route), path: suggestion.route.path) { photos = $0 }
        }
    }

    private var label: String {
        let language = languageController.language
        let summary = RouteComparisonAccessibilitySummary(route: suggestion.route, comparisonLabel: suggestion.explanation,
                                                          researchPresentation: nil, language: language).label
        guard let stop = photos.lazy.compactMap(\.placeName).first else { return summary }
        return summary + (language == .german ? ". Foto eines Routenstopps: " : ". Photo of a route stop: ") + stop
    }
}

private nonisolated final class CardPhotoFixtureProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var pending: [CardPhotoFixtureProtocol] = []
    nonisolated(unsafe) private static var requests = 0
    nonisolated(unsafe) private static var responses = 0
    nonisolated(unsafe) private static var released = false

    static func status() -> String {
        lock.lock(); defer { lock.unlock() }
        return "requests=\(requests) pending=\(pending.count) responses=\(responses) mime=image/png"
    }
    static func release() {
        lock.lock(); released = true
        let work = pending; pending.removeAll(); lock.unlock()
        DispatchQueue.global().async {
            for item in work { item.respond() }
        }
    }
    private func respond() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Type": "image/png"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.imageData)
        client?.urlProtocolDidFinishLoading(self)
        Self.lock.lock(); Self.responses += 1; Self.lock.unlock()
    }
    nonisolated(unsafe) static var imageData = Data()
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "upload.wikimedia.org" &&
            (request.url?.lastPathComponent.contains("Synthetic_UI_fixture.png") == true ||
             request.url?.lastPathComponent.contains("Blocking_UI_fixture.png") == true)
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--card-photo-gated") || args.contains("--card-photo-contention") {
            let fast = args.contains("--card-photo-contention") && request.url?.path.contains("Synthetic_UI_fixture.png") == true
            Self.lock.lock(); Self.requests += 1
            let shouldRespond = Self.released || fast
            if !shouldRespond { Self.pending.append(self) }
            Self.lock.unlock()
            if shouldRespond { respond() }
            return
        }
        // Intentionally pending until cancellation; exercises navigation during a slow request.
        if args.contains("--card-photo-slow") { return }
        if args.contains("--card-photo-offline") {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let body = args.contains("--card-photo-corrupt") ? Data("not an image".utf8) : Self.imageData
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Type": "image/png"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {
        Self.lock.lock(); Self.pending.removeAll { $0 === self }; Self.lock.unlock()
    }
}
#endif
