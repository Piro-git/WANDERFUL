import MapKit
import SwiftUI
import UIKit

struct RouteGuidanceView: View {
    @Environment(AppLanguageController.self) private var languageController
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Namespace private var mapScope
    @State private var model: RouteGuidanceModel
    @State private var cameraPosition: MapCameraPosition
    @State private var showEndConfirmation = false
    @State private var showOfflinePreparation = false
    @State private var connectivity = RouteGuidanceConnectivity()

    /// The tour this is one day of. Saving for offline use always keeps all of it.
    private let tour: TrailRoute?

    init(route: TrailRoute, of tour: TrailRoute? = nil, dependencies: RouteGuidanceDependencies) {
        self.tour = tour
        _model = State(
            initialValue: RouteGuidanceModel(
                route: route,
                dependencies: dependencies
            )
        )
        let geometry = RouteThumbnailService.shared.geometry(for: route)
        _cameraPosition = State(
            initialValue: .region(DefaultMapService.region(for: geometry.bounds))
        )
    }

    var body: some View {
        GeometryReader { proxy in
            guidanceMap
                .overlay(alignment: .trailing) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        MapCompass(scope: mapScope)
                            .frame(width: 44, height: 44)
                            .contentShape(.circle)
                            .padding(.trailing, 14)
                    }
                }
                // MapKit needs both insets to center the position between the
                // instructions and card, and keep its legal link reachable.
                .safeAreaInset(edge: .top, spacing: 0) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 10) {
                            topStatusBar
                            if showsReliableInstruction {
                                ViewThatFits(in: .vertical) {
                                    nextInstruction
                                    ScrollView { nextInstruction }
                                }
                                .frame(maxHeight: proxy.size.height * 0.22, alignment: .top)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    guidanceCard
                        .frame(maxHeight: proxy.size.height * 0.62, alignment: .bottom)
                }
        }
        .background(theme.sand)
        .task {
            connectivity.start()
            await model.start()
        }
        .onChange(of: languageController.language, initial: true) { _, language in
            model.interfaceLanguage = language
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                model.appDidEnterBackground()
            } else if newPhase == .active {
                Task { await model.appDidBecomeActive() }
            }
        }
        .onChange(of: model.latestLocation?.coordinate) { _, coordinate in
            guard let coordinate else { return }
            recenter(on: coordinate)
        }
        .onDisappear {
            connectivity.stop()
            model.shutdown()
        }
        .sheet(isPresented: $showOfflinePreparation) {
            RouteOfflinePreparationView(route: tour ?? model.route, savedRoutes: appModel.savedRoutes)
        }
        .alert("End Route Guidance?", isPresented: $showEndConfirmation) {
            Button("Keep Guiding", role: .cancel) {}
            Button("End Route", role: .destructive) {
                model.end()
            }
            .accessibilityIdentifier("guidance.end.confirm")
        } message: {
            Text("Your current guidance session will stop. Wanderful does not save a location track.")
        }
    }

    private var guidanceMap: some View {
        // MapKit resolves a localized key against the device language.
        let copy = RouteLocalizedCopy(route: model.route, language: languageController.language)
        return Map(
            position: $cameraPosition,
            interactionModes: [.pan, .zoom, .rotate],
            scope: mapScope
        ) {
            MapPolyline(coordinates: routeCoordinates)
                .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            MapPolyline(coordinates: routeCoordinates)
                .stroke(
                    theme.forest,
                    style: StrokeStyle(
                        lineWidth: colorSchemeContrast == .increased ? 8 : 6,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )

            if let start = routeCoordinates.first {
                Marker("Start", systemImage: "figure.hiking", coordinate: start)
                    .tint(theme.brandFill)
            }
            if let finish = routeCoordinates.last {
                Marker(copy.text("Finish", "Ziel"), systemImage: "flag.checkered", coordinate: finish)
                    .tint(theme.warning)
            }

            if let location = model.latestLocation {
                let coordinate = mapCoordinate(location.coordinate)
                MapCircle(
                    center: coordinate,
                    radius: max(location.horizontalAccuracyMeters, 8)
                )
                .foregroundStyle(Color.blue.opacity(0.14))
                .stroke(Color.blue.opacity(0.46), lineWidth: 1)

                Annotation(copy.text("Your position", "Dein Standort"), coordinate: coordinate) {
                    ZStack {
                        Circle()
                            .fill(.white)
                            .frame(width: 25, height: 25)
                            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                        Circle()
                            .fill(Color.blue)
                            .frame(width: 15, height: 15)
                    }
                    .accessibilityHidden(true)
                }
            }
        }
        .mapStyle(
            .standard(
                elevation: .realistic,
                emphasis: .muted,
                pointsOfInterest: .excludingAll
            )
        )
        .mapControls {
            MapScaleView()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Route Guidance map")
        .accessibilityValue(model.mapAccessibilitySummary)
        .accessibilityHint("Use the guidance summary and controls below as an accessible alternative to the map.")
        .accessibilityIdentifier("guidance.mapSummary")
    }

    private var topStatusBar: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Label("Route Guidance", systemImage: "location.north.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(theme.graphite)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("guidance.screen")

            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }

            Label(statusLabel, systemImage: statusSymbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(statusColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .accessibilityIdentifier("guidance.status")
        }
        .padding(12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
    }

    @ViewBuilder
    private var guidanceCard: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView {
                    guidanceCardContent
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                guidanceCardContent
            }
        }
        .background(
            theme.surface.opacity(colorSchemeContrast == .increased ? 1 : 0.97),
            in: UnevenRoundedRectangle(
                topLeadingRadius: 28,
                topTrailingRadius: 28
            )
        )
        .overlay(alignment: .top) {
            Capsule()
                .fill(theme.secondaryText.opacity(0.25))
                .frame(width: 38, height: 5)
                .padding(.top, 8)
                .accessibilityHidden(true)
        }
        .shadow(color: .black.opacity(0.16), radius: 22, y: -5)
    }

    private var guidanceCardContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if dynamicTypeSize.isAccessibilitySize {
                topStatusBar
            }
            switch model.phase {
            case .starting:
                startingContent
            case .guiding, .paused:
                activeContent
            case .completed:
                terminalContent(
                    title: "Route complete",
                    message: "You’ve reached the mapped finish. Check your surroundings and local signs before moving on.",
                    symbol: "checkmark.circle.fill",
                    color: theme.forest
                )
            case .ended:
                terminalContent(
                    title: "Route Guidance ended",
                    message: "Location updates have stopped and no track was saved.",
                    symbol: "stop.circle.fill",
                    color: theme.secondaryText
                )
            case let .blocked(reason):
                blockedContent(reason)
            case let .failed(message):
                failedContent(message)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var startingContent: some View {
        HStack(alignment: .top, spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(theme.forest)
            VStack(alignment: .leading, spacing: 6) {
                Text("Starting Route Guidance")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(theme.graphite)
                Text("Waiting for When In Use permission and a precise location.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("guidance.starting")
    }

    private var activeContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if dynamicTypeSize.isAccessibilitySize {
                // The whole card already scrolls at accessibility sizes.
                activeDetails
            } else {
                ViewThatFits(in: .vertical) {
                    activeDetails.fixedSize(horizontal: false, vertical: true)
                    ScrollView { activeDetails }
                        .scrollBounceBehavior(.basedOnSize)
                }
            }

            safetyLine.layoutPriority(1)
            activeControls.layoutPriority(1)
        }
    }

    private var activeDetails: some View {
        VStack(alignment: .leading, spacing: 16) {
            if case .paused(.appBackgrounded) = model.phase {
                infoBanner(
                    title: "Guidance paused",
                    message: "Return to the app and tap Resume to start location updates.",
                    symbol: "pause.circle.fill",
                    color: theme.moss
                )
            }

            if let snapshot = model.snapshot,
               case let .offRoute(distanceMeters) = snapshot.adherence
            {
                offRouteWarning(distanceMeters: distanceMeters)
            }

            if model.isLocationDelayed {
                infoBanner(
                    title: "Location signal delayed",
                    message: "Progress is waiting for a fresh reading. Check the mapped line, trail signs, and your surroundings.",
                    symbol: "location.slash.fill",
                    color: theme.warning
                )
            }

            if connectivity.status == .unavailable {
                infoBanner(
                    title: "No network connection",
                    message: "GPS can follow this route, but the basemap is not downloaded. No offline recalculation or AI planning is available.",
                    symbol: "wifi.slash", color: theme.warning,
                    identifier: "guidance.offline.noNetwork"
                )
            }
            Button { showOfflinePreparation = true } label: {
                Label("Offline preparation · maps not downloaded", systemImage: "internaldrive")
                    .font(.footnote.weight(.semibold))
            }
            .accessibilityIdentifier("guidance.offline.prepare")
            if dynamicTypeSize.isAccessibilitySize, showsReliableInstruction { nextInstruction }
            if model.snapshot == nil { locatingInstruction }
            if let progress = model.snapshot?.metrics.progressFraction { buddyProgress(progress) }
            metrics
        }
    }

    /// Never promote an old turn above a stale-location or off-route warning.
    private var showsReliableInstruction: Bool {
        guard model.phase == .guiding, !model.isLocationDelayed,
              let snapshot = model.snapshot else { return false }
        if case .onRoute = snapshot.adherence { return true }
        return false
    }

    private var nextInstruction: some View {
        HStack(alignment: .top, spacing: 16) {
            if let instruction = model.displayedInstruction {
                let sign = model.route.routeInstructions.first { $0.id == instruction.id }?.sign
                Image(systemName: RouteGuidanceVisuals.symbol(for: sign))
                    .font(.system(.largeTitle, weight: .bold))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    if let distance = model.nextInstructionDistanceLabel {
                        Text(distance)
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .monospacedDigit()
                    }
                    Text(instruction.text).font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let street = instruction.streetName, !instruction.text.localizedCaseInsensitiveContains(street) {
                        Text(street).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Follow the mapped route").font(.headline)
                    Text("No mapped routing instruction is available here. Check the map and local signs.")
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.brandFillBright, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: theme.cardShadow, radius: 14, y: 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("guidance.nextInstruction")
    }

    private var locatingInstruction: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Finding your position").font(.headline)
            Text("Waiting for a fresh, precise location before showing progress and mapped turns.")
                .font(.subheadline).foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func buddyProgress(_ fraction: Double) -> some View {
        let progress = fraction.isFinite ? min(max(fraction, 0), 1) : 0
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.field).frame(height: 8)
                Capsule().fill(theme.meadow)
                    .frame(width: proxy.size.width * progress, height: 8)
                WanderfulMascot()
                    .frame(width: 32, height: 38)
                    .padding(4)
                    .background(theme.surface, in: Circle())
                    .offset(x: min(max(proxy.size.width * progress - 20, 0), max(proxy.size.width - 40, 0)))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 46)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Route progress")
        .accessibilityValue(model.progressLabel)
        .accessibilityIdentifier("guidance.progress")
    }

    @ViewBuilder
    private var metrics: some View {
        let content = Group {
            metric(value: model.remainingDistanceLabel, label: "Remaining")
            metric(value: model.remainingTimeLabel, label: "Est. time")
            metric(value: model.progressLabel, label: "Progress")
        }
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) { content }
        } else {
            HStack(spacing: 10) { content }
        }
    }

    private func metric(value: String, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(theme.graphite)
                .fixedSize(horizontal: false, vertical: true)
            Text(label)
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(label)): \(value)"))
    }

    private var safetyLine: some View {
        Label(
            "Guidance aid only. Conditions can change—check signs, weather, trail conditions, and local rules.",
            systemImage: "exclamationmark.shield.fill"
        )
        .font(.footnote)
        .foregroundStyle(theme.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("guidance.safety")
    }

    @ViewBuilder
    private var activeControls: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                primaryGuidanceControl
                recenterControl
                endControl
            }
        } else {
            HStack(spacing: 10) {
                primaryGuidanceControl
                recenterControl
                endControl
            }
            .labelStyle(GuidanceControlLabelStyle())
        }
    }

    private var primaryGuidanceControl: some View {
        Button {
            if model.phase == .guiding {
                model.pause()
            } else {
                model.resume()
            }
        } label: {
            Label(
                model.phase == .guiding ? "Pause" : "Resume",
                systemImage: model.phase == .guiding
                    ? "pause.fill"
                    : "play.fill"
            )
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(GuidancePrimaryButtonStyle(theme: theme))
        .accessibilityIdentifier(
            model.phase == .guiding ? "guidance.pause" : "guidance.resume"
        )
    }

    private var recenterControl: some View {
        Button {
            guard let coordinate = model.latestLocation?.coordinate else { return }
            recenter(on: coordinate)
        } label: {
            Label("Center", systemImage: "location.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(GuidanceSecondaryButtonStyle(theme: theme))
        .disabled(model.latestLocation == nil)
        .accessibilityLabel("Recenter map on your position")
        .accessibilityIdentifier("guidance.recenter")
    }

    private var endControl: some View {
        Button(role: .destructive) {
            showEndConfirmation = true
        } label: {
            Label("End", systemImage: "stop.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(GuidanceSecondaryButtonStyle(theme: theme, isDestructive: true))
        .accessibilityLabel("End Route Guidance")
        .accessibilityIdentifier("guidance.end")
    }

    private func offRouteWarning(distanceMeters: Double) -> some View {
        infoBanner(
            title: "You may be off route",
            message: "Your last reliable position is about \(RouteGuidanceModel.conservativeDistanceLabel(meters: distanceMeters, language: languageController.language)) from the mapped line. Progress is paused; check the map, local signs, and your surroundings.",
            symbol: "exclamationmark.triangle.fill",
            color: theme.warning,
            identifier: "guidance.offRouteWarning"
        )
    }

    private func blockedContent(_ reason: RouteGuidanceBlockReason) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(blockedTitle(reason), systemImage: blockedSymbol(reason))
                .font(.title3.weight(.bold))
                .foregroundStyle(theme.graphite)
                .accessibilityIdentifier("guidance.blocked")
            Text(blockedMessage(reason))
                .font(.subheadline)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            safetyLine
            if settingsCanHelp(reason) {
                Button("Open Settings") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else {
                        return
                    }
                    openURL(url)
                }
                .buttonStyle(GuidancePrimaryButtonStyle(theme: theme))
                .accessibilityIdentifier("guidance.openSettings")
            }
            Button("Done") { dismiss() }
                .buttonStyle(GuidanceSecondaryButtonStyle(theme: theme))
                .accessibilityIdentifier("guidance.done")
        }
    }

    private func failedContent(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Location unavailable", systemImage: "location.slash.fill")
                .font(.title3.weight(.bold))
                .foregroundStyle(theme.graphite)
                .accessibilityIdentifier("guidance.failed")
            Text(message)
                .font(.subheadline)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Try Again") {
                    Task { await model.retry() }
                }
                .buttonStyle(GuidancePrimaryButtonStyle(theme: theme))
                .accessibilityIdentifier("guidance.retry")
                Button("Done") { dismiss() }
                    .buttonStyle(GuidanceSecondaryButtonStyle(theme: theme))
                    .accessibilityIdentifier("guidance.done")
            }
        }
    }

    private func terminalContent(
        title: LocalizedStringKey,
        message: LocalizedStringKey,
        symbol: String,
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: symbol)
                .font(.title2.weight(.bold))
                .foregroundStyle(color)
                .accessibilityIdentifier(
                    model.phase == .completed
                        ? "guidance.completion"
                        : "guidance.ended"
                )
            Text(message)
                .font(.subheadline)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            safetyLine
            Button("Done") { dismiss() }
                .buttonStyle(GuidancePrimaryButtonStyle(theme: theme))
                .accessibilityIdentifier("guidance.done")
        }
    }

    private func infoBanner(
        title: LocalizedStringKey,
        message: LocalizedStringKey,
        symbol: String,
        color: Color,
        identifier: String? = nil
    ) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.graphite)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            color.opacity(colorSchemeContrast == .increased ? 0.2 : 0.12),
            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier ?? "guidance.info")
    }

    private var statusLabel: LocalizedStringKey {
        switch model.phase {
        case .starting:
            "Locating"
        case .guiding:
            switch model.locationStatus {
            case .locating: "Locating"
            case .checkRoute: "Check route"
            case .onRoute: "On route"
            }
        case .paused:
            "Paused"
        case .completed:
            "Complete"
        case .ended:
            "Ended"
        case .blocked, .failed:
            "Needs attention"
        }
    }

    private var statusSymbol: String {
        switch model.phase {
        case .guiding where model.locationStatus == .onRoute:
            "checkmark.circle.fill"
        case .guiding where model.locationStatus == .locating:
            "location.fill"
        case .guiding:
            "exclamationmark.triangle.fill"
        case .paused:
            "pause.circle.fill"
        case .completed:
            "checkmark.circle.fill"
        case .ended:
            "stop.circle.fill"
        case .starting:
            "location.fill"
        case .blocked, .failed:
            "exclamationmark.circle.fill"
        }
    }

    private var statusColor: Color {
        switch model.phase {
        case .guiding where model.locationStatus == .onRoute, .completed:
            theme.forest
        case .guiding, .blocked, .failed:
            theme.warning
        case .starting, .paused:
            theme.moss
        case .ended:
            theme.secondaryText
        }
    }

    private func blockedTitle(_ reason: RouteGuidanceBlockReason) -> LocalizedStringKey {
        switch reason {
        case .routeUnavailable:
            "Route Guidance unavailable"
        case .permissionDenied:
            "Location permission is off"
        case .permissionRestricted:
            "Location access is restricted"
        case .preciseLocationRequired:
            "Precise Location is off"
        case .locationServicesDisabled:
            "Location Services are off"
        }
    }

    private func blockedMessage(_ reason: RouteGuidanceBlockReason) -> LocalizedStringKey {
        switch reason {
        case .routeUnavailable:
            "This route is not an intact, verified routing result with usable geometry, so Wanderful won’t start guidance."
        case .permissionDenied:
            "Allow location access While Using the App to show your position and progress. Wanderful does not store or transmit a location track."
        case .permissionRestricted:
            "A device or account restriction prevents location access for guidance. Route planning remains available without it."
        case .preciseLocationRequired:
            "Route Guidance needs Precise Location to compare your position with the mapped line. Location is used during active guidance, including screen lock, and is not saved."
        case .locationServicesDisabled:
            "Turn on Location Services to use Route Guidance. Route planning remains available without location access."
        }
    }

    private func blockedSymbol(_ reason: RouteGuidanceBlockReason) -> String {
        reason == .routeUnavailable
            ? "exclamationmark.shield.fill"
            : "location.slash.fill"
    }

    private func settingsCanHelp(_ reason: RouteGuidanceBlockReason) -> Bool {
        switch reason {
        case .permissionDenied, .preciseLocationRequired,
             .locationServicesDisabled:
            true
        case .routeUnavailable, .permissionRestricted:
            false
        }
    }

    private var routeCoordinates: [CLLocationCoordinate2D] {
        RouteThumbnailService.shared.geometry(for: model.route).mapPoints.map {
            mapCoordinate($0)
        }
    }

    private func mapCoordinate(_ coordinate: Coordinate) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
    }

    private func recenter(on coordinate: Coordinate) {
        let path = model.route.path
        let index = model.snapshot?.projection.segmentIndex
        let heading: Double
        if let index, path.indices.contains(index), path.indices.contains(index + 1) {
            heading = RouteGuidanceVisuals.heading(from: path[index], to: path[index + 1]) ?? 0
        } else {
            heading = 0
        }
        // Orientation follows the mapped route segment, not an invented device compass reading.
        let position = MapCameraPosition.camera(MapCamera(
            centerCoordinate: mapCoordinate(coordinate), distance: 900, heading: heading, pitch: 0
        ))

        if reduceMotion {
            cameraPosition = position
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                cameraPosition = position
            }
        }
    }
}

