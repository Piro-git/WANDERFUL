import SwiftUI

/// Photo-first detail hero, with the real route map as the final page.
/// It shares the card's validated metadata and decoded-image caches.
struct RouteDetailPhotoPager: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute
    var photoService: RouteCardStopPhotoService = .shared
    var height: CGFloat = 310
    var bottomInset: CGFloat = 0
    @State private var gallery: [RouteCardGalleryPhoto] = []
    @State private var galleryRoute: TrailRoute?
    @State private var page: Int?
    @State private var selectedSource: RouteCardGalleryPhoto?

    var body: some View {
        RouteCardPhotoPager(route: route, gallery: gallery, page: $page,
            sourceIdentifier: "route.detail.photoSource", onSource: { selectedSource = $0 },
            height: height, showsComparison: false, interactiveMap: true,
            onMapInteraction: { if gallery.isEmpty { page = 0 } },
            bottomInset: bottomInset, sourceButtonAlignment: bottomInset > 0 ? .bottomTrailing : .topTrailing)
            // A nil page means the initial map has not been touched. Mark map
            // interaction so the first incoming image does not interrupt it.
            // Only needed while the map is the sole page; otherwise these would
            // also claim drags on the photo credit and block page scrolling.
            .simultaneousGesture(DragGesture(minimumDistance: 3).onChanged { _ in
                if gallery.isEmpty { page = 0 }
            }, including: gallery.isEmpty ? .all : .subviews)
            .simultaneousGesture(MagnifyGesture().onChanged { _ in
                if gallery.isEmpty { page = 0 }
            }, including: gallery.isEmpty ? .all : .subviews)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("route.detail.photos")
            .task(id: route) {
                if galleryRoute != route {
                    gallery = []
                    page = nil
                    galleryRoute = route
                }
                await photoService.loadGalleryUpdates(stops: RouteCardPhotoEligibility.stops(on: route), path: route.path) { loaded in
                    guard !Task.isCancelled else { return }
                    let selectedID = page.flatMap { gallery.indices.contains($0) ? gallery[$0].id : nil }
                    let merged = RouteCardGalleryPhoto.mergingVisible(gallery, with: loaded, selectedID: selectedID)
                    page = RouteCardGalleryPhoto.remappedPage(page, from: gallery, to: merged)
                    gallery = merged
                }
            }
            .sheet(item: $selectedSource) { item in
                CommonsPhotoSourceView(photo: item.photo, placeName: item.placeName, isNearRoute: item.placeName == nil)
                    .environment(\.dynamicTypeSize, dynamicTypeSize)
            }
    }
}
