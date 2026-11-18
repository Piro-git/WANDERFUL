import SwiftUI

struct HikingProfileSummaryView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    let profile: HikingPreferenceProfileV1

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                WanderfulIconImage(.hike, size: 26)
                Text("Your Trail Profile").font(.wanderfulSection).foregroundStyle(theme.ink)
            }

            summaryRow("Activity", value: profile.defaultActivity.map { localize($0.displayName) })
            summaryRow("Comfortable day", value: profile.comfortableOuting.map { $0.displayName(locale: locale) })
            summaryRow("Route shape", value: profile.preferredRouteShape.map { localize($0.displayName) })
            summaryRow(
                "Show me more of",
                value: collectionSummary(profile.requestedExperiences?.map { localize($0.displayName) })
            )
            summaryRow(
                "Prefer to avoid",
                value: collectionSummary(profile.softAvoidances?.map { localize($0.displayName) })
            )

            Divider()

            Text("These are defaults, not rules. A route request you make now always wins.")
                .font(.caption)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
        .accessibilityIdentifier("profile.trailProfile.summary")
    }

    private func summaryRow(_ title: String, value: String?) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text(LocalizedStringKey(title))
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 12) }
            Text(value ?? localize("Not set yet"))
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.ink)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func localize(_ key: String) -> String { ProfileLocalizedCopy.string(key, locale: locale) }

    private func collectionSummary(_ values: [String]?) -> String? {
        guard let values else { return nil }
        return values.isEmpty ? localize("None selected") : values.joined(separator: ", ")
    }
}

