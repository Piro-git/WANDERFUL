#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import UIKit

/// Synthetic, offline-only evidence for exercising the actual Saved tab.
@MainActor
enum SavedRoutePhotoUITestFixture {
    static let argument = "--trailmind-ui-saved-photo"

    static func route(from base: TrailRoute) -> TrailRoute {
        var route = base
        let source = URL(string: "https://www.openstreetmap.org/node/987001")!
        route.dynamicResearchStops = [DynamicResearchStop(id: "osm:node:987001",
            name: "Synthetic saved stop", category: "peak", wikidataId: nil,
            commonsFile: "Synthetic_saved_fixture.png",
            coordinate: .init(latitude: base.path[0].latitude, longitude: base.path[0].longitude),
            source: .init(provider: "openstreetmap", url: source, license: "ODbL-1.0",
                attribution: "© OpenStreetMap contributors", version: 1,
                updatedAt: "2026-09-29T00:00:00Z", retrievedAt: "2026-09-29T00:00:00Z",
                snapshotAt: "2026-09-29T00:00:00Z"),
            photo: .init(url: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/Synthetic_saved_fixture.png/480px-Synthetic_saved_fixture.png")!,
                sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Synthetic_saved_fixture.png")!,
                license: "CC BY 4.0", licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0/")!,
                credit: "Synthetic fixture author", placeSourceURL: source))]
        return route
    }

    static func seed(_ route: TrailRoute) async {
        guard ProcessInfo.processInfo.arguments.contains(argument),
              !ProcessInfo.processInfo.arguments.contains("--trailmind-ui-saved-photo-reopen"),
              let stop = route.dynamicResearchStops.first,
              let photo = CommonsRoutePhotoGalleryModel.storedPhoto(for: stop) else { return }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 480, height: 320)).image { context in
            UIColor.systemTeal.setFill(); context.cgContext.fill(CGRect(x: 0, y: 0, width: 480, height: 320))
            ("SYNTHETIC OFFLINE" as NSString).draw(at: CGPoint(x: 20, y: 120),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 32), .foregroundColor: UIColor.white])
        }
        let cache = SavedRoutePhotoCache.shared
        await cache.activate(routeID: route.id)
        guard let request = await cache.beginRequest(routeID: route.id) else { return }
        await cache.store([RouteCardGalleryPhoto(placeName: stop.name, photo: photo, image: image)],
                          for: route, request: request)
    }
}
#endif
