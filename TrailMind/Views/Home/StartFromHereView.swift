import SwiftUI
import UIKit

private struct StartFromHereLocationProviderKey: EnvironmentKey {
    static let defaultValue: (@MainActor () -> any CurrentLocationProviding)? = nil
}

extension EnvironmentValues {
    var makeStartFromHereLocationProvider: (@MainActor () -> any CurrentLocationProviding)? {
        get { self[StartFromHereLocationProviderKey.self] }
        set { self[StartFromHereLocationProviderKey.self] = newValue }
    }
}

/// Pick an activity and target distance before looking up the route's start.
struct StartFromHereView: View {
    private enum LocationState: Equatable {
        case idle
        case failed(CurrentLocationError)
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @State private var request: StartFromHereRequest
    @State private var locationState = LocationState.idle
    @State private var locationRequest: StartFromHereRequest?
    @State private var locationService: any CurrentLocationProviding

    let onSubmit: (String, LocationCandidate) -> Void

    init(
        request: StartFromHereRequest,
        locationService: (any CurrentLocationProviding)? = nil,
        onSubmit: @escaping (String, LocationCandidate) -> Void
    ) {
        // One-time seed from the Trail Profile; the sheet owns the choice afterwards.
        _request = State(initialValue: request)
        _locationService = State(initialValue: locationService ?? CoreLocationCurrentLocationService())
        self.onSubmit = onSubmit
    }

