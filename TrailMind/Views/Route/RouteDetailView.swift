import MapKit
import SwiftUI
import UIKit

enum GPXShareOutcome: Equatable, Sendable {
    case completed
    case cancelled
    case failed
}

struct GPXCleanupContext: Equatable, Sendable {
    let export: PreparedGPXExport
    let completionErrorMessage: String?
    let cleanupFailureMessage: String
}

struct GPXPendingCleanup: Equatable {
    let context: GPXCleanupContext
    var isRetrying: Bool
    var isAlertPresented: Bool
}

struct GPXExportFlow: Equatable {
    enum State: Equatable {
        case idle
        case preparing
        case sharing(PreparedGPXExport, isPresented: Bool)
        case cleaning(GPXCleanupContext)
        case cleanupPending(GPXPendingCleanup)
        case failed(String)
    }

    private(set) var state: State = .idle

    var isPreparing: Bool {
        state == .preparing
    }

    var isCleanupRetrying: Bool {
        guard case let .cleanupPending(pending) = state else { return false }
        return pending.isRetrying
    }

    var activeExport: PreparedGPXExport? {
        switch state {
        case let .sharing(export, _):
            return export
        case let .cleaning(context):
            return context.export
        case let .cleanupPending(pending):
            return pending.context.export
        case .idle, .preparing, .failed:
            return nil
        }
    }

    var presentedExport: PreparedGPXExport? {
        guard case let .sharing(export, isPresented: true) = state else { return nil }
        return export
    }

    var errorMessage: String? {
        switch state {
        case let .failed(message):
            return message
        case let .cleanupPending(pending) where pending.isAlertPresented:
            return pending.context.cleanupFailureMessage
        case .idle, .preparing, .sharing, .cleaning, .cleanupPending:
            return nil
        }
    }

    var cleanupPendingMessage: String? {
        guard case let .cleanupPending(pending) = state else { return nil }
        return pending.context.cleanupFailureMessage
    }

    var hasPendingCleanup: Bool {
        if case .cleanupPending = state { return true }
        return false
    }

    mutating func begin() -> Bool {
        switch state {
        case .idle, .failed:
            state = .preparing
            return true
        case .preparing, .sharing, .cleaning, .cleanupPending:
            return false
        }
    }

    @discardableResult
    mutating func didPrepare(_ export: PreparedGPXExport) -> Bool {
        guard state == .preparing else { return false }
        state = .sharing(export, isPresented: true)
        return true
    }

    mutating func didFail(_ error: Error) {
        guard state == .preparing else { return }
        state = .failed(GPXExportError.userMessage(for: error))
    }

    mutating func dismissError() {
        switch state {
        case .failed:
            state = .idle
        case var .cleanupPending(pending):
            pending.isAlertPresented = false
            state = .cleanupPending(pending)
        case .idle, .preparing, .sharing, .cleaning:
            break
        }
    }

    mutating func cancelPreparation() {
        guard state == .preparing else { return }
        state = .idle
    }

    mutating func didDismissShareSheet() {
        guard case let .sharing(export, isPresented: true) = state else { return }
        state = .sharing(export, isPresented: false)
    }

    @discardableResult
    mutating func beginFinishingSharing(
        _ export: PreparedGPXExport,
        outcome: GPXShareOutcome
    ) -> GPXCleanupContext? {
        guard
            case let .sharing(activeExport, _) = state,
            activeExport.id == export.id
        else { return nil }

        let completionErrorMessage = outcome == .failed
            ? GPXExportError.userMessage(for: GPXExportError.shareFailed)
            : nil
        let cleanupFailureMessage = outcome == .failed
            ? "Wanderful could not share the GPX file or remove its temporary copy. Retry cleanup before exporting again."
            : GPXExportError.userMessage(for: GPXExportError.cleanupFailed)
        let context = GPXCleanupContext(
            export: export,
            completionErrorMessage: completionErrorMessage,
            cleanupFailureMessage: cleanupFailureMessage
        )
        state = .cleaning(context)
        return context
    }

    @discardableResult
    mutating func beginFinishingDismissedShare(exportID: UUID) -> GPXCleanupContext? {
        guard
            case let .sharing(export, _) = state,
            export.id == exportID
        else { return nil }
        return beginFinishingSharing(export, outcome: .cancelled)
    }

    mutating func requireCleanup(_ context: GPXCleanupContext) {
        state = .cleanupPending(
            GPXPendingCleanup(
                context: context,
                isRetrying: false,
                isAlertPresented: true
            )
        )
    }

    @discardableResult
    mutating func finishCleanup(
        _ context: GPXCleanupContext,
        succeeded: Bool
    ) -> Bool {
        let matchesCurrentState: Bool
        switch state {
        case let .cleaning(activeContext):
            matchesCurrentState = activeContext.export.id == context.export.id
        case let .cleanupPending(pending):
            matchesCurrentState = pending.context.export.id == context.export.id
        case .idle, .preparing, .sharing, .failed:
            matchesCurrentState = false
        }
        guard matchesCurrentState else { return false }

        if succeeded {
            if let completionErrorMessage = context.completionErrorMessage {
                state = .failed(completionErrorMessage)
            } else {
                state = .idle
            }
        } else {
            requireCleanup(context)
        }
        return true
    }

    mutating func beginCleanupRetry() -> GPXCleanupContext? {
        guard case var .cleanupPending(pending) = state, !pending.isRetrying else {
            return nil
        }
        pending.isRetrying = true
        pending.isAlertPresented = false
        state = .cleanupPending(pending)
        return pending.context
    }
}

struct RouteDetailPresentation: Equatable {
    let allowsProductionActions: Bool
    let requestedDifficultyLabel: String?
    let verificationTitle: String?
    let verificationMessage: String?

    init(route: TrailRoute) {
        let isVerified = route.isVerifiedRoutedResult
        allowsProductionActions = isVerified
        requestedDifficultyLabel = route.planningMetadata?.requestedDifficultySummary

        guard !isVerified else {
            verificationTitle = nil
            verificationMessage = nil
            return
        }

        switch route.provenance {
        case .routed:
            verificationTitle = "Route verification failed"
            verificationMessage = "This result no longer matches its routed geometry or statistics. Save and export are unavailable."
        case .demo:
            verificationTitle = "Demo route"
            verificationMessage = "This fixture is not a verified routing result. Its route facts are for preview or testing only."
        case .unverified(.legacyRecord):
            verificationTitle = "Unverified saved route"
            verificationMessage = "This legacy snapshot remains viewable, but its route facts cannot be verified. Save and export are unavailable."
        case .unverified(.modifiedWithoutRouting), .unverified(.unknown):
            verificationTitle = "Unverified route"
            verificationMessage = "This route was not produced by a current verified routing response. Save and export are unavailable."
        }
    }
}

private struct ActiveRouteGuidance: Identifiable {
    let id = UUID()
    /// The tour, or the day of it that is walked.
    let route: TrailRoute
}

/// A finished route. Changing it swaps the page for one built from the new way.
struct RouteDetailView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.routeEditClient) private var routeEditClient
    /// The route as it was changed on this page, for the route it was opened with.
    @State private var changed: (opened: TrailRoute, route: TrailRoute)?
    @State private var version = 0
    @State private var adjusting: TrailRoute?
    @State private var dayEnd: DayEnd?

    let route: TrailRoute
    var researchPresentation: ResearchRoutePresentation?
    var plannedStartAt: Date?
    var gpxService: any GPXService = DefaultGPXService()
    var photoService: RouteCardStopPhotoService = .shared
    /// Lets the list this route was opened from show the changed route as well.
    var onChange: ((TrailRoute) -> Void)?

    private var shown: TrailRoute {
        if let changed, changed.opened == route || changed.route == route { changed.route } else { route }
    }

    var body: some View {
        let client = routeEditClient ?? BackendRouteEditClient.standard
        RouteDetailPage(route: shown, researchPresentation: version == 0 ? researchPresentation : nil, plannedStartAt: plannedStartAt,
                        outingStart: appModel.outings.start(of: shown.id),
                        gpxService: gpxService, photoService: photoService,
                        onAdjust: client != nil && RouteEditing.isOffered(for: shown) ? { adjusting = $0 } : nil,
                        onNight: { dayEnd = DayEnd(day: $0) })
            .id(version)
            .dayEndSheet($dayEnd, of: shown, onChange: apply, onMap: client != nil && RouteEditing.isOffered(for: shown) ? { adjusting = shown } : nil)
            .fullScreenCover(item: $adjusting) { present in
                RouteEditorView(route: present, client: client, language: languageController.language, photoService: photoService) { route in
                    adjusting = nil
                    apply(route)
                } onClose: { adjusting = nil }
            }
    }

    private func apply(_ route: TrailRoute) {
        // Another end for a day leaves the way as it is, and with it the page.
        let isSameWay = route.path == shown.path
        changed = (self.route, route)
        if !isSameWay { version += 1 }
        onChange?(route)
        Task { await appModel.updateSavedTour(route) }
    }
}

