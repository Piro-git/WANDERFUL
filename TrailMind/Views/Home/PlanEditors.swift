import SwiftUI
import UIKit

/// The panel under the sentence: it always shows how to change the word that is lit.
struct PlanTokenEditor: View {
    @Bindable var session: PlanSession
    let token: PlanSentence.Token
    let locationError: CurrentLocationError?
    let isLocating: Bool
    @FocusState.Binding var focus: PlanField?

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL

    private var language: AppLanguage { languageController.language }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    var body: some View {
        Group {
            switch token {
            case .shape: shapeEditor
            case .activity: activityEditor
            case .length: lengthEditor
            case .start: startEditor
            case .destination: placeField(text("Destination", "Ziel"), text: $session.draft.destination, field: .destination, id: "plan.destination")
            case .date: dateEditor
            case .wish, .food, .extra, .more: extraWishField
            }
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .center)
        .padding(14)
        .background(theme.inset, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    // MARK: Kind of tour

    private var stack: AnyLayout {
        dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
    }

    private var chosenShape: TrailRouteType? { session.mode == .sentence ? session.draft.shape : session.wordsShape }

    private var shapeEditor: some View {
        VStack(spacing: 10) {
            stack {
                ForEach(PlanDraft.shapes, id: \.self) { shape in
                    let isOn = chosenShape == shape
                    Button {
                        if session.mode == .sentence { session.draft.shape = shape }
                        else { session.wordsShape = isOn ? nil : shape }
                    } label: {
                        choiceLabel(PlanSentence.word(for: shape, language: language).capitalizedFirst) {
                            Image(systemName: Self.symbol(for: shape)).font(.title3.weight(.semibold))
                        }
                    }
                    .buttonStyle(LipTileStyle(isOn: isOn, cornerRadius: 20))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("home.routeShape.\(shape.key)")
                }
            }
            Text(shapeHint)
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text("Kind of route", "Art der Tour"))
    }

    private var shapeHint: String {
        switch chosenShape {
        case nil: text("Without a choice, Wanderful reads it from your words.", "Ohne Auswahl liest Wanderful die Art aus deinem Text.")
        case .loop?: text("Start and finish at the same place.", "Start und Ziel am selben Ort.")
        case .pointToPoint?: text("From one place to another.", "Von einem Ort zum anderen.")
        case .multiDay?: text("From A to B, plus mapped places to stay where available.", "Von A nach B, dazu kartierte Übernachtungsorte, wo vorhanden.")
        }
    }

    static func symbol(for shape: TrailRouteType) -> String {
        switch shape {
        case .loop: "arrow.trianglehead.2.clockwise.rotate.90"
        case .pointToPoint: "point.bottomleft.forward.to.point.topright.scurvepath"
        case .multiDay: "tent.fill"
        }
    }

    private var activityEditor: some View {
        stack {
            ForEach(ActivityType.allCases, id: \.self) { activity in
                let isOn = session.draft.activity == activity
                Button { session.draft.selectActivity(activity) } label: {
                    choiceLabel(activityTitle(activity)) { WanderfulIconImage(WanderfulIcon(activity: activity), size: 30) }
                }
                .buttonStyle(LipTileStyle(isOn: isOn, cornerRadius: 20))
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("home.fromHere.activity.\(activity.rawValue)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text("Activity", "Aktivität"))
    }

    private func activityTitle(_ activity: ActivityType) -> String {
        switch activity {
        case .hiking: text("Hike", "Wandern")
        case .trailRunning: text("Trail run", "Trailrun")
        case .biking: text("Bike", "Rad")
        }
    }

    private func choiceLabel(_ title: String, @ViewBuilder icon: () -> some View) -> some View {
        VStack(spacing: 5) {
            icon().frame(height: 30)
            Text(title)
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 76)
    }

    // MARK: Length

    @ViewBuilder private var lengthEditor: some View {
        if session.draft.shape == .multiDay {
            dial(figure: "\(session.draft.days)", unit: text("days", "Tage"), hint: text("with places to stay", "mit Übernachtung"),
                 ruler: LengthDial(values: Array(PlanDraft.dayRange),
                                   value: Binding(get: { session.draft.days }, set: { session.draft.setDays($0) }),
                                   isMajor: { _ in true }, majorLabel: { "\($0)" }, tickSpacing: 44)) { session.draft.setDays(session.draft.days + $0) }
        } else if session.draft.measure == .distance {
            let activity = session.draft.activity
            let step = PlanDraft.distanceStep(for: activity)
            let range = PlanDraft.distanceRange(for: activity)
            dial(figure: "\(session.draft.distanceKm)", unit: "km",
                 hint: text("about ", "etwa ") + PlanSentence.duration(minutes: session.draft.estimatedMinutes, language: language),
                 switches: true,
                 ruler: LengthDial(values: Array(stride(from: range.lowerBound, through: range.upperBound, by: step)),
                                   value: Binding(get: { session.draft.distanceKm }, set: { session.draft.setDistance($0) }),
                                   isMajor: { $0.isMultiple(of: step * 5) }, majorLabel: { "\($0)" })) {
                session.draft.setDistance(session.draft.distanceKm + $0 * step)
            }
        } else {
            dial(figure: PlanSentence.duration(minutes: session.draft.minutes, language: language), unit: "",
                 hint: text("about \(session.draft.estimatedKilometers) km", "etwa \(session.draft.estimatedKilometers) km"),
                 switches: true,
                 ruler: LengthDial(values: Array(stride(from: PlanDraft.minuteRange.lowerBound, through: PlanDraft.minuteRange.upperBound, by: PlanDraft.minuteStep)),
                                   value: Binding(get: { session.draft.minutes }, set: { session.draft.setMinutes($0) }),
                                   isMajor: { $0.isMultiple(of: 60) }, majorLabel: { "\($0 / 60)" }, tickSpacing: 26)) {
                session.draft.setMinutes(session.draft.minutes + $0 * PlanDraft.minuteStep)
            }
        }
    }

    private func dial(figure: String, unit: String, hint: String, switches: Bool = false,
                      ruler: some View, step: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(figure)
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if !unit.isEmpty { Text(unit).font(.system(.title3, design: .rounded, weight: .bold)) }
            }
            .foregroundStyle(theme.ink)
            .animation(.snappy(duration: 0.18), value: figure)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text("Length", "Länge"))
            .accessibilityValue([figure, unit, hint].filter { !$0.isEmpty }.joined(separator: " "))
            .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
            .accessibilityIdentifier("plan.length")

            if switches {
                Button { withAnimation(.snappy) { session.draft.switchMeasure() } } label: {
                    HStack(spacing: 5) {
                        Text(hint).monospacedDigit()
                        Image(systemName: "arrow.up.arrow.down").font(.caption2.weight(.bold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(theme.inkSecondary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 26)
                    .contentShape(.rect.inset(by: -9))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(session.draft.measure == .distance
                    ? text("Choose by time instead", "Stattdessen nach Zeit wählen")
                    : text("Choose by distance instead", "Stattdessen nach Länge wählen"))
                .accessibilityIdentifier("plan.switchMeasure")
            } else {
                Text(hint).font(.subheadline).foregroundStyle(theme.inkSecondary)
            }

            ruler
                .padding(.horizontal, -14)
                .accessibilityHidden(true)
        }
        .padding(.bottom, -8)
    }

    // MARK: Places

    private var startEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isLocating {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(text("Finding your location…", "Suche deinen Standort…")).font(.body.weight(.semibold))
                }
                .foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("home.fromHere.locating")
            } else {
                hereRow
                placeField(text("Town, valley or trailhead", "Ort, Tal oder Parkplatz"), text: startPlace, field: .start, id: "plan.start")
                if let locationError { locationMessage(locationError) }
            }
        }
    }

    /// Typing a place chooses it; an emptied field goes back to nothing chosen.
    private var startPlace: Binding<String> {
        Binding(get: { session.draft.start == .place ? session.draft.startPlace : "" },
                set: { session.draft.startPlace = $0; if session.mode == .sentence { session.draft.start = .place } })
    }

    @ViewBuilder private var hereRow: some View {
        let isOn = session.startsHere
        Button {
            focus = nil
            if session.mode == .sentence { session.draft.start = .here } else { session.wordsStartHere.toggle() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "location.fill")
                    .foregroundStyle(isOn ? theme.selection : theme.ink)
                Text(text("From my location", "Ab meinem Standort"))
                Spacer(minLength: 0)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(isOn ? theme.onToken : theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(isOn ? theme.token : theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("plan.start.here")
    }

    private func placeField(_ prompt: String, text value: Binding<String>, field: PlanField, id: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "mappin.and.ellipse").foregroundStyle(theme.selection).accessibilityHidden(true)
            TextField(prompt, text: value, prompt: Text(prompt).foregroundStyle(theme.inkSecondary))
                .focused($focus, equals: field)
                .submitLabel(.done)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .foregroundStyle(theme.ink)
                .accessibilityLabel(prompt)
                .accessibilityIdentifier(id)
                .onSubmit { advance(from: field) }
            if !value.wrappedValue.isEmpty {
                Button(text("Clear text", "Text löschen"), systemImage: "xmark.circle.fill") { value.wrappedValue = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(theme.inkSecondary)
                    .frame(width: 32, height: 44)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
            }
        }
        .font(.body)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(minHeight: 48)
        .background(theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(focus == field ? theme.selection : .clear, lineWidth: 2)
        }
        .onTapGesture { focus = field }
    }

    private func advance(from field: PlanField) {
        guard field == .start, session.mode == .sentence, session.draft.missing == .destination else { return }
        session.activeToken = .destination
    }

    private func locationMessage(_ error: CurrentLocationError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(PlanCopy.message(for: error, language: language)).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "location.slash.fill")
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(theme.warning)
            if error == .permissionDenied || error == .reducedAccuracy {
                Button(text("Open Settings", "Einstellungen öffnen")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.footnote.weight(.bold))
                .foregroundStyle(theme.meadowText)
                .frame(minHeight: 44)
                .accessibilityIdentifier("home.fromHere.openSettings")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.fromHere.locationError")
    }

    // MARK: Date

    private var dateEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    dayChip(text("Any day", "Irgendwann"), day: nil, id: "open")
                    ForEach(PlanCopy.nextDays(from: .now), id: \.self) { day in
                        dayChip(dayTitle(day), day: day, id: "\(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: day).day ?? 0)")
                    }
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -14)
            if let start = session.draft.plannedStart {
                ControlRow(title: text("Start", "Start"), minHeight: 0) {
                    DatePicker(text("Start", "Start"), selection: Binding(get: { start }, set: { session.draft.plannedStart = $0 }),
                               in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                        .accessibilityIdentifier("planning.schedule.date")
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.ink)
                Text(PlanCopy.dateNote(language: language))
                    .font(.footnote)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(text("With a day, Wanderful can check local reports for it.",
                          "Mit einem Tag kann Wanderful Hinweise vor Ort dafür prüfen."))
                    .font(.footnote)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let word = PlanSentence.dayWord(for: day, language: language, now: .now).text
        return word.capitalizedFirst
    }

    private func dayChip(_ title: String, day: Date?, id: String) -> some View {
        let calendar = Calendar.current
        let isOn = switch (day, session.draft.plannedStart) {
        case (nil, nil): true
        case let (day?, start?): calendar.isDate(day, inSameDayAs: start)
        default: false
        }
        return Button {
            session.draft.plannedStart = day.map { PlanCopy.start(on: $0, keeping: session.draft.plannedStart, now: .now) }
        } label: {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(isOn ? .white : theme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(isOn ? theme.selection : theme.panel, in: Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("plan.day.\(id)")
    }

    // MARK: Own wish

    private var extraWishField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text("Anything else?", "Noch ein Wunsch?")).font(.headline).foregroundStyle(theme.ink)
            TextField(text("In your own words", "In deinen Worten"), text: $session.draft.extraWish,
                      prompt: Text(text("e.g. along the river, café at the end", "z. B. am Fluss entlang, Café am Ende")).foregroundStyle(theme.inkSecondary),
                      axis: .vertical)
                .lineLimit(1...3)
                .focused($focus, equals: .extra)
                .submitLabel(.done)
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityIdentifier("home.fromHere.wishText")
                .onChange(of: session.draft.extraWish) { _, wish in
                    // A field that grows takes Return as a line break. Here it means "done".
                    if wish.contains(where: \.isNewline) {
                        session.draft.extraWish = wish.split(whereSeparator: \.isNewline).joined(separator: " ")
                        focus = nil
                    } else if wish.count > PlanDraft.maximumWishLength {
                        session.draft.extraWish = String(wish.prefix(PlanDraft.maximumWishLength))
                    }
                }
        }
    }
}

enum PlanField: Hashable { case start, destination, extra, words }

/// Texts and dates shared by the plan sheet's parts.
enum PlanCopy {
    static func nextDays(from now: Date, calendar: Calendar = .current) -> [Date] {
        (0...6).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
    }

    /// Ten in the morning on the chosen day, or the next full hour when that has passed.
    static func start(on day: Date, keeping previous: Date?, now: Date, calendar: Calendar = .current) -> Date {
        let time = previous.map { calendar.dateComponents([.hour, .minute], from: $0) } ?? DateComponents(hour: 10, minute: 0)
        let start = calendar.date(bySettingHour: time.hour ?? 10, minute: time.minute ?? 0, second: 0, of: day) ?? day
        guard start < now else { return start }
        let hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now.addingTimeInterval(3_600)
        return calendar.isDate(hour, inSameDayAs: day) ? hour : now.addingTimeInterval(900)
    }

    static func dateNote(language: AppLanguage) -> String {
        switch (language == .german, TrailMindBackendConfiguration.routeWeatherEnabled()) {
        case (true, true): "Wetter und lokale Hinweise nutzen diese Startzeit. Prüfe sie vor dem Start noch einmal."
        case (true, false): "Lokale Hinweise werden mit diesem Datum abgeglichen. Prüfe sie vor dem Start noch einmal."
        case (false, true): "Weather and local reports use this start time. Check again before starting."
        case (false, false): "Local reports will be compared with this date. Check again before starting."
        }
    }

    static func locationNote(language: AppLanguage) -> String {
        language == .german
            ? "Apple Karten verwendet einmal deinen genauen Standort, um den Startort zu benennen. Wanderful sendet die Koordinaten zur Routenplanung."
            : "Apple Maps uses a one-time precise location reading to name the start. Wanderful sends the coordinates to plan your route."
    }

    static func message(for error: CurrentLocationError, language: AppLanguage) -> String {
        let german = language == .german
        return switch error {
        case .permissionDenied:
            german ? "Der Standortzugriff ist für Wanderful aus. Schalte ihn in den Einstellungen ein oder gib einen Startort ein."
                : "Location access is off for Wanderful. Turn it on in Settings, or type a start place instead."
        case .permissionRestricted:
            german ? "Der Standortzugriff ist auf diesem Gerät eingeschränkt. Gib einen Startort ein."
                : "Location access is restricted on this device. Type a start place instead."
        case .reducedAccuracy:
            german ? "Aktiviere in den Einstellungen „Genauer Standort“ oder gib einen Startort ein."
                : "Turn on Precise Location in Settings to use your location as the start, or type a start place instead."
        case .unavailable:
            german ? "Dein Standort ist gerade nicht verfügbar. Versuch es gleich noch einmal."
                : "Your location isn’t available right now. Try again in a moment."
        case .unnamedPlace:
            german ? "Ich habe dich gefunden, konnte den Ort aber nicht benennen. Versuch es noch einmal oder gib einen Startort ein."
                : "I found you, but couldn’t name the place nearby. Try again or type a start place."
        }
    }
}

extension TrailRouteType {
    /// Stable name for identifiers.
    var key: String {
        switch self {
        case .loop: "loop"
        case .pointToPoint: "pointToPoint"
        case .multiDay: "multiDay"
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
