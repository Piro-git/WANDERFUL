import SwiftUI
import UIKit

/// "From here": pick an activity and a distance, then plan three loops that start
/// at the phone's current position. The distance is always part of the request so
/// the suggestions stay close to what the user wants.
struct StartFromHereView: View {
    private enum LocationState: Equatable {
        case idle
        case locating
        case failed(CurrentLocationError)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @State private var request: StartFromHereRequest
    @State private var locationState = LocationState.idle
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

    private var allowsOnlinePlanning: Bool { OnlinePlanningConsent.isGranted(storedVersion: consentVersion) }
    private var isGerman: Bool { languageController.language == .german }
    private var consentCopy: OnlinePlanningConsentCopy { OnlinePlanningConsentCopy(language: languageController.language) }
    private func text(_ english: String, _ german: String) -> String { isGerman ? german : english }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    greeting
                    activityPicker
                    distanceCard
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
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("home.fromHere.close")
                }
            }
        }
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
                    "Pick a distance and I’ll plan three loops that start at your location.",
                    "Wähl eine Distanz und ich plane drei Runden, die an deinem Standort starten."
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
        HStack(spacing: 8) {
            ForEach(ActivityType.allCases, id: \.self) { activity in
                let isSelected = request.activity == activity
                Button {
                    request.selectActivity(activity)
                } label: {
                    VStack(spacing: 4) {
                        WanderfulIconImage(WanderfulIcon(activity: activity), size: 24)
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
                "The three loops come as close to this as the mapped paths allow.",
                "Die drei Runden kommen so nah ran, wie es die kartierten Wege erlauben."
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
        switch locationState {
        case .idle:
            Label {
                Text(text(
                    "Your location is read once when you tap the button and used as the start.",
                    "Dein Standort wird einmal gelesen, wenn du tippst, und als Start verwendet."
                ))
            } icon: {
                Image(systemName: "location.fill")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)

        case .locating:
            HStack(spacing: 10) {
                ProgressView().tint(.white)
                Text(text("Finding your location…", "Suche deinen Standort…"))
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)

        case let .failed(error):
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text(message(for: error))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "location.slash.fill")
                }
                .font(.footnote.weight(.semibold))
                if error == .permissionDenied {
                    Button(text("Open Settings", "Einstellungen öffnen")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .font(.system(.footnote, design: .rounded, weight: .heavy))
                    .foregroundStyle(ComposerPalette.sun)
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
    }

    private var buildBar: some View {
        VStack(spacing: 6) {
            ComposerBuildButton(
                title: buildTitle,
                isEnabled: locationState != .locating,
                action: submit
            )
            .accessibilityHint(allowsOnlinePlanning ? "" : consentCopy.allowAndBuildHint)
            .accessibilityIdentifier("home.fromHere.submit")

            if !allowsOnlinePlanning {
                Text(consentCopy.closeWithoutSending)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }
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
        guard locationState != .locating else { return }
        // Tapping "Allow & build route" is the explicit, one-time permission.
        if !allowsOnlinePlanning { consentVersion = OnlinePlanningConsent.currentVersion }
        locationState = .locating
        let request = request
        Task {
            do {
                let start = try await locationService.currentStart()
                locationState = .idle
                dismiss()
                onSubmit(request.prompt(placeName: start.name), start)
            } catch let error as CurrentLocationError {
                locationState = .failed(error)
            } catch {
                locationState = .failed(.unavailable)
            }
        }
    }

    // MARK: Copy

    private var buildTitle: String {
        allowsOnlinePlanning
            ? text("Plan 3 loops from here", "3 Runden ab hier planen")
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