struct RouteDetailPage: View {
    static let guidanceLocationNotice: LocalizedStringKey =
        "Wanderful uses your precise location during active Route Guidance, including when the screen is locked or you use another app, to show your position and progress. Pause or end guidance to stop location updates."

    @Environment(AppLanguageController.self) private var languageController
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AppModel.self) private var appModel
    @Environment(\.routeGuidanceDependencies) private var guidanceDependencies
    @Environment(PremiumAccessStore.self) private var premiumAccess
    @AppStorage(OnlinePlanningConsent.storageKey) private var onlinePlanningConsentVersion = 0
    @State private var showsReportPermission = false
    @State private var checkedConditions: RouteLocalConditions?
    @State private var recheckTask: Task<Void, Never>?
    @State private var recheckError: LocalizedStringKey?
    /// One planned start shared by the weather forecast, local reports and daylight.
    @State private var tripStart: Date?
    /// The start as last written (or as opened); only a change from it is saved, because
    /// saving refreshes the route's saved date and its place in Saved.
    @State private var persistedTripStart: Date?
    @State private var exportFlow = GPXExportFlow()
    @State private var activeGuidance: ActiveRouteGuidance?
    @State private var showsTerrainPreview = false
    @State private var routeMapSelection: RouteMapSelection?
    @State private var opensTerrainAfterMap = false
    @State private var showsDetailsSources = false
    @State private var showsElevation = false
    @State private var showsWeather = false
    @State private var showsConditions = false
    @State private var choosesOuting = false
    @State private var asksToLeaveOuting = false
    @State private var getsReady = false
    @State private var choosesDay = false
    @State private var weatherForecast: RouteWeather?
    @State private var routeTimeZone: (start: GeoPoint, zone: TimeZone)?
    #if DEBUG
    @State private var showIntentQA = false
    #endif

    let route: TrailRoute
    let researchPresentation: ResearchRoutePresentation?
    private let gpxService: any GPXService
    private let presentation: RouteDetailPresentation
    private let qualityPresentation: RouteQualityExplanationSet
    private let offersTerrainPreview: Bool
    private let photoService: RouteCardStopPhotoService
    private let elevationLandmarks: RouteDetailInsights.ElevationLandmarks?
    private let trailStations: [RouteDetailInsights.TrailStation]
    private let stages: [HikingStage]
    private let onAdjust: ((TrailRoute) -> Void)?
    private let onNight: (Int) -> Void

    init(
        route: TrailRoute,
        researchPresentation: ResearchRoutePresentation? = nil,
        plannedStartAt: Date? = nil,
        outingStart: Date? = nil,
        gpxService: any GPXService = DefaultGPXService(),
        photoService: RouteCardStopPhotoService = .shared,
        onAdjust: ((TrailRoute) -> Void)? = nil,
        onNight: @escaping (Int) -> Void = { _ in }
    ) {
        self.onAdjust = onAdjust
        self.onNight = onNight
        self.route = route
        self.photoService = photoService
        // One start for the trip: the outing's, the saved route's, the planner's, or the reports' visit time.
        let start = outingStart ?? route.plannedStartAt ?? plannedStartAt ?? PlanningEvidenceDate.parse(route.localConditions?.visitTime)
        _tripStart = State(initialValue: start)
        _persistedTripStart = State(initialValue: start)
        self.researchPresentation = researchPresentation
        self.gpxService = gpxService
        presentation = RouteDetailPresentation(route: route)
        qualityPresentation = HikingRouteQualityEngine().presentation(for: route)
        offersTerrainPreview = RouteFlyoverPlan(path: RouteThumbnailService.shared.geometry(for: route).mapPoints) != nil
        elevationLandmarks = RouteDetailInsights.elevationLandmarks(path: route.path)
        trailStations = RouteDetailInsights.trailStations(on: route)
        stages = HikingStage.of(route)
    }

    private var scrollableDetail: some View {
        GeometryReader { viewport in
            // Panning the map doesn't scroll the page. Leave space below it
            // for the route summary and a vertical swipe on smaller iPhones.
            let availableHeight = max(260, viewport.size.height - 280)
            ScrollView {
                VStack(spacing: 0) {
                    if dynamicTypeSize.isAccessibilitySize {
                        // Large text moves the photo credit below the image; keep it fully visible.
                        RouteDetailPhotoPager(route: route, photoService: photoService, height: min(390, availableHeight))
                        RouteDetailRidge().background(theme.surface)
                    } else {
                        RouteDetailPhotoPager(route: route, photoService: photoService,
                                              height: min(450, availableHeight), bottomInset: RouteDetailRidge.height - 8)
                            .overlay(alignment: .bottom) { RouteDetailRidge() }
                    }
                    valleyContent
                }
            }
            .accessibilityIdentifier("route.detail")
        }
    }

    var body: some View {
        scrollableDetail
        .ignoresSafeArea(.container, edges: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { detailActions }
        .background(theme.valleyBottom.ignoresSafeArea())
        .toolbar(.hidden, for: .tabBar)
        .scrollIndicators(.hidden)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { routeMapSelection = RouteMapSelection(focusedStopID: nil) } label: { Image(systemName: "map") }
                    .accessibilityLabel(copy.text("Open route map", "Routenkarte öffnen"))
                    .accessibilityIdentifier("route.map.open")
            }
            if presentation.allowsProductionActions {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        persistedTripStart = tripStart
                        if appModel.savedRoutes.isSaved(route), appModel.outings.outing(with: route.id) != nil {
                            asksToLeaveOuting = true
                        } else {
                            Task { await appModel.toggleSaved(routeWithTripStart) }
                        }
                    } label: {
                        if appModel.savedRoutes.pendingRouteIDs.contains(route.id) {
                            ProgressView()
                        } else {
                            Image(systemName: appModel.savedRoutes.isSaved(route) ? "bookmark.fill" : "bookmark")
                        }
                    }
                    .disabled(
                        appModel.savedRoutes.pendingRouteIDs.contains(route.id)
                            || appModel.savedRoutes.isPerformingAnyOperation
                    )
                    .accessibilityLabel(appModel.savedRoutes.isSaved(route) ? LocalizedStringKey("Remove from saved routes") : LocalizedStringKey("Save route"))
                    .accessibilityIdentifier("route.saveToggle")
                }
            }
        }
        .alert(
            "Saved routes",
            isPresented: Binding(
                get: { appModel.savedRoutes.errorMessage != nil },
                set: { if !$0 { appModel.savedRoutes.clearError() } }
            )
        ) {
            Button("OK", role: .cancel) { appModel.savedRoutes.clearError() }
        } message: {
            Text(appModel.savedRoutes.errorMessage ?? "Please try again.")
        }
        .sheet(isPresented: $choosesOuting) { AddToOutingSheet(route: routeWithTripStart, start: tripStart) }
        .confirmationDialog(copy.text("Remove from saved routes?", "Aus den gespeicherten Routen nehmen?"),
                            isPresented: $asksToLeaveOuting, titleVisibility: .visible) {
            Button(copy.text("Remove", "Entfernen"), role: .destructive) { Task { await appModel.toggleSaved(routeWithTripStart) } }
        } message: {
            Text(copy.text("The tour also leaves its trip.", "Die Tour verlässt damit auch ihren Ausflug."))
        }
        .sheet(item: presentedExportBinding) { export in
            GPXActivityView(
                export: export,
                onComplete: { outcome in
                    finishSharing(export, outcome: outcome)
                },
                onTeardown: { exportID in
                    finishSharingAfterSheetTeardown(exportID: exportID)
                }
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("route.gpxShareSheet")
        }
        .sheet(item: $routeMapSelection, onDismiss: {
            if opensTerrainAfterMap { opensTerrainAfterMap = false; showsTerrainPreview = true }
        }) { selection in
            NavigationStack {
                MapPreviewView(route: route, focusedStopID: selection.focusedStopID, focusedStage: selection.stage,
                               focusedPart: selection.part, offersTrailLayer: true)
                    .ignoresSafeArea(edges: .bottom)
                    .overlay(alignment: .bottomTrailing) {
                        if offersTerrainPreview {
                            Button { opensTerrainAfterMap = true; routeMapSelection = nil } label: {
                                if dynamicTypeSize.isAccessibilitySize {
                                    Image(systemName: "mountain.2.fill")
                                        .font(.system(size: 22, weight: .semibold))
                                        .frame(width: 56, height: 56)
                                        .background(theme.surface, in: Circle())
                                } else {
                                    HStack(spacing: 8) {
                                        WanderfulIconImage(.ascent, size: 22)
                                        Text("3D preview").font(.wanderfulRowTitle)
                                    }
                                    .padding(14).frame(minHeight: 48)
                                    .foregroundStyle(theme.ink)
                                    .background(theme.surface, in: Capsule())
                                }
                            }
                            .padding(20)
                            .accessibilityLabel(copy.text("3D preview", "3D-Vorschau"))
                            .accessibilityIdentifier("route.terrain.open")
                        }
                    }
                    .navigationTitle(selection.stage.map { copy.text("Day \($0.id)", "Tag \($0.id)") }
                                     ?? copy.text("Route map", "Routenkarte"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { routeMapSelection = nil } } }
            }
            .environment(\.dynamicTypeSize, dynamicTypeSize)
        }
        .task(id: tripStart) {
            if weatherForecast != nil && currentTripForecast == nil { weatherForecast = nil }
            // Keep a saved route's planned start; opening the route alone never rewrites it.
            // The pause coalesces date picker changes. Updating keeps the route's place in
            // Saved and never re-adds a route removed meanwhile.
            guard tripStart != persistedTripStart else { return }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            await persistTripStart()
        }
        .navigationDestination(isPresented: $getsReady) {
            ReadyView(route: routeWithTripStart, start: settledTripStart, days: appModel.outings.days(of: route.id),
                      onForecast: { weatherForecast = $0 })
        }
        .fullScreenCover(isPresented: $showsTerrainPreview) {
            RouteTerrainPreviewView(route: route)
        }
        .fullScreenCover(item: $activeGuidance) { selection in
            RouteGuidanceView(
                route: selection.route,
                of: route,
                dependencies: guidanceDependencies
            )
        }
        .sheet(item: premiumPaywallBinding) { _ in
            PremiumPaywallView()
        }
        .sheet(isPresented: $showsDetailsSources) {
            detailSheet(title: copy.text("Details & sources", "Details & Quellen"), isPresented: $showsDetailsSources) {
                detailsAndSources
            }
        }
        .sheet(isPresented: $showsElevation) {
            detailSheet(title: copy.text("Elevation", "Höhenprofil"), isPresented: $showsElevation) {
                ElevationProfileView(route: route).wanderfulCard()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showsWeather) {
            detailSheet(title: copy.text("Weather", "Wetter"), isPresented: $showsWeather) {
                if TrailMindBackendConfiguration.routeWeatherEnabled() {
                    RouteWeatherCard(route: route, start: $tripStart, initialForecast: currentTripForecast,
                                     onForecast: { weatherForecast = $0 })
                }
            }
        }
        .sheet(isPresented: $showsConditions) {
            detailSheet(title: copy.text("Local reports", "Lokale Meldungen"), isPresented: $showsConditions) {
                localConditionsCheck
            }
        }
        .task(id: route.id) {
            premiumAccess.recordVerifiedRouteViewed(route)
        }
        .task(id: route.path.first) { await resolveRouteTimeZone() }
    }

    /// A start chosen on the next screen is written at once; this page is not visible then.
    private var settledTripStart: Binding<Date?> {
        Binding(get: { tripStart }, set: { start in
            tripStart = start
            Task { await persistTripStart() }
        })
    }

    private func persistTripStart() async {
        guard tripStart != persistedTripStart, appModel.savedRoutes.isSaved(route) else { return }
        // The outing keeps the date; a tour can only move within its days.
        if let tripStart, let start = appModel.outings.setStart(tripStart, of: route.id), start != tripStart { self.tripStart = start }
        persistedTripStart = tripStart
        await appModel.savedRoutes.updateSaved(routeWithTripStart)
    }

    // Hide an older window immediately, even before the next asynchronous refresh starts.
    private var currentTripForecast: RouteWeather? {
        guard let weatherForecast, weatherForecast.matchesTrip(start: tripStart, durationHours: route.durationHours) else {
            return nil
        }
        return weatherForecast
    }

    private var routeWithTripStart: TrailRoute {
        var updated = route
        updated.plannedStartAt = tripStart
        // Keep local reports checked on this screen; the opened route may hold older ones.
        updated.localConditions = currentConditions
        return updated
    }

    private var guidanceEligibility: RouteGuidanceEligibility {
        RouteGuidanceEligibility(route: route)
    }

    @ViewBuilder
    private var detailActions: some View {
        if presentation.allowsProductionActions {
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            let isBlocked = currentConditions?.blockingNoticeIds.isEmpty == false
            layout {
                let isAhead = moment == .ahead
                if isAhead {
                    Button { getsReady = true } label: { mainLabel(copy.text("Get ready", "Bereit machen"), symbol: "backpack.fill") }
                        .buttonStyle(.plain)
                        .accessibilityHint(copy.text("Time, weather and what to pack.", "Zeit, Wetter und was in den Rucksack gehört."))
                        .accessibilityIdentifier("route.getReady")
                } else if guidanceEligibility.isEligible {
                    Button(action: startGuidance) { mainLabel(startTitle, symbol: "location.north.fill").opacity(isBlocked ? 0.55 : 1) }
                        .buttonStyle(.plain)
                        .disabled(isBlocked)
                        .accessibilityLabel(Text("Start Route Guidance"))
                        .accessibilityHint(Self.guidanceLocationNotice)
                        .accessibilityIdentifier("route.startGuidance")
                        .confirmationDialog(copy.text("Which day are you walking?", "Welchen Tag gehst du?"), isPresented: $choosesDay, titleVisibility: .visible) {
                            ForEach(stages) { stage in
                                Button(TripStageCopy(route: route, stages: stages, language: copy.language).numbered(stage)) { startGuidance(onDay: stage.id) }
                            }
                        }
                }
                export.frame(maxWidth: (isAhead || guidanceEligibility.isEligible) && !dynamicTypeSize.isAccessibilitySize ? 58 : .infinity)
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 8)
            .background {
                LinearGradient(colors: [theme.valleyBottom.opacity(0), theme.valleyBottom], startPoint: .top, endPoint: .init(x: 0.5, y: 0.4))
                    .ignoresSafeArea()
            }
        }
    }

    private func mainLabel(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(.headline, design: .rounded, weight: .heavy))
            .foregroundStyle(WanderfulSticker.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .wanderfulSticker(WanderfulSticker.sun, cornerRadius: 20, lift: 4)
    }

    /// Weeks before a tour there is nothing to start yet.
    private var moment: TourMoment { TourMoment(start: tripStart, dayCount: max(1, stages.count)) }

    private var startTitle: String {
        if case let .today(day) = moment, !stages.isEmpty { return copy.text("Start day \(day)", "Tag \(day) starten") }
        return copy.text("Start Route", "Route starten")
    }

    /// A tour over several days is walked day by day. Without a date the person says which one.
    private func startGuidance() {
        guard !stages.isEmpty else { activeGuidance = ActiveRouteGuidance(route: route); return }
        if case let .today(day) = moment { startGuidance(onDay: day) } else { choosesDay = true }
    }

    private func startGuidance(onDay day: Int) {
        let days = route.dayRoutes(language: copy.language)
        activeGuidance = ActiveRouteGuidance(route: days.indices.contains(day - 1) ? days[day - 1] : route)
    }

    private var currentConditions: RouteLocalConditions? { checkedConditions ?? route.localConditions }

    // MARK: Valley content

    // Each group is type-erased: one long VStack of every section produced a
    // generic view type so deep that instantiating its metadata overflowed the
    // main-thread stack in Debug builds on device (crash when opening a saved route).
    private var valleyContent: some View {
        VStack(alignment: .leading, spacing: 30) {
            AnyView(overviewSections)
            AnyView(storySections)
            AnyView(planningSections)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            VStack(spacing: 0) {
                // Short blend: white text below the title stays at or above 4.5:1.
                LinearGradient(colors: [theme.valleyTop, theme.valleyBottom], startPoint: .top, endPoint: .bottom)
                    .frame(height: 160)
                theme.valleyBottom
            }
        }
    }

    private var overviewSections: some View {
        VStack(alignment: .leading, spacing: 30) {
            header
            notices
            VStack(alignment: .leading, spacing: 12) {
                RouteDetailStatsRow(route: route, copy: copy)
                RouteDetailNextSteps(copy: copy, onAdjust: onAdjust.map { adjust in { adjust(routeWithTripStart) } },
                                     outing: appModel.outings.outing(with: route.id),
                                     onOuting: presentation.allowsProductionActions ? { choosesOuting = true } : nil)
            }
            if route.elevationProfile.count > 1, route.elevationProfile.allSatisfy(\.isFinite) {
                VStack(alignment: .leading, spacing: 12) {
                    ValleySectionTitle(title: copy.text("The trail in profile", "Der Weg im Profil"),
                                       trailing: copy.text("Details", "Details"), trailingAction: { showsElevation = true })
                    RouteElevationLandscape(route: route, copy: copy, landmarks: elevationLandmarks) { showsElevation = true }
                }
            }
            if let buddyText {
                VStack(alignment: .leading, spacing: 8) {
                    RouteBuddyNote(text: buddyText)
                    if let story = route.guideStory, story.sections.count > 1 {
                        Button { showsDetailsSources = true } label: {
                            Text(copy.text("Read the whole route story", "Die ganze Route erzählt"))
                                .font(.system(.footnote, design: .rounded, weight: .heavy))
                                .foregroundStyle(.white.opacity(0.9))
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 68)
                    }
                }
            }
        }
    }

    private var storySections: some View {
        VStack(alignment: .leading, spacing: 30) {
            let badges = copy.wishBadges()
            if !badges.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ValleySectionTitle(title: copy.text("Your wish", "Dein Wunsch"))
                    RouteWishBadgesView(badges: badges, copy: copy)
                }
            }
            if !trailStations.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ValleySectionTitle(title: copy.text("Along the way", "Unterwegs"),
                                       trailing: copy.text("Map", "Karte"),
                                       trailingAction: { routeMapSelection = RouteMapSelection(focusedStopID: nil) })
                    RouteTrailView(route: route, stations: trailStations, copy: copy, photoService: photoService) { station in
                        routeMapSelection = switch station {
                        case let .stop(stop): RouteMapSelection(focusedStopID: stop.opensMap ? stop.id : nil)
                        case let .highlight(.place(place, _, _)): RouteMapSelection(focusedStopID: place.id)
                        case let .highlight(.stretch(stretch)):
                            RouteMapSelection(part: RouteDetailInsights.range(of: stretch, on: route.path), focusedStopID: nil)
                        }
                    }
                }
            }
            if let characteristics = route.verifiedCharacteristics {
                RouteGroundView(characteristics: characteristics, copy: copy)
            }
            if let count = route.hikingDayCount {
                HikingStageList(stages: stages, count: count, copy: copy, open: { stage in
                    routeMapSelection = RouteMapSelection(stage: stage, focusedStopID: nil)
                }, onNight: onNight)
            } else if route.days.count > 1 { dayByDay }
        }
    }

    /// The nights of a tour have their own places to sleep. What was found elsewhere along
    /// the way still counts, but a search that failed says nothing next to them.
    private var showsStaysAlongTheWay: Bool {
        if route.routeStays?.candidates.isEmpty == false { return true }
        guard route.routeStays != nil || route.days.count > 1 || route.hikingDayCount != nil else { return false }
        return !stages.contains { $0.town?.stays?.isEmpty == false }
    }

    private var planningSections: some View {
        VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 12) {
                ValleySectionTitle(title: copy.text("Before you go", "Bevor du losgehst"),
                                   trailing: copy.text("Get ready", "Bereit machen"), trailingAction: { getsReady = true })
                RouteBeforeYouGoSection(
                    route: route, copy: copy,
                    showsWeather: TrailMindBackendConfiguration.routeWeatherEnabled(),
                    forecast: currentTripForecast,
                    conditions: currentConditions,
                    showsConditionsCheck: !route.dynamicResearchStops.isEmpty || route.localConditions != nil,
                    daylight: daylightSummary,
                    packing: appModel.packingInput(for: route),
                    onPack: { getsReady = true },
                    // Each day has its own weather, and the next page shows them all.
                    onWeather: { if stages.isEmpty { showsWeather = true } else { getsReady = true } },
                    onConditions: { showsConditions = true })
                    .id(route.id)
            }
            if showsStaysAlongTheWay {
                RouteStaysView(evidence: route.routeStays)
            }
            VStack(alignment: .leading, spacing: 14) {
                detailsRow
                footer
                exportCleanupNotice
                if case let .routed(evidence) = route.provenance, evidence.provider != .graphHopper {
                    VStack(alignment: .leading, spacing: 6) {
                        if evidence.provider == .openRouteService {
                            Text("© [openrouteservice](https://openrouteservice.org/) by HeiGIT · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)")
                        } else {
                            Text("[Powered by Geoapify](https://www.geoapify.com/)")
                        }
                        Text("© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)")
                    }
                    .font(.footnote)
                    .tint(theme.ink)
                }
            }
            if premiumAccess.canOfferPremium(after: route) {
                PremiumInvitationView(route: route)
            }
        }
    }

    @ViewBuilder
    private var notices: some View {
        let isBlocked = currentConditions?.blockingNoticeIds.isEmpty == false
        let webResearchUnavailable = route.dynamicWebResearchStatus == .unavailable
        if presentation.verificationTitle != nil || route.researchVariant != nil ||
            route.hikingTripComparison != nil || isBlocked || webResearchUnavailable {
            VStack(alignment: .leading, spacing: 12) {
                verificationNotice
                ResearchRouteComparisonNotice(route: route)
                    .foregroundStyle(theme.onBrandPrimary)
                if webResearchUnavailable {
                    RouteWebResearchUnavailableNotice(route: route)
                }
                if isBlocked {
                    Button { showsConditions = true } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill").font(.title3)
                            Text(copy.text("A reported restriction affects this route. Review the notice before setting off.",
                                           "Eine gemeldete Sperrung betrifft diese Route. Sieh dir den Hinweis vor dem Start an."))
                                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                        }
                        .foregroundStyle(Color(red: 0.24, green: 0.16, blue: 0.02))
                        .padding(14)
                        .wanderfulSticker(Color(red: 1, green: 0.86, blue: 0.45), cornerRadius: 18)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("route.conditions.blocking")
                }
            }
        }
    }

    private var dayByDay: some View {
        VStack(alignment: .leading, spacing: 12) {
            ValleySectionTitle(title: copy.text("Day by day", "Tag für Tag"))
            VStack(spacing: 0) {
                ForEach(route.days) { day in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(copy.text("DAY \(day.dayNumber)", "TAG \(day.dayNumber)"))
                                .font(.caption.weight(.heavy)).tracking(1)
                            Spacer()
                            Text("\(copy.distance(day.distanceKilometers)) · +\(day.elevationGainMeters) m")
                                .font(.caption.weight(.bold))
                        }
                        .opacity(0.85)
                        Text(day.title).font(.wanderfulRowTitle)
                        Text(day.summary).font(.subheadline).opacity(0.88)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    if day.id != route.days.last?.id {
                        Divider().overlay(.white.opacity(0.16)).padding(.leading, 14)
                    }
                }
            }
            .valleyGroup()
        }
    }

    private var detailsRow: some View {
        Button { showsDetailsSources = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "info.circle").font(.headline)
                VStack(alignment: .leading, spacing: 2) {
                    Text(copy.text("Details & sources", "Details & Quellen"))
                        .font(.wanderfulRowTitle)
                    Text(copy.text("Paths, evidence, stop sources and limits", "Wege, Belege, Quellen der Stopps und Grenzen"))
                        .font(.caption.weight(.semibold)).opacity(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.75)
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(minHeight: 56)
            .valleyGroup()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("route.detailsSources")
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if route.dynamicRouteOutcome != nil {
                Text(copy.summary)
                    .accessibilityIdentifier("route.quality.summary")
            }
            Text(copy.text("Planning aid: check weather, local rules, trail conditions and water availability before starting.",
                           "Planungshilfe: Prüfe vor dem Start Wetter, lokale Regeln, Wegzustand und Wasserversorgung."))
            if guidanceEligibility.isEligible {
                Label(Self.guidanceLocationNotice, systemImage: "location.fill")
                    .accessibilityIdentifier("route.guidancePermissionPurpose")
            }
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.8))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
    }

    // MARK: Sheets

    private func detailSheet<Content: View>(title: String, isPresented: Binding<Bool>,
                                           @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: TrailSpacing.section) { content() }
                    .padding(TrailSpacing.page)
            }
            .background(theme.field.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(copy.text("Done", "Fertig")) { isPresented.wrappedValue = false }
                }
            }
        }
        .environment(\.dynamicTypeSize, dynamicTypeSize)
    }

    @ViewBuilder
    private var detailsAndSources: some View {
        if let story = route.guideStory {
            RouteGuideStoryView(story: story, copy: copy)
        }
        if let coverage = route.wishCoverage, !coverage.items.isEmpty {
            RouteWishCoverageView(coverage: coverage, copy: copy)
        }
        planningContext
        if route.dynamicRouteOutcome != nil {
            VStack(alignment: .leading, spacing: 10) {
                Text(copy.summary).font(.subheadline)
                Text("Planning assessment — review before starting.").font(.caption).foregroundStyle(.secondary)
                ForEach(copy.outcomeDetails, id: \.self) { text in
                    Text(text).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
            .wanderfulCard()
        }
        routeEvidence
        verifiedRouteCharacteristics
        researchEvidenceSummary
        researchFit
        researchHighlights
        DynamicRouteEvidenceView(stops: route.dynamicResearchStops, explanation: nil,
                                 research: route.dynamicWebResearch, showsPhotos: false, onSelectStop: nil)
        if !route.highlights.isEmpty { highlights }
        researchLimitations
        safety
    }

    private var localConditionsCheck: some View {
        let consentCopy = OnlinePlanningConsentCopy(language: languageController.language)
        let buttonLabel: LocalizedStringKey = recheckTask == nil ? "Check local reports again" : "Checking local reports…"
        return VStack(alignment: .leading, spacing: 12) {
            RouteLocalConditionsView(conditions: currentConditions)
            DatePicker("Check for", selection: Binding(get: { tripStart ?? .now }, set: { tripStart = $0 }),
                       displayedComponents: [.date, .hourAndMinute])
                .disabled(recheckTask != nil)
                .accessibilityIdentifier("route.conditions.date")
            Text(consentCopy.recheckDisclosure)
                .font(.footnote)
                .accessibilityIdentifier("route.conditions.disclosure")
            Button {
                if OnlinePlanningConsent.isGranted() {
                    startReportCheck()
                } else {
                    showsReportPermission = true
                }
            } label: {
                Text(buttonLabel).frame(minHeight: 44).contentShape(.rect)
            }
            .disabled(recheckTask != nil)
            .accessibilityIdentifier("route.conditions.recheck")
            if let recheckError { Text(recheckError).font(.caption).foregroundStyle(.secondary) }
            if currentConditions?.blockingNoticeIds.isEmpty == false {
                Text("A reported restriction affects this route. Review the notice before setting off.").font(.subheadline.weight(.semibold))
            }
        }
        .sheet(isPresented: $showsReportPermission) {
            OnlinePlanningPermissionSheet(purpose: .localReports, onAllow: startReportCheck)
        }
        .onChange(of: onlinePlanningConsentVersion) { _, version in
            if !OnlinePlanningConsent.isGranted(storedVersion: version) { cancelReportCheck() }
        }
        .onDisappear(perform: cancelReportCheck)
    }

    private func startReportCheck() {
        guard recheckTask == nil, OnlinePlanningConsent.isGranted() else { return }
        let plannedStart = tripStart ?? .now
        recheckError = nil
        recheckTask = Task {
            defer { if !Task.isCancelled { recheckTask = nil } }
            do {
                guard let client = DynamicResearchPlanningClientFactory.makeDefault() else {
                    throw OutdoorAdventurePlanningClientFailure.unavailable
                }
                try client.validateConfiguration()
                let evidence = try await client.recheck(route: route, plannedStartAt: plannedStart)
                guard !Task.isCancelled, OnlinePlanningConsent.isGranted() else { return }
                checkedConditions = evidence
                if appModel.savedRoutes.isSaved(route) {
                    var updated = routeWithTripStart
                    updated.localConditions = evidence
                    await appModel.savedRoutes.updateSaved(updated)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, OnlinePlanningConsent.isGranted() else { return }
                recheckError = "The check could not be completed. Your route is unchanged. Try again when connected."
            }
        }
    }

    private func cancelReportCheck() {
        recheckTask?.cancel()
        recheckTask = nil
    }

    // MARK: Derived copy

    /// The guide story's opening, or a sentence built from the measured profile.
    private var buddyText: String? {
        if let opening = route.guideStory?.sections.first(where: { $0.kind == .start })?.text,
           !opening.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return opening
        }
        guard let landmarks = elevationLandmarks, landmarks.summitKilometers > 0.2 else { return nil }
        let summitKm = copy.number((landmarks.summitKilometers * 10).rounded() / 10)
        let summit = Int(landmarks.summitMeters.rounded()).formatted(.number.locale(languageController.language.locale)) + " m"
        if let climb = landmarks.steepestClimbStartKilometers {
            let climbKm = copy.number((climb * 10).rounded() / 10)
            return copy.text("Pace yourself: the steepest climb starts at km \(climbKm), and the highest point (\(summit)) comes at km \(summitKm).",
                             "Teil dir die Kraft ein: Ab km \(climbKm) geht's am steilsten bergauf, der höchste Punkt (\(summit)) kommt bei km \(summitKm).")
        }
        return copy.text("The highest point (\(summit)) comes at km \(summitKm).",
                         "Der höchste Punkt (\(summit)) kommt bei km \(summitKm).")
    }

    /// Sunset at the route start on the planned day, or today when no day is set.
    private var daylightSummary: RouteDaylightSummary? {
        guard let start = route.path.first else { return nil }
        let planned = tripStart ?? PlanningEvidenceDate.parse(currentConditions?.visitTime)
        let date = planned ?? .now
        guard let resolved = routeTimeZone, resolved.start == start else { return nil }
        let zone = resolved.zone
        guard let daylight = RouteDetailInsights.daylight(on: date, latitude: start.latitude, longitude: start.longitude,
                                                          timeZone: zone) else { return nil }
        var calendar = Calendar.current
        calendar.timeZone = zone
        var dayFormat = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
            .locale(languageController.language.locale)
        dayFormat.timeZone = zone
        var label = calendar.isDateInToday(date)
            ? copy.text("today", "heute")
            : date.formatted(dayFormat)
        if zone.secondsFromGMT(for: date) != TimeZone.current.secondsFromGMT(for: date) {
            label += copy.text(" · local time", " · Ortszeit")
        }
        return RouteDaylightSummary(daylight: daylight, dayLabel: label, timeZone: zone)
    }

    private func resolveRouteTimeZone() async {
        guard let start = route.path.first, routeTimeZone?.start != start else { return }
        routeTimeZone = nil
        #if DEBUG
        guard !ProcessInfo.processInfo.arguments.contains(UITestLaunchArguments.marker) else { return }
        #endif
        guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: start.latitude, longitude: start.longitude)),
              let zone = try? await request.mapItems.first?.timeZone,
              !Task.isCancelled else { return }
        routeTimeZone = (start, zone)
    }

    private var premiumPaywallBinding: Binding<PremiumPaywallPresentation?> {
        Binding(
            get: { premiumAccess.presentedPaywall },
            set: { premiumAccess.presentedPaywall = $0 }
        )
    }

    @ViewBuilder
    private var verificationNotice: some View {
        if let title = presentation.verificationTitle,
           let message = presentation.verificationMessage
        {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundStyle(theme.warning)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(theme.graphite)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.sand.opacity(0.68), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .accessibilityIdentifier("route.unverifiedNotice")
        }
    }

    @ViewBuilder
    private var verifiedRouteCharacteristics: some View {
        if route.isVerifiedRoutedResult,
           let characteristics = route.verifiedCharacteristics,
           characteristics.hasDisplayableData
        {
            VerifiedRouteCharacteristicsView(characteristics: characteristics)
        }
    }

    @ViewBuilder
    private var routeEvidence: some View {
        let items = detailEvidenceItems
        if !items.isEmpty {
            RouteQualityEvidenceSection(
                title: researchPresentation?.kind.isResearchGuided == true
                    ? "Route evidence"
                    : "Why this route",
                subtitle: researchPresentation?.kind.isResearchGuided == true
                    ? "Mapped route characteristics and known route-data limits."
                    : "Request fit, mapped route evidence and known data limits.",
                items: items,
                route: route
            )
        }
    }

    @ViewBuilder
    private var researchEvidenceSummary: some View {
        if let researchPresentation {
            RouteResearchEvidenceSummaryView(
                summary: researchPresentation.evidenceSummary
            )
        }
    }

    @ViewBuilder
    private var researchFit: some View {
        if let researchPresentation,
           researchPresentation.kind.isResearchGuided
        {
            WhyThisRouteFitsView(
                reasons: researchPresentation.fitReasons
            )
        }
    }

    @ViewBuilder
    private var researchHighlights: some View {
        if let researchPresentation,
           researchPresentation.kind.isResearchGuided
        {
            VerifiedResearchHighlightsView(
                highlights: researchPresentation.highlights
            )
        }
    }

    @ViewBuilder
    private var researchLimitations: some View {
        if let researchPresentation,
           researchPresentation.kind.isResearchGuided
        {
            RouteResearchLimitationsView(
                limitations: researchPresentation.limitations
            )
        }
    }

    private var detailEvidenceItems: [RouteQualityPresentationItem] {
        let limit = HikingRouteQualityPolicy.v1.maximumDetailExplanationCount
        var items = qualityPresentation.detailItems(limit: limit)

        if let limitation = qualityPresentation.limitations.first,
           !items.contains(where: { $0.role == .limitation })
        {
            if items.count == limit, !items.isEmpty {
                items.removeLast()
            }
            items.append(limitation)
        }
        return items
    }

    private var copy: RouteLocalizedCopy { RouteLocalizedCopy(route: route, language: languageController.language) }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let label = RouteAlternativeQuality.displayLabel(candidate: RouteAlternativeQuality.detailDisplayLabel(for: route), for: route) {
                Label(copy.comparison(label), systemImage: "star.fill")
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(WanderfulSticker.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .wanderfulSticker(WanderfulSticker.sun, cornerRadius: 12, lift: 2)
                    .accessibilityLabel(copy.text("Route comparison: ", "Routenvergleich: ") + copy.comparison(label))
            }
            Text(copy.headline)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            WrappingChipLayout(spacing: 8) {
                headerPill(copy.routeType, systemImage: route.routeType == .loop ? "arrow.triangle.2.circlepath" : "arrow.right")
                headerPill(copy.activity, systemImage: route.activity == .biking ? "bicycle" : route.activity == .trailRunning ? "figure.run" : "figure.hiking")
                if let locationLabel {
                    Text(locationLabel)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.vertical, 5)
                }
            }
        }
        .padding(.top, 4)
    }

    private func headerPill(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(.footnote, design: .rounded, weight: .heavy))
            .foregroundStyle(WanderfulSticker.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(WanderfulSticker.cream, in: Capsule())
            .overlay { Capsule().strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
    }

    private var locationLabel: String? {
        let value = route.location.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    #if DEBUG
    @ViewBuilder
    private var intentQA: some View {
        if let metadata = route.intentDebugMetadata {
            DisclosureGroup(isExpanded: $showIntentQA) {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(IntentDebugFormatter.rows(for: metadata)) { row in
                        HStack(alignment: .top, spacing: 10) {
                            Text(row.label)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(theme.secondaryText)
                                .frame(width: 132, alignment: .leading)
                            Text(row.value)
                                .font(.caption.monospaced())
                                .foregroundStyle(theme.graphite)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.top, 10)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: metadata.localFallbackUsed ? "arrow.uturn.backward.circle.fill" : "sparkles")
                        .foregroundStyle(theme.forest)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Intent QA")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(theme.graphite)
                        Text("\(IntentDebugFormatter.parserSourceLabel(metadata.intent.parserSource)) · \(metadata.localFallbackUsed ? "local fallback" : "primary parser")")
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                }
            }
            .trailCard()
        }
    }
    #endif

    private var highlights: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Why you’ll remember it")
            ForEach(route.highlights) { highlight in
                HStack(spacing: 14) {
                    Image(systemName: highlight.symbol)
                        .font(.headline)
                        .foregroundStyle(theme.forest)
                        .frame(width: 42, height: 42)
                        .background(theme.mossSoft.opacity(0.7), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(highlight.title)
                            .font(.subheadline.weight(.bold))
                        Text(highlight.subtitle)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                }
            }
        }
        .trailCard()
    }

    @ViewBuilder
    private var planningContext: some View {
        if let metadata = route.planningMetadata, !metadata.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: copy.text("Your request", "Deine Anfrage"), subtitle: copy.text("What the mapped route matches", "Was die kartierte Route erfüllt"))
                requestRow(title: copy.text("Activity & route type", "Aktivität & Routenart"), result: "\(copy.activity) · \(copy.routeType)",
                    matched: route.isVerifiedRoutedResult && metadata.activityType == route.activity && metadata.routeType == route.routeType)
                if let distance = metadata.requestedDistanceKm {
                    Divider()
                    requestRow(title: copy.text("About ", "Ca. ") + copy.distance(distance), result: copy.distance, matched: route.isVerifiedRoutedResult && metadata.distanceFit(actualDistanceKm: route.distanceKilometers) == .withinTolerance)
                }
                if let minutes = metadata.targetDurationMinutes, route.durationHours.isFinite, (0...8_760).contains(route.durationHours) {
                    Divider()
                    requestRow(title: copy.text("About ", "Ca. ") + RouteDisplayFormat.duration(seconds: Double(minutes) * 60, language: languageController.language), result: copy.duration,
                        matched: route.isVerifiedRoutedResult && metadata.durationFit(actualDurationMinutes: Int((route.durationHours * 60).rounded())) == .withinTolerance)
                }
                if let difficulty = metadata.requestedDifficultySummary {
                    requestedWish(difficulty)
                }
                ForEach(metadata.desiredFeatures, id: \.self) { feature in requestedWish(feature.label) }
                if let shaping = metadata.routeShapingSummary, !shaping.isEmpty { RouteShapingSummaryView(summary: shaping) }
                if case .singleRoute = metadata.loopSearchOutcome {
                    Text("Wanderful found one distinct loop for this start and distance. A nearby trailhead or different distance may yield alternatives.")
                        .font(.caption).foregroundStyle(theme.inkSecondary)
                }
            }
            .wanderfulCard()
        }
    }

    private func requestRow(title: String, result: String, matched: Bool) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            Image(systemName: matched ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(matched ? theme.meadowText : theme.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(result).font(.subheadline).foregroundStyle(theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(matched ? copy.text("Matched", "Passend") : copy.text("Review the measured result", "Gemessenes Ergebnis prüfen"))
    }

    private func requestedWish(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(copy.text("Requested · not verified", "Angefragt · nicht bestätigt"))
                .font(.caption).foregroundStyle(theme.inkSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.sand.opacity(0.3), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(theme.warning.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
        .accessibilityElement(children: .combine)
    }

    private var safety: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                WanderfulMascot().frame(width: 44, height: 55)
                VStack(alignment: .leading, spacing: 6) {
                    SectionHeader(title: copy.text("Before you go", "Bevor du losgehst"))
                    Text(copy.text("Routes are planning aids. Check weather, local rules, trail conditions and water availability.", "Routen sind Planungshilfen. Prüfe Wetter, lokale Regeln, Wegzustand und Wasserversorgung."))
                        .font(.subheadline).foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(route.safetyNotes) { note in SafetyNoteCard(note: note) }
        }
        .wanderfulCard()
    }

    private var export: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: beginExport) {
                Group {
                    if exportFlow.isPreparing {
                        ProgressView()
                    } else {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                    .font(.headline)
                    .foregroundStyle(WanderfulSticker.ink)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 56)
                    .wanderfulSticker(WanderfulSticker.cream, cornerRadius: 20, lift: 4)
            }
            .buttonStyle(.plain)
            .disabled(exportFlow.isPreparing || exportFlow.activeExport != nil)
            .accessibilityLabel("Export GPX")
            .accessibilityValue(
                exportFlow.isPreparing
                    ? "Preparing GPX"
                    : (
                        exportFlow.hasPendingCleanup
                            ? "Temporary file cleanup required"
                            : (exportFlow.activeExport == nil ? "Ready" : "Sharing GPX")
                    )
            )
            .accessibilityIdentifier("route.exportGPX")


        }
        .task(id: exportFlow.isPreparing) {
            await prepareExportIfNeeded()
        }
        .alert(
            "Couldn’t Export GPX",
            isPresented: Binding(
                get: { exportFlow.errorMessage != nil },
                set: { if !$0 { exportFlow.dismissError() } }
            )
        ) {
            if exportFlow.hasPendingCleanup {
                Button("Retry Cleanup") { requestCleanupRetry() }
                    .accessibilityIdentifier("route.exportCleanup.alertRetry")
                Button("Later", role: .cancel) { exportFlow.dismissError() }
                    .accessibilityIdentifier("route.exportError.dismiss")
            } else {
                Button("Dismiss", role: .cancel) { exportFlow.dismissError() }
                    .accessibilityIdentifier("route.exportError.dismiss")
            }
        } message: {
            Text(exportFlow.errorMessage ?? "Please try again.")
                .accessibilityIdentifier("route.exportError")
        }
    }

    @ViewBuilder
    private var exportCleanupNotice: some View {
            if let cleanupMessage = exportFlow.cleanupPendingMessage {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundStyle(theme.warning)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(cleanupMessage)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            requestCleanupRetry()
                        } label: {
                            if exportFlow.isCleanupRetrying {
                                Label("Retrying cleanup", systemImage: "arrow.triangle.2.circlepath")
                            } else {
                                Label("Retry cleanup", systemImage: "trash.slash")
                            }
                        }
                        .font(.caption.weight(.bold))
                        .disabled(exportFlow.isCleanupRetrying)
                        .accessibilityIdentifier("route.exportCleanup.retry")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.sand.opacity(0.68), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityIdentifier("route.exportCleanup.pending")
            }
    }

    private var presentedExportBinding: Binding<PreparedGPXExport?> {
        Binding(
            get: { exportFlow.presentedExport },
            set: { newValue in
                if newValue == nil {
                    exportFlow.didDismissShareSheet()
                }
            }
        )
    }

    private func beginExport() {
        _ = exportFlow.begin()
    }

    @MainActor
    private func prepareExportIfNeeded() async {
        guard exportFlow.isPreparing else { return }
        await Task.yield()
        guard !Task.isCancelled else {
            exportFlow.cancelPreparation()
            return
        }

        do {
            let export = try await gpxService.prepareExport(route: route)
            guard !Task.isCancelled, exportFlow.didPrepare(export) else {
                await recoverCancelledExport(export)
                return
            }
        } catch let cleanupRequired as GPXCleanupRequiredError {
            await recoverCleanupRequired(cleanupRequired)
        } catch is CancellationError {
            exportFlow.cancelPreparation()
        } catch {
            guard !Task.isCancelled else {
                exportFlow.cancelPreparation()
                return
            }
            exportFlow.didFail(error)
        }
    }

    private func finishSharing(_ export: PreparedGPXExport, outcome: GPXShareOutcome) {
        guard let context = exportFlow.beginFinishingSharing(export, outcome: outcome) else {
            return
        }
        startCleanup(context)
    }

    private func finishSharingAfterSheetTeardown(exportID: UUID) {
        guard let context = exportFlow.beginFinishingDismissedShare(exportID: exportID) else {
            return
        }
        startCleanup(context)
    }

    private func startCleanup(_ context: GPXCleanupContext) {
        Task { @MainActor in
            let cleanupSucceeded = await gpxService.cleanup(context.export)
            guard exportFlow.finishCleanup(context, succeeded: cleanupSucceeded) else { return }
            if !cleanupSucceeded {
                await retryPendingCleanup()
            }
        }
    }

    @MainActor
    private func recoverCancelledExport(_ export: PreparedGPXExport) async {
        let context = GPXCleanupContext(
            export: export,
            completionErrorMessage: nil,
            cleanupFailureMessage: "Wanderful could not remove the cancelled temporary GPX file. Retry cleanup before exporting again."
        )
        exportFlow.requireCleanup(context)
        await retryPendingCleanup()
    }

    @MainActor
    private func recoverCleanupRequired(_ error: GPXCleanupRequiredError) async {
        let context = GPXCleanupContext(
            export: error.export,
            completionErrorMessage: error.primaryError.map {
                GPXExportError.userMessage(for: $0)
            },
            cleanupFailureMessage: GPXExportError.userMessage(for: error)
        )
        exportFlow.requireCleanup(context)
        await retryPendingCleanup()
    }

    private func requestCleanupRetry() {
        Task { @MainActor in
            await retryPendingCleanup()
        }
    }

    @MainActor
    private func retryPendingCleanup() async {
        guard let context = exportFlow.beginCleanupRetry() else { return }
        let cleanupSucceeded = await gpxService.cleanup(context.export)
        _ = exportFlow.finishCleanup(context, succeeded: cleanupSucceeded)
    }
}