struct HikingProfileEditorView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(TrailTheme.self) private var theme
    @State private var draft: HikingPreferenceProfileV1
    @State private var isSaving = false
    @State private var validationMessage: String?
    let onSave: (HikingPreferenceProfileV1) async -> Bool

    init(
        profile: HikingPreferenceProfileV1,
        onSave: @escaping (HikingPreferenceProfileV1) async -> Bool
    ) {
        _draft = State(initialValue: profile)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        WanderfulIconImage(.hike, size: 32)
                        Text("Your Trail Profile").font(.trailSection)
                    }.padding(.vertical, 8)
                }
                Section {
                    optionalActivityPicker
                    comfortChoices
                    optionalRouteShapePicker
                } header: {
                    Text("Your usual day")
                } footer: {
                    Text("Choose only what feels useful. “I don’t know yet” stays unknown.")
                }

                collectionSection(
                    title: "Show me more of",
                    isKnown: draft.requestedExperiences != nil,
                    unknownAction: { draft.requestedExperiences = nil },
                    chooseAction: { draft.requestedExperiences = draft.requestedExperiences ?? [] }
                ) {
                    ForEach(HikingRequestedExperienceV1.allCases, id: \.self) { experience in
                        Toggle(LocalizedStringKey(experience.displayName), isOn: experienceBinding(experience))
                    }
                }

                collectionSection(
                    title: "Prefer to avoid",
                    isKnown: draft.softAvoidances != nil,
                    unknownAction: { draft.softAvoidances = nil },
                    chooseAction: { draft.softAvoidances = draft.softAvoidances ?? [] }
                ) {
                    ForEach(HikingSoftAvoidanceV1.allCases, id: \.self) { avoidance in
                        Toggle(LocalizedStringKey(avoidance.displayName), isOn: avoidanceBinding(avoidance))
                    }
                }

                Section {
                    Text("Preferences remain requests until route evidence verifies them. They never guarantee scenery, access, conditions, difficulty, or safety.")
                        .font(.footnote)
                        .foregroundStyle(theme.inkSecondary)
                } header: {
                    Text("Good to know")
                }

                if let validationMessage {
                    Section {
                        Label(LocalizedStringKey(validationMessage), systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("profile.editor.error")
                    }
                }
            }
            .wanderfulForm()
            .navigationTitle("Edit Trail Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(isSaving)
                    .accessibilityIdentifier("profile.editor.save")
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
    }

    @ViewBuilder private var optionalActivityPicker: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Menu { activityPicker.pickerStyle(.inline) } label: {
                pickerLabel("Activity", value: draft.defaultActivity?.displayName ?? "I don’t know yet")
            }.accessibilityIdentifier("profile.editor.activity")
        } else { activityPicker.accessibilityIdentifier("profile.editor.activity") }
    }

    private var activityPicker: some View {
        Picker("Activity", selection: $draft.defaultActivity) {
            Text("I don’t know yet").tag(nil as HikingProfileActivityV1?)
            ForEach(HikingProfileActivityV1.allCases, id: \.self) { activity in
                Text(LocalizedStringKey(activity.displayName)).tag(Optional(activity))
            }
        }
    }

    private var comfortChoices: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Comfortable day")
                .font(.subheadline)

            if let current = draft.comfortableOuting,
               !ComfortPreset.allCases.contains(where: { $0.value == current }) {
                selectionButton(
                    title: current.displayName(locale: locale),
                    subtitle: "Current custom range",
                    isSelected: true
                ) {}
            }

            ForEach(ComfortPreset.allCases) { preset in
                selectionButton(
                    title: preset.title,
                    subtitle: preset.subtitle,
                    isSelected: draft.comfortableOuting == preset.value
                ) {
                    draft.comfortableOuting = preset.value
                }
            }

            selectionButton(
                title: "I don’t know yet",
                subtitle: "Leave distance and time open",
                isSelected: draft.comfortableOuting == nil
            ) {
                draft.comfortableOuting = nil
            }
        }
        .padding(.vertical, 4)
        .accessibilityIdentifier("profile.editor.comfort")
    }

    @ViewBuilder private var optionalRouteShapePicker: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Menu { routeShapePicker.pickerStyle(.inline) } label: {
                pickerLabel("Route shape", value: draft.preferredRouteShape?.displayName ?? "I don’t know yet")
            }.accessibilityIdentifier("profile.editor.routeShape")
        } else { routeShapePicker.accessibilityIdentifier("profile.editor.routeShape") }
    }

    private var routeShapePicker: some View {
        Picker("Route shape", selection: $draft.preferredRouteShape) {
            Text("I don’t know yet").tag(nil as HikingPreferredRouteShapeV1?)
            ForEach(HikingPreferredRouteShapeV1.allCases, id: \.self) { shape in
                Text(LocalizedStringKey(shape.displayName)).tag(Optional(shape))
            }
        }
    }

    private func pickerLabel(_ title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(LocalizedStringKey(title)).foregroundStyle(theme.inkSecondary)
                Text(LocalizedStringKey(value)).font(.wanderfulRowTitle).foregroundStyle(theme.meadowText)
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.up.chevron.down")
                .dynamicTypeSize(.large)
                .foregroundStyle(theme.meadowText)
                .accessibilityHidden(true)
        }.frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
    }

    @ViewBuilder
    private func collectionSection<Content: View>(
        title: String,
        isKnown: Bool,
        unknownAction: @escaping () -> Void,
        chooseAction: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Section {
            if dynamicTypeSize.isAccessibilitySize {
                selectionButton(title: "I don’t know yet", subtitle: "", isSelected: !isKnown, action: unknownAction)
                selectionButton(title: "Choose preferences", subtitle: "", isSelected: isKnown, action: chooseAction)
            } else {
                Picker(
                    "Answer",
                    selection: Binding(
                        get: { isKnown },
                        set: { $0 ? chooseAction() : unknownAction() }
                    )
                ) {
                    Text("I don’t know yet").tag(false)
                    Text("Choose preferences").tag(true)
                }
                .pickerStyle(.segmented)
            }

            if isKnown {
                content()
            }
        } header: {
            Text(LocalizedStringKey(title))
        }
    }

    private func selectionButton(
        title: String,
        subtitle: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                    if !subtitle.isEmpty {
                        Text(LocalizedStringKey(subtitle))
                            .font(.caption)
                            .foregroundStyle(theme.inkSecondary)
                    }
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? theme.meadowText : theme.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .frame(minHeight: 52)
            .background(isSelected ? theme.mintSelected : theme.field, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func experienceBinding(_ experience: HikingRequestedExperienceV1) -> Binding<Bool> {
        Binding(
            get: { draft.requestedExperiences?.contains(experience) == true },
            set: { isSelected in
                var values = draft.requestedExperiences ?? []
                values.removeAll { $0 == experience }
                if isSelected { values.append(experience) }
                draft.requestedExperiences = values
            }
        )
    }

    private func avoidanceBinding(_ avoidance: HikingSoftAvoidanceV1) -> Binding<Bool> {
        Binding(
            get: { draft.softAvoidances?.contains(avoidance) == true },
            set: { isSelected in
                var values = draft.softAvoidances ?? []
                values.removeAll { $0 == avoidance }
                if isSelected { values.append(avoidance) }
                draft.softAvoidances = values
            }
        )
    }

    private func save() {
        do {
            try HikingPreferenceProfileValidatorV1.validate(draft)
        } catch {
            validationMessage = "One or more choices are outside the supported range."
            return
        }

        isSaving = true
        validationMessage = nil
        Task {
            let didSave = await onSave(draft)
            isSaving = false
            if didSave {
                dismiss()
            } else {
                validationMessage = "Your changes could not be saved. Please try again."
            }
        }
    }
}

private struct ComfortPreset: Identifiable, CaseIterable {
    let id: String
    let title: String
    let subtitle: String
    let value: HikingComfortableOutingV1

    static let allCases = [
        Self(
            id: "short-distance",
            title: "5–10 km",
            subtitle: "A shorter outing",
            value: .distanceKilometers(minimum: 5, maximum: 10)
        ),
        Self(
            id: "day-distance",
            title: "10–15 km",
            subtitle: "A balanced day hike",
            value: .distanceKilometers(minimum: 10, maximum: 15)
        ),
        Self(
            id: "long-distance",
            title: "15–25 km",
            subtitle: "A longer day outside",
            value: .distanceKilometers(minimum: 15, maximum: 25)
        ),
        Self(
            id: "short-duration",
            title: "1–2 hours",
            subtitle: "Plan by time",
            value: .durationMinutes(minimum: 60, maximum: 120)
        ),
        Self(
            id: "half-day-duration",
            title: "2–4 hours",
            subtitle: "A relaxed half day",
            value: .durationMinutes(minimum: 120, maximum: 240)
        ),
        Self(
            id: "full-day-duration",
            title: "4–7 hours",
            subtitle: "A fuller day outside",
            value: .durationMinutes(minimum: 240, maximum: 420)
        )
    ]
}

private extension HikingProfileActivityV1 {
    var displayName: String {
        switch self {
        case .hiking: "Hiking"
        case .trailRunning: "Trail running"
        case .biking: "Biking"
        }
    }
}

private enum ProfileLocalizedCopy {
    static func string(_ key: String, locale: Locale) -> String {
        guard let code = locale.language.languageCode?.identifier,
              let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

private extension HikingComfortableOutingV1 {
    func displayName(locale: Locale) -> String {
        switch self {
        case let .distanceKilometers(minimum, maximum):
            let minimumText = minimum.formatted(.number.precision(.fractionLength(minimum.rounded() == minimum ? 0 : 1)).locale(locale))
            let maximumText = maximum.formatted(.number.precision(.fractionLength(maximum.rounded() == maximum ? 0 : 1)).locale(locale))
            return "\(minimumText)–\(maximumText) km"
        case let .durationMinutes(minimum, maximum):
            return "\(Self.duration(minimum, locale: locale))–\(Self.duration(maximum, locale: locale))"
        }
    }

    static func duration(_ minutes: Int, locale: Locale) -> String {
        if minutes % 60 == 0 { return "\(minutes / 60) \(locale.language.languageCode?.identifier == "de" ? "Std." : "hr")" }
        return "\(minutes) min"
    }
}

private extension HikingPreferredRouteShapeV1 {
    var displayName: String {
        switch self {
        case .loop: "Loop"
        case .pointToPoint: "Point to point"
        }
    }
}

private extension HikingRequestedExperienceV1 {
    var displayName: String {
        switch self {
        case .viewpoints: "Viewpoints"
        case .forest: "Forests"
        case .quietNature: "Quiet nature"
        case .waterfalls: "Waterfalls"
        case .lakes: "Lakes"
        case .peaks: "Peaks"
        case .huts: "Huts"
        case .landmarks: "Culture & landmarks"
        }
    }
}

private extension HikingSoftAvoidanceV1 {
    var displayName: String {
        switch self {
        case .steepClimbs: "Steep climbs"
        case .majorRoads: "Major-road walking"
        case .repeatedSections: "Repeated sections"
        }
    }
}
