import SwiftUI

enum SavedRoutesViewContent {
    static let headerSubtitle = "Reopen and review routes you’ve saved."
    static let emptyTitle = "Nothing saved yet"
    static let emptyMessage = "Save a verified route from its detail page and it will appear here."
    static let loadingMessage = "Loading saved routes…"
    static let unavailableTitle = "Saved routes unavailable"
    static let unavailableMessage = "Your saved route data could not be read. It has not been replaced."
    static let unverifiedLabel = "Unverified legacy route · details are not verified"
    static let deleteAllTitle = "Delete All Saved Routes?"
    static let stateAccessibilityIdentifiers = [
        "saved.loadingState",
        "saved.emptyState",
        "saved.populatedState",
        "saved.recoveryNotice",
        "saved.unavailableState",
        "saved.unverifiedRoute"
    ]
}

/// The Trips tab: outings first, then every saved tour that is not part of one.
struct SavedRoutesView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var destructiveAction: SavedRoutesDestructiveAction?
    @State private var opened: UUID?
    @State private var isCreating = false
    @State private var showsPast = false

    private var isShowingDestructiveConfirmation: Binding<Bool> {
        Binding(
            get: { destructiveAction != nil },
            set: { if !$0 { destructiveAction = nil } }
        )
    }

    private var isShowingFailure: Binding<Bool> {
        Binding(
            get: { appModel.savedRoutes.failure != nil },
            set: { if !$0 { appModel.savedRoutes.clearError() } }
        )
    }

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }
    private var words: OutingWords { OutingWords(language: languageController.language) }

    private var looseTours: [SavedRouteSnapshot] {
        let taken = Set(appModel.outings.outings.flatMap { $0.tours.map(\.id) })
        return appModel.savedRoutes.snapshots.filter { !taken.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                let hero: CGFloat = dynamicTypeSize.isAccessibilitySize ? 190 : 262
                VStack(spacing: 0) {
                    TripsHero(line: heroLine).frame(height: hero)
                    VStack(alignment: .leading, spacing: 0) {
                        outings
                        savedTours
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 22)
                    .padding(.bottom, 40)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.meadowPage, in: UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous))
                    .padding(.top, -30)
                }
                .background(alignment: .top) {
                    LandscapeView(landscape: .gold, ground: hero + 44 + 400)
                        .frame(height: hero + 400)
                        .padding(.top, -400)
                }
            }
            .scrollIndicators(.hidden)
            .refreshesOutings(appModel.sharedOutings)
            .clearsHeroEdge()
            .ignoresSafeArea(edges: .top)
            .background { theme.meadowPage.ignoresSafeArea() }
            .navigationTitle(text("Trips", "Ausflüge"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Text(verbatim: "").accessibilityHidden(true) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isCreating = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel(text("New outing", "Neuer Ausflug"))
                        .accessibilityIdentifier("trips.new")
                }
                if !appModel.savedRoutes.snapshots.isEmpty || appModel.savedRoutes.recoveryReport.hasNotice {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Delete all saved routes", systemImage: "trash", role: .destructive, action: confirmDeleteAll)
                                .disabled(appModel.savedRoutes.isPerformingAnyOperation)
                                .accessibilityIdentifier("saved.deleteAll")
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel(text("More", "Mehr"))
                        .accessibilityIdentifier("trips.more")
                    }
                }
            }
            .navigationDestination(item: $opened) { OutingView(id: $0) }
            .sheet(isPresented: $isCreating) { OutingFormSheet { opened = $0.id } }
            .onChange(of: appModel.outings.opening, initial: true) { _, id in
                guard let id else { return }
                appModel.outings.opening = nil
                show(id)
            }
            .task(loadSavedRoutes)
            .confirmationDialog(
                LocalizedStringKey(destructiveAction?.title ?? "Confirm Saved Route Cleanup"),
                isPresented: isShowingDestructiveConfirmation,
                titleVisibility: .visible
            ) {
                if let destructiveAction {
                    Button(LocalizedStringKey(destructiveAction.buttonTitle), role: .destructive) {
                        perform(destructiveAction)
                    }
                    .disabled(appModel.savedRoutes.isPerformingAnyOperation)
                }
                Button("Cancel", role: .cancel) {
                    destructiveAction = nil
                }
            } message: {
                if let destructiveAction {
                    Text(LocalizedStringKey(destructiveAction.message))
                }
            }
            .alert(
                appModel.savedRoutes.failure?.title ?? "Saved Routes",
                isPresented: isShowingFailure
            ) {
                if appModel.savedRoutes.failure?.kind == .load {
                    Button("Retry", action: retryLoad)
                }
                Button("OK", role: .cancel) {
                    appModel.savedRoutes.clearError()
                }
            } message: {
                Text(appModel.savedRoutes.failure?.message ?? "Please try again.")
            }
        }
    }

    // MARK: Outings

    private var heroLine: String {
        guard let next = appModel.outings.next() else { return text("Where to next?", "Wohin als Nächstes?") }
        return words.countdown(to: next)
    }

    @ViewBuilder private var outings: some View {
        let upcoming = appModel.outings.upcoming(), past = appModel.outings.past()
        heading(text("Outings", "Ausflüge"))
        if appModel.outings.failure != nil { outingsNotice }
        VStack(spacing: 10) {
            ForEach(upcoming) { row($0) }
            if upcoming.isEmpty { firstOuting } else {
                Button { isCreating = true } label: {
                    Label(text("New outing", "Neuer Ausflug"), systemImage: "plus")
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(theme.onToken)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(theme.token, in: Capsule())
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("trips.newRow")
            }
            if !past.isEmpty {
                DisclosureGroup(isExpanded: $showsPast) {
                    VStack(spacing: 10) { ForEach(past) { row($0) } }.padding(.top, 8)
                } label: {
                    Text(text("Past outings (\(past.count))", "Vergangene Ausflüge (\(past.count))"))
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(theme.ink)
                        .frame(minHeight: 44)
                }
                .tint(theme.inkSecondary)
                .padding(.horizontal, 6)
            }
        }
        .animation(.smooth(duration: 0.3), value: appModel.outings.outings)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.wanderfulQuestion)
            .foregroundStyle(theme.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 6)
            .padding(.bottom, 12)
    }

    private func row(_ outing: Outing) -> some View {
        ZStack {
            Button { opened = outing.id } label: { EmptyView() }
                .buttonStyle(OutingCardSurface())
                .accessibilityHidden(true)
            OutingRow(outing: outing, route: outing.tours.lazy.compactMap { appModel.savedRoute($0.id) }.first)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { opened = outing.id }
        .accessibilityIdentifier("trips.outing.\(outing.id.uuidString.lowercased())")
    }

    /// What an outing is good for, before there is one.
    private var firstOuting: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ForEach([WanderfulItemImage.Item.map, .coat, .pot], id: \.self) { item in
                    WanderfulItemImage(item, size: 40)
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(theme.inset, in: .rect(cornerRadius: 20, style: .continuous))
                }
            }
            Text(text("Plan a day out together", "Plant einen Ausflug zusammen")).font(.wanderfulCardTitle).foregroundStyle(theme.ink)
            Text(text("Tours, the date, who comes along and who brings what, all in one place.",
                      "Touren, Termin, wer mitkommt und wer was mitbringt, alles an einem Ort."))
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
            Button(text("Create outing", "Ausflug anlegen")) { isCreating = true }
                .buttonStyle(.sun)
                .accessibilityIdentifier("trips.first")
        }
        .padding(14)
        .background(theme.panel, in: .rect(cornerRadius: 30, style: .continuous))
    }

    private var outingsNotice: some View {
        Label(appModel.outings.failure == .unreadable
              ? text("Your outings could not be read. The file stays unchanged.", "Deine Ausflüge konnten nicht gelesen werden. Die Datei bleibt unverändert.")
              : text("The last change could not be saved.", "Die letzte Änderung konnte nicht gesichert werden."),
              systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(theme.inkSecondary)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.sand.opacity(0.65), in: .rect(cornerRadius: 16, style: .continuous))
            .padding(.bottom, 10)
            .accessibilityIdentifier("trips.notice")
    }

    /// An outing can be asked for while another page of this tab is open.
    private func show(_ id: UUID) {
        guard opened != nil else { return opened = id }
        opened = nil
        Task { opened = id }
    }

    // MARK: Saved tours

    @ViewBuilder private var savedTours: some View {
        let hasOutings = !appModel.outings.outings.isEmpty
        let state = appModel.savedRoutes.contentState
        if state != .populated || !looseTours.isEmpty || appModel.savedRoutes.loadNotice != nil {
            VStack(alignment: .leading, spacing: 0) {
                if !(state == .empty && hasOutings) {
                    heading(hasOutings ? text("Single tours", "Einzelne Touren") : text("Saved tours", "Gespeicherte Touren"))
                }
                if let notice = appModel.savedRoutes.loadNotice {
                    SavedRouteRecoveryNoticeView(
                        message: notice,
                        canDiscardUnusableRecords: appModel.savedRoutes.canDiscardUnusableRecords,
                        isWorking: appModel.savedRoutes.isPerformingAnyOperation,
                        discardAction: confirmDiscardUnusableRecords
                    )
                    .padding(.bottom, 14)
                }
                if !(state == .empty && hasOutings) {
                    SavedRoutesContentView(
                        state: state,
                        snapshots: looseTours,
                        pendingRouteIDs: appModel.savedRoutes.pendingRouteIDs,
                        isPerformingAnyOperation: appModel.savedRoutes.isPerformingAnyOperation,
                        removeAction: remove,
                        retryAction: retryLoad,
                        resetAction: confirmReset
                    )
                }
            }
            .padding(.top, 30)
        }
    }

    private func loadSavedRoutes() async {
        appModel.outings.loadIfNeeded()
        await appModel.savedRoutes.loadIfNeeded()
    }

    private func retryLoad() {
        Task { await appModel.savedRoutes.retryLoad() }
    }

    private func remove(_ routeID: UUID) {
        Task { await appModel.removeSaved(routeID) }
    }

    private func confirmDeleteAll() {
        destructiveAction = .deleteAll
    }

    private func confirmDiscardUnusableRecords() {
        destructiveAction = .discardUnusableRecords
    }

    private func confirmReset() {
        destructiveAction = .resetUnavailableStore
    }

    private func perform(_ action: SavedRoutesDestructiveAction) {
        destructiveAction = nil
        Task {
            switch action {
            case .deleteAll, .resetUnavailableStore:
                await appModel.removeAllSaved()
            case .discardUnusableRecords:
                await appModel.savedRoutes.discardUnusableRecords()
            }
        }
    }
}