nonisolated protocol GPXMainActorDispatching: Sendable {
    func dispatch(_ operation: @escaping @MainActor @Sendable () -> Void)
}

nonisolated struct GPXTaskMainActorDispatcher: GPXMainActorDispatching {
    func dispatch(_ operation: @escaping @MainActor @Sendable () -> Void) {
        Task { @MainActor in
            operation()
        }
    }
}

@MainActor
private final class GPXShareLifecycleCallbacks {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    let onComplete: @MainActor (GPXShareOutcome) -> Void
    let onTeardown: @MainActor (UUID) -> Void

    init(
        onComplete: @escaping @MainActor (GPXShareOutcome) -> Void,
        onTeardown: @escaping @MainActor (UUID) -> Void
    ) {
        self.onComplete = onComplete
        self.onTeardown = onTeardown
    }
}

nonisolated final class GPXShareLifecycleCoordinator: @unchecked Sendable {
    let exportID: UUID

    private let lock = NSLock()
    private let callbacks: GPXShareLifecycleCallbacks
    private let dispatcher: any GPXMainActorDispatching
    private var isResolved = false

    @MainActor
    init(
        exportID: UUID,
        onComplete: @escaping @MainActor (GPXShareOutcome) -> Void,
        onTeardown: @escaping @MainActor (UUID) -> Void,
        dispatcher: any GPXMainActorDispatching = GPXTaskMainActorDispatcher()
    ) {
        self.exportID = exportID
        self.callbacks = GPXShareLifecycleCallbacks(
            onComplete: onComplete,
            onTeardown: onTeardown
        )
        self.dispatcher = dispatcher
    }

    func receiveCompletion(_ outcome: GPXShareOutcome) {
        guard claimResolution() else { return }
        let callbacks = callbacks
        dispatcher.dispatch {
            callbacks.onComplete(outcome)
        }
    }

    func tearDown() {
        guard claimResolution() else { return }
        let callbacks = callbacks
        let exportID = exportID
        dispatcher.dispatch {
            callbacks.onTeardown(exportID)
        }
    }

    private func claimResolution() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isResolved else { return false }
        isResolved = true
        return true
    }
}