    private var isLocating: Bool { locationRequest != nil }
    private var allowsOnlinePlanning: Bool { OnlinePlanningConsent.isGranted(storedVersion: consentVersion) }
    private var isGerman: Bool { languageController.language == .german }
    private var consentCopy: OnlinePlanningConsentCopy { OnlinePlanningConsentCopy(language: languageController.language) }
    private func text(_ english: String, _ german: String) -> String { isGerman ? german : english }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    greeting
                    if !allowsOnlinePlanning && dynamicTypeSize.isAccessibilitySize {
                        OnlinePlanningSubmitDisclosure(copy: consentCopy)
                    }
                    activityPicker.disabled(isLocating)
                    distanceCard.disabled(isLocating)
                    locationNote
                    if allowsOnlinePlanning {
                        OnlinePlanningStatusRow()
                    } else {
                        OnlinePlanningConsentCard()
                    }
                }
                .padding(.horizontal, TrailSpacing.page)
                .padding(.top, 4)
                .padding(.bottom, 12)
                .animation(reduceMotion ? nil : .snappy, value: locationState)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) { buildBar }
            .background {
                LinearGradient(
                    colors: [theme.valleyTop, theme.valleyBottom],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.5)
                )
                .ignoresSafeArea()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") {
                        locationRequest = nil
                        dismiss()
                    }
                        .accessibilityIdentifier("home.fromHere.close")
                }
            }
        }
        .task(id: locationRequest) {
            guard let locationRequest else { return }
            await locateStart(for: locationRequest)
        }
        .onChange(of: allowsOnlinePlanning) { _, allowed in
            if !allowed { locationRequest = nil }
        }
        .onDisappear { locationRequest = nil }
    }

    // MARK: Sections

    private var greeting: some View {
        HStack(alignment: .bottom, spacing: 12) {
            WanderfulMascot()
                .frame(width: 58)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(text("Right from where you are", "Direkt von hier"))
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Text(text(
                    "Pick an activity and distance to find loops from your current location.",
                    "Wähle eine Aktivität und Distanz, um Rundtouren ab deinem Standort zu finden."
                ))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ComposerPalette.inkSecondary)
            }
            .foregroundStyle(ComposerPalette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .composerSticker(cornerRadius: 20)
        }
    }

    private var activityPicker: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(ActivityType.allCases, id: \.self) { activity in
                let isSelected = request.activity == activity
                Button {
                    request.selectActivity(activity)
                } label: {
                    VStack(spacing: 4) {
                        WanderfulIconImage(WanderfulIcon(activity: activity), size: 24)
                            // The activity tiles stay cream or yellow in both appearances.
                            .environment(\.colorScheme, .light)
                        Text(activityTitle(activity))
                            .font(.system(.caption, design: .rounded, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(ComposerPalette.ink)
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .composerSticker(isSelected ? ComposerPalette.sun : ComposerPalette.cream, cornerRadius: 16, lift: isSelected ? 3 : 2)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("home.fromHere.activity.\(activity.rawValue)")
            }
        }
        .sensoryFeedback(.selection, trigger: request.activity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text("Activity", "Aktivität"))
    }

    private var distanceCard: some View {
        let range = StartFromHereRequest.distanceRange(for: request.activity)
        let step = StartFromHereRequest.distanceStep(for: request.activity)
        return VStack(alignment: .leading, spacing: 12) {
            Text(text("How far?", "Wie weit?"))
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 12) {
                stepButton(systemImage: "minus", label: text("Shorter", "Kürzer"), delta: -step)
                    .disabled(request.distanceKm <= range.lowerBound)
                VStack(spacing: 0) {
                    Text("\(request.distanceKm) km")
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(request.distanceKm)))
                    Text(durationHint)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ComposerPalette.inkSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                stepButton(systemImage: "plus", label: text("Longer", "Länger"), delta: step)
                    .disabled(request.distanceKm >= range.upperBound)
            }

            Slider(
                value: Binding(
                    get: { Double(request.distanceKm) },
                    set: { request.distanceKm = StartFromHereRequest.clamped(Int($0.rounded()), for: request.activity) }
                ),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: Double(step)
            ) {
                Text(text("Distance", "Distanz"))
            } minimumValueLabel: {
                Text("\(range.lowerBound)").font(.caption2.weight(.semibold))
            } maximumValueLabel: {
                Text("\(range.upperBound)").font(.caption2.weight(.semibold))
            }
            .tint(ComposerPalette.forest)
            .accessibilityValue("\(request.distanceKm) km")
            .accessibilityIdentifier("home.fromHere.distance")

            HStack(spacing: 8) {
                ForEach(StartFromHereRequest.presets(for: request.activity), id: \.self) { preset in
                    let isSelected = request.distanceKm == preset
                    Button {
                        request.distanceKm = preset
                    } label: {
                        Text("\(preset) km")
                            .font(.system(.footnote, design: .rounded, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(ComposerPalette.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isSelected ? ComposerPalette.sun : ComposerPalette.sand.opacity(0.55), in: Capsule())
                            .overlay { Capsule().strokeBorder(ComposerPalette.ink, lineWidth: isSelected ? 1.5 : 1) }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("home.fromHere.preset.\(preset)")
                }
            }

            Text(text(
                "Available loops depend on the mapped paths nearby.",
                "Welche Rundtouren möglich sind, hängt von den kartierten Wegen in der Nähe ab."
            ))
            .font(.caption)
            .foregroundStyle(ComposerPalette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ComposerPalette.ink)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .composerSticker(cornerRadius: 22, lift: 4)
        .sensoryFeedback(.selection, trigger: request.distanceKm)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: request.distanceKm)
    }

    private func stepButton(systemImage: String, label: String, delta: Int) -> some View {
        Button {
            request.distanceKm = StartFromHereRequest.clamped(request.distanceKm + delta, for: request.activity)
        } label: {
            Image(systemName: systemImage)
                .font(.headline.weight(.heavy))
                .foregroundStyle(ComposerPalette.ink)
                .frame(width: 44, height: 44)
                .background(ComposerPalette.sand, in: Circle())
                .overlay { Circle().strokeBorder(ComposerPalette.ink, lineWidth: 1.5) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var locationNote: some View {
        if isLocating {
            HStack(spacing: 10) {
                ProgressView().tint(.white)
                Text(text("Finding your location…", "Suche deinen Standort…"))
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("home.fromHere.locating")
        } else if case let .failed(error) = locationState {
            locationError(error)
        } else {
            Label {
                Text(text(
                    "Apple Maps uses a one-time precise location reading to name the start. Wanderful sends the coordinates to plan your route.",
                    "Apple Karten verwendet einmal deinen genauen Standort, um den Startort zu benennen. Wanderful sendet die Koordinaten zur Routenplanung."
                ))
            } icon: {
                Image(systemName: "location.fill")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func locationError(_ error: CurrentLocationError) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(message(for: error))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "location.slash.fill")
            }
            .font(.footnote.weight(.semibold))
            if error == .permissionDenied || error == .reducedAccuracy {
                Button(text("Open Settings", "Einstellungen öffnen")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .foregroundStyle(ComposerPalette.sun)
                .frame(minHeight: 44)
                .accessibilityIdentifier("home.fromHere.openSettings")
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ComposerPalette.valley, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 1)
        }
        .accessibilityIdentifier("home.fromHere.locationError")
    }

    private var buildBar: some View {
        VStack(spacing: 6) {
            if !allowsOnlinePlanning && !dynamicTypeSize.isAccessibilitySize {
                OnlinePlanningSubmitDisclosure(copy: consentCopy)
            }
            ComposerBuildButton(
                title: buildTitle,
                isEnabled: !isLocating,
                action: submit
            )
            .accessibilityHint(allowsOnlinePlanning ? "" : consentCopy.allowAndBuildHint)
            .accessibilityIdentifier("home.fromHere.submit")
        }
        .padding(.horizontal, TrailSpacing.page)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background {
            LinearGradient(
                stops: [.init(color: theme.valleyBottom.opacity(0), location: 0), .init(color: theme.valleyBottom, location: 0.3)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    // MARK: Actions

    private func submit() {
        guard !isLocating else { return }
        if !allowsOnlinePlanning { consentVersion = OnlinePlanningConsent.currentVersion }
        locationState = .idle
        locationRequest = request
    }

    private func locateStart(for request: StartFromHereRequest) async {
        do {
            let start = try await locationService.currentStart()
            try Task.checkCancellation()
            guard locationRequest == request, OnlinePlanningConsent.isGranted() else { return }
            onSubmit(request.prompt(placeName: start.name), start)
            dismiss()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, locationRequest == request else { return }
            locationState = .failed((error as? CurrentLocationError) ?? .unavailable)
            locationRequest = nil
        }
    }

    // MARK: Copy

    private var buildTitle: String {
        allowsOnlinePlanning
            ? text("Plan loops from here", "Rundtouren ab hier planen")
            : consentCopy.allowAndBuild
    }

    private var durationHint: String {
        let minutes = request.estimatedMinutes
        let hours = minutes / 60
        let rest = minutes % 60
        let duration = switch (hours, rest) {
        case (0, _): "\(rest) min"
        case (_, 0): text("\(hours) h", "\(hours) Std.")
        default: text("\(hours) h \(rest) min", "\(hours) Std. \(rest) Min.")
        }
        let pace = Int(request.assumedPaceKmPerHour)
        return text("about \(duration) at \(pace) km/h", "ca. \(duration) bei \(pace) km/h")
    }

    private func activityTitle(_ activity: ActivityType) -> String {
        switch activity {
        case .hiking: text("Hike", "Wandern")
        case .trailRunning: text("Trail run", "Trailrun")
        case .biking: text("Bike", "Rad")
        }
    }

    private func message(for error: CurrentLocationError) -> String {
        switch error {
        case .permissionDenied:
            text(
                "Location access is off for Wanderful. Turn it on in Settings, or type a start place instead.",
                "Der Standortzugriff ist für Wanderful aus. Schalte ihn in den Einstellungen ein oder gib einen Startort ein."
            )
        case .permissionRestricted:
            text("Location access is restricted on this device.", "Der Standortzugriff ist auf diesem Gerät eingeschränkt.")
        case .reducedAccuracy:
            text(
                "Turn on Precise Location in Settings to use your location as the start, or type a start place instead.",
                "Aktiviere in den Einstellungen „Genauer Standort“ oder gib einen Startort ein."
            )
        case .unavailable:
            text(
                "Your location isn’t available right now. Try again in a moment.",
                "Dein Standort ist gerade nicht verfügbar. Versuch es gleich noch einmal."
            )
        case .unnamedPlace:
            text(
                "I found you, but couldn’t name the place nearby. Try again or type a start place.",
                "Ich habe dich gefunden, konnte den Ort aber nicht benennen. Versuch es noch einmal oder gib einen Startort ein."
            )
        }
    }
}