private enum SavedRoutesDestructiveAction {
    case deleteAll
    case discardUnusableRecords
    case resetUnavailableStore

    var title: String {
        switch self {
        case .deleteAll: SavedRoutesViewContent.deleteAllTitle
        case .discardUnusableRecords: "Remove Unusable Records?"
        case .resetUnavailableStore: "Reset Saved Route Data?"
        }
    }

    var buttonTitle: String {
        switch self {
        case .deleteAll: "Delete All"
        case .discardUnusableRecords: "Remove Unusable Records"
        case .resetUnavailableStore: "Reset Saved Data"
        }
    }

    var message: String {
        switch self {
        case .deleteAll:
            "This permanently removes every saved route and any unusable saved-route records from this device."
        case .discardUnusableRecords:
            "Only records that could not be restored will be removed. Valid saved routes remain available."
        case .resetUnavailableStore:
            "This permanently removes unreadable saved-route data and creates an empty Saved screen."
        }
    }
}

/// Buddy looks forward to the next outing.
private struct TripsHero: View {
    let line: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var cheer = 0

    var body: some View {
        // The largest text leaves no room for a bubble; the list below says the same.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        HStack(alignment: .bottom, spacing: 6) {
            BuddyView(pose: .map, motion: .lively, cheer: cheer)
                .frame(width: isLarge ? 104 : 154, height: isLarge ? 110 : 162)
                .contentShape(.rect)
                .onTapGesture { cheer += 1 }
            if !isLarge {
                // Below the buttons of the navigation bar.
                SpeechBubble(tail: 0) {
                    Text(line).font(.wanderfulCardTitle).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 52)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 26)
        .padding(.trailing, 20)
        .padding(.bottom, 24)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityElement(children: .combine)
    }
}