private struct GPXActivityView: UIViewControllerRepresentable {
    let export: PreparedGPXExport
    let onComplete: @MainActor (GPXShareOutcome) -> Void
    let onTeardown: @MainActor (UUID) -> Void

    func makeCoordinator() -> GPXShareLifecycleCoordinator {
        GPXShareLifecycleCoordinator(
            exportID: export.id,
            onComplete: onComplete,
            onTeardown: onTeardown
        )
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let itemProvider = NSItemProvider()
        itemProvider.suggestedName = export.filename
        itemProvider.registerFileRepresentation(
            for: export.contentType,
            visibility: .all,
            openInPlace: false
        ) { completion in
            completion(export.fileURL, false, nil)
            return nil
        }

        let items = UIActivityItemsConfiguration(itemProviders: [itemProvider])
        let controller = UIActivityViewController(activityItemsConfiguration: items)
        let lifecycleCoordinator = context.coordinator
        controller.completionWithItemsHandler = { _, completed, _, activityError in
            let outcome: GPXShareOutcome
            if activityError != nil {
                outcome = .failed
            } else {
                outcome = completed ? .completed : .cancelled
            }
            lifecycleCoordinator.receiveCompletion(outcome)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}

    static func dismantleUIViewController(
        _ uiViewController: UIActivityViewController,
        coordinator: GPXShareLifecycleCoordinator
    ) {
        coordinator.tearDown()
    }
}

private struct RouteQualityEvidenceSection: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController

    let title: String
    let subtitle: String
    let items: [RouteQualityPresentationItem]
    let route: TrailRoute

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(
                title: title,
                subtitle: subtitle
            )
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ForEach(items) { item in
                evidenceRow(item)
            }
        }
        .trailCard()
        .accessibilityIdentifier("route.qualityEvidence")
    }

    private func evidenceRow(_ item: RouteQualityPresentationItem) -> some View {
        let presentation = RouteLocalizedCopy(route: route, language: languageController.language)
        let copy = presentation.evidence(item)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(itemColor(item.role))
                .frame(width: 30, height: 30)
                .background(
                    itemBackground(item.role),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(presentation.role(item.role).uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.5)
                    .foregroundStyle(itemColor(item.role))

                Text(copy.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.graphite)
                    .fixedSize(horizontal: false, vertical: true)

                if let detail = copy.detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(
            item.role == .limitation
                ? theme.sand.opacity(0.52)
                : theme.warmWhite.opacity(0.72),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.accessibilityLabel)
        .accessibilityIdentifier("route.qualityEvidence.\(item.code.rawValue)")
    }

    private func itemColor(_ role: RouteQualityExplanationRole) -> Color {
        role == .limitation ? theme.warning : theme.forest
    }

    private func itemBackground(_ role: RouteQualityExplanationRole) -> Color {
        role == .limitation
            ? theme.sand.opacity(0.86)
            : theme.mossSoft.opacity(0.58)
    }
}

