import SwiftUI

/// Photo-first detail hero, with the real route map as the final page.
/// It shares the card's validated metadata and decoded-image caches.
struct RouteDetailPhotoPager: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute
    var photoService: RouteCardStopPhotoService = .shared
    @State private var gallery: [RouteCardGalleryPhoto] = []
    @State private var galleryRoute: TrailRoute?
    @State private var page: Int?
    @State private var selectedSource: RouteCardGalleryPhoto?

    var body: some View {
        RouteCardPhotoPager(route: route, gallery: gallery, page: $page,
            sourceIdentifier: "route.detail.photoSource", onSource: { selectedSource = $0 },
            height: 310, showsComparison: false, interactiveMap: true,
            onMapInteraction: { if gallery.isEmpty { page = 0 } })
            // A nil page means the initial map has not been touched. Mark map
            // interaction so the first incoming image does not interrupt it.
            .simultaneousGesture(DragGesture(minimumDistance: 3).onChanged { _ in
                if gallery.isEmpty { page = 0 }
            })
            .simultaneousGesture(MagnifyGesture().onChanged { _ in
                if gallery.isEmpty { page = 0 }
            })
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

/// Named, validated stop photos only. Nearby images stay in the hero with their
/// explicit nearby caption; they never become a named stop in this strip.
struct RouteStopPhotoStrip: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute
    let photoService: RouteCardStopPhotoService
    @State private var photos: [RouteCardGalleryPhoto] = []
    @State private var photosRoute: TrailRoute?
    @State private var selectedSource: RouteCardGalleryPhoto?

    var body: some View {
        VStack(spacing: 0) {
            if !photos.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: languageController.language == .german ? "Fotos der Stopps" : "Stop photos")
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: 12) {
                            ForEach(photos) { item in
                                Button { selectedSource = item } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Color.clear.overlay { Image(uiImage: item.image).resizable().scaledToFill() }
                                            .frame(height: 150).clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        Text(item.placeName ?? "").font(.headline)
                                        Text("© \(item.photo.author) · \(item.photo.licence)").font(.caption)
                                            .foregroundStyle(theme.inkSecondary)
                                    }
                                    .foregroundStyle(theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(width: dynamicTypeSize.isAccessibilitySize ? 280 : 220, alignment: .leading)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(item.placeName ?? ""). © \(item.photo.author). \(item.photo.licence). " + (languageController.language == .german ? "Fotoquelle öffnen" : "Open photo source"))
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                .wanderfulCard()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("route.stopPhotos")
            }
        }
        .task(id: route) {
            if photosRoute != route {
                photos = []
                photosRoute = route
            }
            let stops = RouteCardPhotoEligibility.stops(on: route)
            await photoService.loadGalleryUpdates(stops: stops, path: route.path,
                                                   includesNearby: false, order: .stopOrder) { loaded in
                guard !Task.isCancelled else { return }
                photos = RouteCardGalleryPhoto.mergingStops(photos, with: loaded, stops: stops)
            }
        }
        .sheet(item: $selectedSource) { item in
            CommonsPhotoSourceView(photo: item.photo, placeName: item.placeName)
                .environment(\.dynamicTypeSize, dynamicTypeSize)
        }
    }
}