/// Keep controls on one line on compact phones, including longer localized titles.
private struct GuidanceControlLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                configuration.icon
                configuration.title
            }
            configuration.title
            configuration.icon
        }
        .lineLimit(1)
    }
}

private struct GuidancePrimaryButtonStyle: ButtonStyle {
    let theme: TrailTheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(theme.onBrandPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(
                theme.brandFill.opacity(configuration.isPressed ? 0.82 : 1),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .contentShape(Rectangle())
    }
}

private struct GuidanceSecondaryButtonStyle: ButtonStyle {
    let theme: TrailTheme
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isDestructive ? Color.red : theme.forest)
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(
                (isDestructive ? Color.red.opacity(configuration.isPressed ? 0.2 : 0.12) : theme.mossSoft.opacity(configuration.isPressed ? 0.5 : 0.72)),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .contentShape(Rectangle())
    }
}

/// GraphHopper sign constants: https://github.com/graphhopper/graphhopper/blob/master/web-api/src/main/java/com/graphhopper/util/Instruction.java
/// Unknown codes carry no invented left/right instruction.
enum RouteGuidanceVisuals {
    static func symbol(for sign: Int?) -> String {
        switch sign {
        case -3, -2: "arrow.turn.up.left"
        case -1, -7: "arrow.up.left"
        case 0: "arrow.up"
        case 1, 7: "arrow.up.right"
        case 2, 3: "arrow.turn.up.right"
        case -8, 8, -98: "arrow.uturn.backward"
        case 4: "flag.checkered"
        case 5: "mappin"
        case -6, 6: "arrow.trianglehead.2.clockwise.rotate.90"
        default: "location"
        }
    }

    static func heading(from start: Coordinate, to end: Coordinate) -> Double? {
        guard [start.latitude, start.longitude, end.latitude, end.longitude].allSatisfy(\.isFinite),
              abs(start.latitude) <= 90, abs(end.latitude) <= 90,
              abs(start.longitude) <= 180, abs(end.longitude) <= 180 else { return nil }
        let radians = Double.pi / 180
        let first = start.latitude * radians, second = end.latitude * radians
        let delta = (end.longitude - start.longitude) * radians
        let y = sin(delta) * cos(second)
        let x = cos(first) * sin(second) - sin(first) * cos(second) * cos(delta)
        guard abs(x) + abs(y) > 1e-12 else { return nil }
        return (atan2(y, x) / radians + 360).truncatingRemainder(dividingBy: 360)
    }
}
