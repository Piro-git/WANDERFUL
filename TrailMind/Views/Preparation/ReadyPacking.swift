import SwiftUI

/// What goes into the pack, with the things this tour needs most on top.
struct ReadyPacking: View {
    let list: PackingList
    let words: PackingWords
    /// Most important for this tour, in order.
    let essentials: [String]
    /// The route goes over several days while the list is made for one.
    let suggestsOvernight: Bool
    let offersExtras: Bool

    @Environment(TrailTheme.self) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isEditing = false
    @State private var showsStowed = false

    private func text(_ english: String, _ german: String) -> String { words.words.text(english, german) }
    private var animation: Animation? { reduceMotion ? nil : .smooth(duration: 0.3) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let failure = list.failure { ReadyNote(symbol: "exclamationmark.triangle.fill", text: message(failure)).padding(.top, 8) }
            VStack(alignment: .leading, spacing: 0) {
                overnightQuestion
                if list.state.revisionNotice {
                    ReadyNote(symbol: "sparkle", text: text("There is something new on the list.", "Auf der Liste ist etwas Neues."), action: text("Got it", "Alles klar")) { list.acknowledgeRevision() }
                        .padding(.top, 8)
                }
                groups
                PackingOwn(list: list, words: words.words).padding(.top, 6)
                if offersExtras { PackingExtras(list: list, words: words.words).padding(.top, 6) }
            }
            .disabled(list.isBlocked)
            .opacity(list.failure == .unreadable ? 0.5 : 1)
        }
        .animation(animation, value: isEditing)
        .animation(animation, value: list.active.map(\.id))
        .animation(animation, value: list.state.revisionNotice)
    }

    private func message(_ failure: PackingList.Failure) -> String {
        switch failure {
        case .unreadable: text("Your saved list could not be read. It stays unchanged. Try again after updating the app.",
                               "Deine gespeicherte Liste konnte nicht gelesen werden. Sie bleibt unverändert. Versuche es nach einem App-Update noch einmal.")
        case .notSaved: text("Your changes could not be saved. Please try again.", "Deine Änderungen konnten nicht gesichert werden. Bitte versuche es noch einmal.")
        }
    }

    // MARK: Head

    private var header: some View {
        let progress = list.progress
        let count = text("\(progress.packed) of \(progress.total)", "\(progress.packed) von \(progress.total)")
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            Text(text("Into the pack", "In den Rucksack"))
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            progressRow(count)
        }
        .frame(minHeight: 44)
    }

    private func progressRow(_ count: String) -> some View {
        HStack(spacing: 4) {
            Text(count)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(theme.inkSecondary)
                .contentTransition(.numericText())
                .animation(animation, value: count)
                .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .accessibilityLabel(text("\(count) packed", "\(count) eingepackt"))
                .accessibilityIdentifier("preparation.progress")
            if isEditing {
                Button(text("Done", "Fertig")) { isEditing = false }
                    .buttonStyle(OutingPillStyle(isOn: true))
                    .padding(.leading, 6)
                    .accessibilityIdentifier("preparation.edit.done")
            } else {
                more
            }
        }
    }

    private var more: some View {
        Menu {
            Button(text("Edit list", "Liste ändern"), systemImage: "slider.horizontal.3") { isEditing = true }
            if list.input.isHiking { stayPicker.pickerStyle(.inline) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.bold))
                .foregroundStyle(theme.inkSecondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .padding(.trailing, -10)
        .disabled(list.isBlocked)
        .accessibilityLabel(text("Change the list", "Liste ändern"))
        .accessibilityValue(list.input.isHiking ? name(list.state.stay) : "")
        .accessibilityIdentifier("preparation.more")
    }

    private var stayPicker: some View {
        Picker(text("Kind of tour", "Art der Tour"), selection: Binding(get: { list.state.stay }, set: { list.setStay($0) })) {
            ForEach(PreparationStay.allCases) { Text(name($0)).tag($0) }
        }
    }

    /// Asks only when the answer matters.
    @ViewBuilder private var overnightQuestion: some View {
        if suggestsOvernight, list.input.isHiking {
            HStack(spacing: 10) {
                Text(text("Where will you sleep?", "Wo übernachtest du?")).font(.subheadline).foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Menu { stayPicker } label: {
                    HStack(spacing: 6) {
                        Text(list.state.stay == .day ? text("Choose", "Auswählen") : name(list.state.stay))
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.onToken)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(theme.token, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .accessibilityLabel(text("Kind of tour", "Art der Tour"))
                .accessibilityValue(name(list.state.stay))
                .accessibilityIdentifier("preparation.stay")
            }
        }
    }

    private func name(_ stay: PreparationStay) -> String {
        switch stay {
        case .day: text("Day tour", "Tagestour")
        case .camping: text("With a tent", "Mit Zelt")
        case .hut: text("With a hut", "Mit Hütte")
        }
    }

    // MARK: Things

    private struct Group: Identifiable {
        let id: String
        let title: String?
        let items: [PreparationItem]
    }

    private var groupedItems: [Group] {
        // Things packed on an earlier visit wait below; while editing everything is in its place.
        let shown = list.active.filter { isEditing || !list.isStowed($0.id) }
        let first = essentials.compactMap { id in shown.first { $0.id == id } }
        let rest = shown.filter { item in !essentials.contains(item.id) }
        func placed(_ placement: PreparationPlacement) -> [PreparationItem] { rest.filter { $0.placement == placement } }
        return [
            Group(id: "first", title: nil, items: first),
            Group(id: "wear", title: text("To wear", "Zum Anziehen"), items: placed(.wear)),
            Group(id: "pack", title: text("Also in the pack", "Außerdem in den Rucksack"), items: placed(.pack)),
            Group(id: "overnight", title: text("For the night", "Für die Nacht"), items: placed(.overnight)),
            Group(id: "personal", title: text("Your own things", "Deine Sachen"), items: placed(.personal))
        ].filter { !$0.items.isEmpty }
    }

    private var groups: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(groupedItems) { group in
                if let title = group.title { ReadyGroupTitle(title: title) }
                ForEach(group.items) { item in
                    if isEditing { editor(item) } else { row(item) }
                }
            }
            if isEditing { excluded } else { stowed }
        }
    }

    private func row(_ item: PreparationItem) -> some View {
        ReadyRow(picture: PackingWords.picture(item), title: words.name(item, locale: locale), detail: words.reason(item), isOn: list.isPacked(item.id),
                 states: (text("Packed", "Eingepackt"), text("Not packed", "Nicht eingepackt"))) { list.toggle(item.id) }
            .accessibilityIdentifier("preparation.item." + item.id)
    }

    @ViewBuilder private var stowed: some View {
        let items = list.active.filter { list.isStowed($0.id) }
        if !items.isEmpty {
            Button { withAnimation(animation) { showsStowed.toggle() } } label: {
                HStack(spacing: 12) {
                    WanderfulItemImage(.pack, size: 34).frame(width: 42, height: 42)
                    Text(text("Already in: \(items.count)", "Schon drin: \(items.count)")).font(.body.weight(.semibold)).foregroundStyle(theme.ink)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(theme.inkSecondary)
                        .rotationEffect(.degrees(showsStowed ? 180 : 0)).frame(width: 30)
                }
                .frame(minHeight: 56)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsStowed ? text("Expanded", "Aufgeklappt") : text("Collapsed", "Zugeklappt"))
            .accessibilityIdentifier("preparation.showPacked")
            if showsStowed { ForEach(items) { row($0) } }
        }
    }

    // MARK: Changing the list

    private func editor(_ item: PreparationItem) -> some View {
        PackingEditorRow(item: item, title: words.name(item, locale: locale), words: words.words,
                         water: item.id == "water" ? words.waterLitres : nil, list: list)
    }

    @ViewBuilder private var excluded: some View {
        let items = list.excluded
        if !items.isEmpty {
            ReadyGroupTitle(title: text("Stays at home", "Bleibt zu Hause"))
            ForEach(items) { item in
                let name = words.name(item, locale: locale)
                Button { list.restore(item.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(theme.selection).frame(width: 42, height: 44)
                        Text(name).font(.body.weight(.semibold)).foregroundStyle(theme.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 52)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text("Put \(name) back on the list", "\(name) wieder auf die Liste"))
                .accessibilityIdentifier("preparation.restore." + item.id)
            }
        }
    }
}

/// One line that is ticked off: a picture, a name and why.
struct ReadyRow: View {
    let picture: WanderfulItemImage.Item
    let title: String
    let detail: String?
    let isOn: Bool
    let states: (on: String, off: String)
    let toggle: () -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                // The largest text needs the whole line.
                if !dynamicTypeSize.isAccessibilitySize {
                    WanderfulItemImage(picture, size: 34)
                        .padding(4)
                        .background(theme.inset, in: .rect(cornerRadius: 14, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(theme.ink)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(theme.inkSecondary) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                RoundCheck(isOn: isOn)
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle(scale: 0.985))
        .sensoryFeedback(.impact(weight: .light), trigger: isOn)
        .accessibilityLabel([title, detail].compactMap(\.self).joined(separator: ", "))
        .accessibilityValue(isOn ? states.on : states.off)
    }
}

struct ReadyGroupTitle: View {
    let title: String
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        Text(title)
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(theme.inkSecondary)
            .padding(.top, 16)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A short message inside the card.
struct ReadyNote: View {
    let symbol: String
    let text: String
    var action: String?
    var onAction: () -> Void = {}
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Image(systemName: symbol).foregroundStyle(theme.changeText).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action { Button(action, action: onAction).buttonStyle(OutingPillStyle()) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 14 : 8)
        .frame(minHeight: 52)
        .background(theme.inset, in: .rect(cornerRadius: 20, style: .continuous))
    }
}

// MARK: Editing

private struct PackingEditorRow: View {
    let item: PreparationItem
    let title: String
    let words: ReadyWords
    let water: Double?
    let list: PackingList
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft = ""
    @FocusState private var isNaming: Bool

    private var isOwn: Bool { item.id.hasPrefix("custom.") }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button { isOwn ? list.delete(item.id) : list.exclude(item.id) } label: {
                Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(theme.change).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(words.text("Take \(title) off the list", "\(title) von der Liste nehmen"))
            .accessibilityIdentifier("preparation.exclude." + item.id)
            VStack(alignment: .leading, spacing: 4) {
                if isOwn {
                    TextField(title, text: $draft)
                        .font(.body.weight(.semibold))
                        .submitLabel(.done)
                        .focused($isNaming)
                        .onAppear { draft = item.label }
                        .onSubmit(rename)
                        .onChange(of: isNaming) { _, isNaming in if !isNaming { rename() } }
                        .frame(minHeight: 44)
                        .accessibilityLabel(words.text("Name", "Name"))
                        .accessibilityIdentifier("preparation.rename." + item.id)
                } else {
                    if let water { stepper(water) } else {
                        Text(title).font(.body.weight(.semibold)).foregroundStyle(theme.ink).frame(minHeight: 44)
                    }
                    Text(LocalizedStringKey(item.reason)).font(.subheadline).foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, -10)
                        .padding(.bottom, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }

    private func stepper(_ litres: Double) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text(title).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(theme.ink).contentTransition(.numericText())
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            Stepper(words.text("Your amount of water", "Deine Wassermenge"), value: Binding(get: { litres }, set: { list.setWater($0) }), in: 0.5...10, step: 0.5)
                .labelsHidden()
                .accessibilityValue(words.litres(litres))
                .accessibilityIdentifier("preparation.water")
        }
        .frame(minHeight: 44)
        .padding(.bottom, 6)
    }

    private func rename() {
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { draft = item.label; return }
        list.rename(item.id, to: draft)
    }
}

/// Own things, typed or taken from earlier trips.
private struct PackingOwn: View {
    let list: PackingList
    let words: ReadyWords
    @Environment(TrailTheme.self) private var theme
    @State private var draft = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.body.weight(.bold)).foregroundStyle(theme.onToken)
                    .frame(width: 42, height: 42)
                    .background(theme.token, in: .rect(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                TextField(words.text("Add something of your own", "Eigenes dazupacken"), text: $draft)
                    .submitLabel(.done)
                    .focused($isTyping)
                    .onSubmit(add)
                    .frame(minHeight: 56)
                    .accessibilityIdentifier("preparation.addOwn")
                if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(words.text("Add", "Dazu"), action: add)
                        .buttonStyle(OutingPillStyle(isOn: true))
                        .accessibilityIdentifier("preparation.addOwn.confirm")
                }
            }
            .contentShape(.rect)
            .onTapGesture { isTyping = true }
            let recent = list.recentSuggestions
            if !recent.isEmpty {
                WrappingChipLayout(spacing: 8) {
                    ForEach(recent, id: \.self) { label in
                        Button("+ " + label) { list.add(label) }
                            .buttonStyle(OutingPillStyle())
                            .accessibilityLabel(words.text("Add \(label) again", "\(label) wieder einpacken"))
                    }
                }
            }
        }
    }

    private func add() {
        list.add(draft)
        draft = ""
    }
}

