import SwiftUI

/// Photo-first detail hero, with the real route map as the final page.
/// It shares the card's validated metadata and decoded-image caches.
struct RouteDetailPhotoPager: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute
    var photoService: RouteCardStopPhotoService = .shared
    @State private var gallery: [RouteCardGalleryPhoto] = []
    @State private var page: Int?
    @State private var selectedSource: RouteCardGalleryPhoto?

    var body: some View {
        RouteCardPhotoPager(route: route, gallery: gallery, page: $page,
            sourceIdentifier: "route.detail.photoSource", onSource: { selectedSource = $0 },
            height: 310, showsComparison: false, interactiveMap: true)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("route.detail.photos")
            .task(id: route) {
                let loaded = await photoService.loadGallery(stops: RouteCardPhotoEligibility.stops(on: route), path: route.path)
                if !Task.isCancelled { gallery = loaded; page = loaded.isEmpty ? nil : 0 }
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
            let loaded = await photoService.loadGallery(stops: RouteCardPhotoEligibility.stops(on: route), path: route.path,
                                                       includesNearby: false, order: .stopOrder)
            if !Task.isCancelled { photos = loaded.filter { $0.placeName != nil } }
        }
        .sheet(item: $selectedSource) { item in
            CommonsPhotoSourceView(photo: item.photo, placeName: item.placeName)
                .environment(\.dynamicTypeSize, dynamicTypeSize)
        }
    }
}
