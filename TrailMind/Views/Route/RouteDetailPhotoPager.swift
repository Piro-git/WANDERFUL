import SwiftUI

/// The same photos as the route card, swipeable at the top of route detail.
/// Loading reuses the card's service, so photos already shown on the card come from its caches.
/// Shows nothing until at least one photo is ready; the map below stays the first element then.
struct RouteDetailPhotoPager: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute
    var photoService: RouteCardStopPhotoService = .shared

    @State private var gallery: [RouteCardGalleryPhoto] = []
    @State private var page: Int?
    @State private var selectedSource: RouteCardGalleryPhoto?

    static let height: CGFloat = 260

    var body: some View {
        // A real container: an empty Group would drop the loading task along with its content.
        VStack(spacing: 0) {
            if !gallery.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    pager
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(caption(for: currentPhoto))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.secondaryText)
                            .lineLimit(2)
                            .contentTransition(.opacity)
                        Spacer(minLength: 0)
                        Button {
                            selectedSource = currentPhoto
                        } label: {
                            Label(isGerman ? "Quelle & Lizenz" : "Source & license", systemImage: "info.circle")
                                .font(.caption)
                                .frame(minHeight: 44)
                        }
                        .accessibilityLabel(sourceAccessibilityLabel(for: currentPhoto))
                        .accessibilityIdentifier("route.detail.photoSource")
                    }
                    .padding(.horizontal, 8)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: gallery.isEmpty)
        .task(id: route) {
            let loaded = await photoService.loadGallery(
                stops: RouteCardPhotoEligibility.stops(on: route),
                path: route.path
            )
            if !Task.isCancelled { gallery = loaded }
        }
        .sheet(item: $selectedSource) { item in
            CommonsPhotoSourceView(photo: item.photo, placeName: item.placeName, isNearRoute: item.placeName == nil)
                .environment(\.dynamicTypeSize, dynamicTypeSize)
        }
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(gallery.enumerated()), id: \.element.id) { index, item in
                    Color.clear
                        .overlay {
                            Image(uiImage: item.image)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipped()
                        .containerRelativeFrame(.horizontal)
                        .id(index)
                        .accessibilityElement()
                        .accessibilityLabel(caption(for: item))
                        .accessibilityAddTraits(.isImage)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $page)
        .frame(height: Self.height)
        .overlay(alignment: .bottom) {
            if gallery.count > 1 { pageDots }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .accessibilityIdentifier("route.detail.photos")
    }

    private var pageDots: some View {
        HStack(spacing: 6) {
            ForEach(gallery.indices, id: \.self) { index in
                Circle()
                    .fill(Color.white.opacity(index == (page ?? 0) ? 1 : 0.5))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.32), in: Capsule())
        .padding(.bottom, 12)
        .animation(.snappy, value: page)
        .accessibilityHidden(true)
    }

    private var currentPhoto: RouteCardGalleryPhoto {
        if let page, gallery.indices.contains(page) { return gallery[page] }
        return gallery[0]
    }

    private func caption(for item: RouteCardGalleryPhoto) -> String {
        if let placeName = item.placeName {
            return isGerman ? "Foto eines Routenstopps: \(placeName)" : "Photo of a route stop: \(placeName)"
        }
        return isGerman ? "Foto aus der Nähe der Route" : "Photo near the route"
    }

    private func sourceAccessibilityLabel(for item: RouteCardGalleryPhoto) -> String {
        let place = item.placeName ?? (isGerman ? "ein Foto aus der Nähe der Route" : "a photo near the route")
        if isGerman {
            return "Fotoquelle für \(place). \(item.photo.author). Lizenz \(item.photo.licence). Quelle öffnen."
        }
        return "Photo source for \(place). \(item.photo.author). License \(item.photo.licence). Open source details."
    }

    private var isGerman: Bool { languageController.language == .german }
}