private struct PlanningChip: View {
    @Environment(TrailTheme.self) private var theme

    let label: String
    let symbol: String

    var body: some View {
        Label(label, systemImage: symbol)
            .font(.caption.weight(.bold))
            .foregroundStyle(theme.forest)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(theme.mossSoft.opacity(0.62), in: Capsule())
    }
}

private struct RouteShapingSummaryView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController

    let summary: RouteShapingSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !summary.applied.isEmpty {
                preferenceRow(
                    title: "Applied to routing",
                    preferences: summary.applied,
                    symbol: "checkmark.circle.fill",
                    color: theme.forest
                )
            }
            if !summary.requestedOnly.isEmpty {
                preferenceRow(
                    title: "Requested only",
                    preferences: summary.requestedOnly,
                    symbol: "info.circle.fill",
                    color: theme.secondaryText
                )
            }
        }
    }

    private func preferenceRow(
        title: LocalizedStringKey,
        preferences: [RouteShapingPreference],
        symbol: String,
        color: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(color)
            let names = preferences.map { RouteLocalizedCopy.shapingPreference($0, language: languageController.language) }
            Text("\(Text(title)): \(names.joined(separator: ", "))")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct VerifiedRouteCharacteristicsView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let characteristics: VerifiedRouteCharacteristics

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(
                title: "Mapped route characteristics",
                subtitle: "Surface, road and technical classifications returned for mapped route segments; coverage can be incomplete."
            )
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if characteristics.hasDisplayableSurfaceData {
                surfaceBar
                surfaceLegendLayout {
                    if let unpavedRatio = characteristics.unpavedRatio {
                        legendItem(
                            label: "Unpaved",
                            value: percentLabel(unpavedRatio),
                            color: theme.forest
                        )
                    }
                    if let pavedRatio = characteristics.pavedRatio {
                        legendItem(
                            label: "Paved",
                            value: percentLabel(pavedRatio),
                            color: theme.moss
                        )
                    }
                    if let unknownRatio = characteristics.unknownSurfaceRatio, unknownRatio >= 0.01 {
                        legendItem(
                            label: "Unknown",
                            value: percentLabel(unknownRatio),
                            color: theme.secondaryText.opacity(0.45)
                        )
                    }
                }
            }

            if let pathAndTrackRatio = characteristics.pathAndTrackRatio {
                factRow(
                    title: "Paths and tracks",
                    value: percentLabel(pathAndTrackRatio),
                    symbol: "point.bottomleft.forward.to.point.topright.scurvepath"
                )
            }

            if let majorRoadRatio = characteristics.majorRoadRatio {
                factRow(
                    title: "Major roads",
                    value: percentLabel(majorRoadRatio),
                    symbol: "road.lanes"
                )
            }

            if characteristics.mountainHikingDistanceMeters > 0 {
                factRow(
                    title: "Mapped mountain-hiking sections",
                    value: mappedDistanceLabel(characteristics.mountainHikingDistanceMeters),
                    symbol: "mountain.2.fill"
                )
            }

            Text(coverageSummary)
                .font(.footnote)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .trailCard()
    }

    private var surfaceBar: some View {
        GeometryReader { proxy in
            let pavedWidth = proxy.size.width * (characteristics.pavedRatio ?? 0)
            let unpavedWidth = proxy.size.width * (characteristics.unpavedRatio ?? 0)
            let unknownWidth = max(0, proxy.size.width - pavedWidth - unpavedWidth)

            HStack(spacing: 0) {
                Rectangle()
                    .fill(theme.forest)
                    .frame(width: unpavedWidth)
                Rectangle()
                    .fill(theme.moss)
                    .frame(width: pavedWidth)
                Rectangle()
                    .fill(theme.secondaryText.opacity(0.25))
                    .frame(width: unknownWidth)
            }
            .clipShape(Capsule())
        }
        .frame(height: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(surfaceAccessibilityLabel)
    }

    private func legendItem(label: LocalizedStringKey, value: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.graphite)
                Text(label)
                    .font(.footnote)
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(label)): \(value)"))
    }

    private func factRow(title: LocalizedStringKey, value: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(theme.forest)
                .frame(width: 28, height: 28)
                .background(theme.mossSoft.opacity(0.62), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.graphite)
                    .fixedSize(horizontal: false, vertical: true)
                Text(value)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(title)): \(value)"))
    }

    private var surfaceLegendLayout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            return AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        }
        return AnyLayout(HStackLayout(spacing: 18))
    }

    private var surfaceAccessibilityLabel: String {
        let unknown = characteristics.unknownSurfaceRatio ?? 0
        return "Mapped surface. \(percentLabel(characteristics.unpavedRatio ?? 0)) unpaved, \(percentLabel(characteristics.pavedRatio ?? 0)) paved, \(percentLabel(unknown)) unknown. Surface classifications cover \(percentLabel(characteristics.surfaceCoverageRatio)) of the route."
    }

    private var coverageSummary: String {
        var values: [String] = []
        if characteristics.surfaceCoverageMeters > 0 {
            values.append("surface \(percentLabel(characteristics.surfaceCoverageRatio))")
        }
        if characteristics.roadClassCoverageMeters > 0 {
            values.append("road class \(percentLabel(characteristics.roadClassCoverageRatio))")
        }
        if characteristics.hikeRatingCoverageMeters > 0 {
            values.append("technical classification \(percentLabel(characteristics.hikeRatingCoverageRatio))")
        }
        return "Mapped-data coverage: \(values.joined(separator: ", ")). Uncovered sections remain unknown."
    }

    private func mappedDistanceLabel(_ distanceMeters: Double) -> String {
        if distanceMeters < 1_000 {
            return "\(Int(distanceMeters.rounded()).formatted()) m mapped"
        }
        let distanceKilometers = distanceMeters / 1_000
        return "\(distanceKilometers.formatted(.number.precision(.fractionLength(1)))) km mapped"
    }

    private func percentLabel(_ ratio: Double) -> String {
        "\(Int((ratio * 100).rounded()))%"
    }
}

struct RouteStatsRow: View {
    @Environment(AppLanguageController.self) private var languageController
    let route: TrailRoute

    var body: some View {
        let copy = RouteLocalizedCopy(route: route, language: languageController.language)
        HStack(spacing: 8) {
            StatPill(value: copy.distance, label: "Distance", symbol: "point.bottomleft.forward.to.point.topright.scurvepath")
            StatPill(value: copy.climb, label: "Elevation", symbol: "mountain.2.fill")
            StatPill(value: copy.duration, label: "Duration", symbol: "clock.fill")
            StatPill(value: copy.routeType, label: "Type", symbol: "arrow.trianglehead.2.clockwise.rotate.90")
        }
        .trailCard()
    }
}

private struct RouteMapSelection: Identifiable {
    var stage: HikingStage? = nil
    var part: ClosedRange<Int>? = nil
    let id = UUID()
    let focusedStopID: String?
}
