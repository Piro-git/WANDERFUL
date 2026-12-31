import SwiftUI

/// Puts a route into an outing, or shows where it already is.
struct AddToOutingSheet: View {
    let route: TrailRoute
    /// When the person has already chosen a time for this route.
    var start: Date?
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Nil stands for a new outing.
    @State private var choice: UUID?
    @State private var day = 0
    @State private var draft = OutingDraft()
    @State private var isReady = false
    @State private var isWorking = false
    @State private var failed = false

    private var language: AppLanguage { languageController.language }
    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }
    private var current: Outing? { appModel.outings.outing(with: route.id) }

    var body: some View {
        let words = OutingWords(language: language)
        let outings = appModel.outings.upcoming()
        OutingSheetPage(title: text("Add to a trip", "In einen Ausflug"), doneLabel: "", closes: true) {
            if !outings.isEmpty {
                VStack(spacing: 8) {
                    ForEach(outings) { outing in option(outing, words: words) }
                    newOption
                }
            }
            if choice == nil {
                OutingFields(draft: $draft, asksForArea: false)
            } else if let outing = choice.flatMap({ appModel.outings.outing($0) }), outing.dayCount > 1 {
                dayPicker(outing, words: words)
            }
            if failed {
                Label(text("The tour could not be saved. Please try again.", "Die Tour konnte nicht gesichert werden. Versuch es noch einmal."), systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(theme.changeText)
            }
        } footer: {
            VStack(spacing: 4) {
                Button(actionTitle, action: finish)
                    .buttonStyle(.sun)
                    .disabled(isWorking || (choice == nil && draft.cleanTitle.isEmpty))
                    .accessibilityIdentifier("outing.add")
                if let current {
                    Button(text("Take out of “\(current.title)”", "Aus „\(current.title)“ nehmen"), role: .destructive) {
                        appModel.outings.remove(route: route.id)
                        dismiss()
                    }
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
                    .accessibilityIdentifier("outing.takeOut")
                }
            }
            .sheetFooter()
        }
        .roomyDetents([.fraction(0.66), .large])
        .onAppear(perform: prepare)
    }

    private var isUnchanged: Bool {
        guard let current else { return false }
        return choice == current.id && current.tours.first { $0.id == route.id }?.day == day
    }

    private var actionTitle: String {
        if isUnchanged { return text("Open trip", "Ausflug öffnen") }
        return choice == nil ? text("Create and add", "Anlegen und hinzufügen") : text("Add tour", "Tour hinzufügen")
    }

    private func option(_ outing: Outing, words: OutingWords) -> some View {
        let isOn = choice == outing.id
        let layout = isLargeText ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return Button {
            choice = outing.id
            day = suggestedDay(in: outing)
        } label: {
            layout {
                BuddyHeads(heads: outing.heads, size: 38, ring: isOn ? theme.token : theme.panel)
                VStack(alignment: .leading, spacing: 1) {
                    Text(outing.title).font(.wanderfulRowTitle)
                    Text(words.dates(of: outing)).font(.subheadline).opacity(0.8)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if isOn { Image(systemName: "checkmark").font(.body.weight(.bold)) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, isLargeText ? 14 : 0)
            .frame(minHeight: 64)
        }
        .buttonStyle(LipTileStyle(isOn: isOn, cornerRadius: 24))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("outing.option")
    }

    private var newOption: some View {
        Button { choice = nil } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.body.weight(.bold)).foregroundStyle(theme.onToken).frame(width: 43, height: 43).background(theme.token, in: Circle())
                Text(text("New trip", "Neuer Ausflug")).font(.wanderfulRowTitle)
                Spacer(minLength: 0)
                if choice == nil { Image(systemName: "checkmark").font(.body.weight(.bold)) }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 64)
        }
        .buttonStyle(LipTileStyle(isOn: choice == nil, cornerRadius: 24))
        .accessibilityAddTraits(choice == nil ? .isSelected : [])
        .accessibilityIdentifier("outing.option.new")
    }

    private func dayPicker(_ outing: Outing, words: OutingWords) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text("Which day?", "An welchem Tag?")).font(.wanderfulCardTitle).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: isLargeText ? 220 : 104), spacing: 8)], spacing: 8) {
                ForEach(0..<outing.dayCount, id: \.self) { index in
                    Button { day = index } label: {
                        Text(words.dayName(index, of: outing)).font(.system(.subheadline, design: .rounded, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(LipTileStyle(isOn: day == index, cornerRadius: 18))
                    .accessibilityAddTraits(day == index ? .isSelected : [])
                    .accessibilityIdentifier("outing.day.\(index)")
                }
            }
        }
    }

    // MARK: Steps

    private func prepare() {
        guard !isReady else { return }
        isReady = true
        draft = OutingDraft(route: route, start: start, language: language)
        let outings = appModel.outings.upcoming()
        guard let outing = current ?? outings.first(where: { $0.id == appModel.outings.target?.outing }) ?? outings.first else { return }
        choice = outing.id
        day = suggestedDay(in: outing)
    }

    /// Where it is now, the day it was planned for, or the first empty one.
    private func suggestedDay(in outing: Outing) -> Int {
        if let tour = outing.tours.first(where: { $0.id == route.id }) { return tour.day }
        if let target = appModel.outings.target, target.outing == outing.id { return min(target.day, outing.dayCount - 1) }
        return (0..<outing.dayCount).first { day in !outing.tours.contains { $0.day == day } } ?? 0
    }

    private func finish() {
        if isUnchanged, let choice { return open(choice) }
        isWorking = true
        failed = false
        Task {
            defer { isWorking = false }
            let isNew = choice == nil
            guard let id = choice ?? appModel.outings.create(title: draft.cleanTitle, firstDay: draft.firstDay, dayCount: draft.days)?.id else {
                failed = true
                return
            }
            guard await appModel.put(route, into: id, day: isNew ? 0 : day) else {
                if isNew { appModel.outings.delete(id) }
                failed = true
                return
            }
            open(id)
        }
    }

    private func open(_ id: UUID) {
        dismiss()
        appModel.outings.opening = id
    }
}