private struct SavedRouteRecoveryNoticeView: View {
    @Environment(TrailTheme.self) private var theme

    let message: String
    let canDiscardUnusableRecords: Bool
    let isWorking: Bool
    let discardAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)

            if canDiscardUnusableRecords {
                Button("Remove unusable records", action: discardAction)
                    .font(.footnote.weight(.semibold))
                    .disabled(isWorking)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.sand.opacity(0.65), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityIdentifier(SavedRoutesViewContent.stateAccessibilityIdentifiers[3])
    }
}

private struct SavedRoutesContentView: View {
    let state: SavedRoutesContentState
    let snapshots: [SavedRouteSnapshot]
    let pendingRouteIDs: Set<UUID>
    let isPerformingAnyOperation: Bool
    let removeAction: (UUID) -> Void
    let retryAction: () -> Void
    let resetAction: () -> Void

    var body: some View {
        Group {
            switch state {
            case .loading:
                SavedRoutesLoadingView()
            case .empty:
                SavedRoutesEmptyView()
                .accessibilityIdentifier(SavedRoutesViewContent.stateAccessibilityIdentifiers[1])
            case .populated:
                LazyVStack(spacing: TrailSpacing.section) {
                    ForEach(snapshots) { snapshot in
                        SavedRouteRow(
                            snapshot: snapshot,
                            isPending: pendingRouteIDs.contains(snapshot.id) || isPerformingAnyOperation,
                            removeAction: { removeAction(snapshot.id) }
                        )
                    }
                }
                .accessibilityIdentifier(SavedRoutesViewContent.stateAccessibilityIdentifiers[2])
            case .unavailable:
                SavedRoutesUnavailableView(
                    isWorking: isPerformingAnyOperation,
                    retryAction: retryAction,
                    resetAction: resetAction
                )
            }
        }
    }
}