/// Optional extras, asked for by the traveller and only with permission.
private struct PackingExtras: View {
    let list: PackingList
    let words: ReadyWords
    @Environment(TrailTheme.self) private var theme
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @State private var asksPermission = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if OnlinePlanningConsent.isGranted() { list.requestExtras() } else { asksPermission = true }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        if list.extras == .loading { ProgressView() } else { Image(systemName: "sparkles").font(.body.weight(.bold)).foregroundStyle(theme.onToken) }
                    }
                    .frame(width: 42, height: 42)
                    .background(theme.token, in: .rect(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(words.text("Ideas for extras", "Ideen für Extras")).font(.body.weight(.semibold)).foregroundStyle(theme.ink)
                        Text(status).font(.subheadline).foregroundStyle(theme.inkSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 56)
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle(scale: 0.985))
            .disabled(list.extras == .loading)
            .accessibilityIdentifier("preparation.suggest")
            Text(OnlinePlanningConsentCopy(language: words.language).packingDisclosure)
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $asksPermission) {
            OnlinePlanningPermissionSheet(purpose: .packing) { list.requestExtras() }
        }
        .onChange(of: consentVersion) { _, version in
            if !OnlinePlanningConsent.isGranted(storedVersion: version) { list.cancelExtras() }
        }
        .onDisappear { list.cancelExtras() }
    }

    private var status: String {
        switch list.extras {
        case .idle: words.text("Ask the AI", "Die KI fragen")
        case .loading: words.text("Thinking …", "Ich überlege …")
        case .added(0): words.text("No more ideas for this tour", "Keine weiteren Ideen für diese Tour")
        case let .added(count): count == 1 ? words.text("One idea is on the list", "Eine Idee steht auf der Liste") : words.text("\(count) ideas are on the list", "\(count) Ideen stehen auf der Liste")
        case .failed: words.text("Not available right now. Your list is unchanged.", "Gerade nicht erreichbar. Deine Liste bleibt, wie sie ist.")
        }
    }
}