private struct SavedRoutesLoadingView: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(LocalizedStringKey(SavedRoutesViewContent.loadingMessage))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .wanderfulCard()
        .accessibilityIdentifier(SavedRoutesViewContent.stateAccessibilityIdentifiers[0])
    }
}

private struct SavedRoutesUnavailableView: View {
    @Environment(TrailTheme.self) private var theme

    let isWorking: Bool
    let retryAction: () -> Void
    let resetAction: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(theme.warning)
            Text(LocalizedStringKey(SavedRoutesViewContent.unavailableTitle))
                .font(.wanderfulSection)
            Text(LocalizedStringKey(SavedRoutesViewContent.unavailableMessage))
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
                .multilineTextAlignment(.center)
            Button("Try Again", action: retryAction)
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            Button("Reset Saved Data", role: .destructive, action: resetAction)
                .font(.footnote.weight(.semibold))
                .disabled(isWorking)
        }
        .frame(maxWidth: .infinity)
        .wanderfulCard()
        .accessibilityIdentifier(SavedRoutesViewContent.stateAccessibilityIdentifiers[4])
    }
}

private struct SavedRouteRow: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var gallery: [RouteCardGalleryPhoto] = []
    @State private var page: Int?
    @State private var selectedSource: RouteCardGalleryPhoto?

    let snapshot: SavedRouteSnapshot
    let isPending: Bool
    let removeAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !snapshot.route.isVerifiedRoutedResult {
                Label(LocalizedStringKey(SavedRoutesViewContent.unverifiedLabel), systemImage: "exclamationmark.shield.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.warning)
                    .accessibilityIdentifier(SavedRoutesViewContent.stateAccessibilityIdentifiers[5])
            }

            VStack(alignment: .leading, spacing: 0) {
                RouteCardPhotoPager(
                    route: snapshot.route, gallery: gallery, page: $page,
                    sourceIdentifier: "saved.photoSource.\(snapshot.id.uuidString.lowercased())",
                    onSource: { selectedSource = $0 }, height: 230, showsComparison: false
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                NavigationLink {
                    RouteDetailView(route: snapshot.route)
                } label: {
                    RouteCardSummary(route: snapshot.route).padding(.top, 16)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("saved.route.\(snapshot.id.uuidString.lowercased())")
            }
            .wanderfulCard()
            .task(id: snapshot.route) {
                #if DEBUG && targetEnvironment(simulator)
                await SavedRoutePhotoUITestFixture.seed(snapshot.route)
                #endif
                guard let request = await SavedRoutePhotoCache.shared.beginRequest(routeID: snapshot.id) else { return }
                let cached = await SavedRoutePhotoCache.shared.gallery(for: snapshot.route, request: request)
                guard !Task.isCancelled else { return }
                gallery = cached
                page = cached.isEmpty ? nil : 0
                guard cached.isEmpty else { return }
                #if DEBUG && targetEnvironment(simulator)
                // This fixture verifies the disk preview without any network fallback.
                if ProcessInfo.processInfo.arguments.contains("--trailmind-ui-saved-photo-reopen") { return }
                #endif
                await RouteCardStopPhotoService.shared.loadGalleryUpdates(
                    stops: RouteCardPhotoEligibility.stops(on: snapshot.route), path: snapshot.route.path
                ) { incoming in
                    guard !Task.isCancelled else { return }
                    let selectedID = page.flatMap { gallery.indices.contains($0) ? gallery[$0].id : nil }
                    let merged = RouteCardGalleryPhoto.mergingVisible(gallery, with: incoming, selectedID: selectedID)
                    page = RouteCardGalleryPhoto.remappedPage(page, from: gallery, to: merged)
                    gallery = merged
                }
                guard !Task.isCancelled, !gallery.isEmpty else { return }
                await SavedRoutePhotoCache.shared.store(gallery, for: snapshot.route, request: request)
            }
            .sheet(item: $selectedSource) { item in
                CommonsPhotoSourceView(photo: item.photo, placeName: item.placeName, isNearRoute: item.placeName == nil)
                    .environment(\.dynamicTypeSize, dynamicTypeSize)
            }

            HStack(spacing: 12) {
                Label {
                    Text(snapshot.savedAt, format: .dateTime.day().month(.abbreviated).year())
                } icon: {
                    Image(systemName: "bookmark.fill")
                }
                .font(.caption)
                .foregroundStyle(theme.inkSecondary)

                Spacer()

                Button(role: .destructive, action: removeAction) {
                    Label("Remove", systemImage: "trash")
                }
                .font(.caption.weight(.semibold))
                .frame(minHeight: 44)
                .disabled(isPending)
                .accessibilityIdentifier("saved.remove.\(snapshot.id.uuidString.lowercased())")
            }
            .padding(.horizontal, 6)
        }
        .contextMenu {
            Button("Remove from Saved", systemImage: "trash", role: .destructive, action: removeAction)
                .disabled(isPending)
        }
        .accessibilityAction(named: "Remove from Saved") {
            guard !isPending else { return }
            removeAction()
        }
    }
}

private struct SavedRoutesEmptyView: View {
    @Environment(TrailTheme.self) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalizedStringKey(SavedRoutesViewContent.emptyTitle))
                .font(.wanderfulRowTitle).foregroundStyle(theme.ink)
            Text(LocalizedStringKey(SavedRoutesViewContent.emptyMessage))
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.panel, in: .rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
