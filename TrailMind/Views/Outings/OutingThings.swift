import SwiftUI

/// Who brings what. Open things wait for the first person who taps "Mach ich".
struct OutingThingsSection: View {
    let outing: Outing
    let words: OutingWords
    let onAdd: () -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func text(_ english: String, _ german: String) -> String { words.language == .german ? german : english }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text("Who brings what?", "Wer bringt was mit?"))
                .font(.wanderfulCardTitle)
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 6)
                .accessibilityAddTraits(.isHeader)
            let columns = dynamicTypeSize.isAccessibilitySize ? 1 : 3
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), spacing: 10) {
                ForEach(outing.things) { OutingThingCard(outing: outing, thing: $0, words: words) }
                if outing.things.count < Outing.thingLimit { addCard }
            }
        }
        .padding(.top, 22)
        .animation(.smooth(duration: 0.25), value: outing.things)
    }

    private var addCard: some View {
        Button(action: onAdd) {
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(theme.onToken)
                    .frame(width: 46, height: 46)
                    .background(theme.token, in: Circle())
                Text(text("Something else", "Noch etwas"))
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(theme.ink)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 126)
            .background { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(theme.tileLine, style: StrokeStyle(lineWidth: 2, dash: [7, 6])) }
            .contentShape(.rect(cornerRadius: 26))
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("outing.addThing")
    }
}

private struct OutingThingCard: View {
    let outing: Outing
    let thing: OutingThing
    let words: OutingWords
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme

    private func text(_ english: String, _ german: String) -> String { words.language == .german ? german : english }
    private var bringer: OutingHead? { outing.heads.first { $0.id == thing.bringer } }
    private var bringerName: String {
        thing.bringer == outing.ownID ? text("You", "Du") : outing.members.first { $0.id == thing.bringer }?.name ?? ""
    }

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let item = thing.item { WanderfulItemImage(item, size: 46) } else {
                    WanderfulIconImage(.saved, size: 40).frame(minHeight: 46)
                }
            }
            Text(words.thing(thing))
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .accessibilityHidden(true)
            who
        }
        .padding(.horizontal, 6)
        .padding(.top, 10)
        .padding(.bottom, 5)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .top)
        .background(theme.panel, in: .rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var who: some View {
        if let bringer {
            Menu { choices } label: {
                HStack(spacing: 5) {
                    BuddyAvatar(look: bringer.look, size: 28, background: theme.inset)
                    Text(bringerName).font(.system(.footnote)).foregroundStyle(theme.inkSecondary).lineLimit(1)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityLabel(text("\(words.thing(thing)), brought by \(bringerName)", "\(words.thing(thing)), bringt \(bringerName) mit"))
            .accessibilityIdentifier("outing.thing.\(identifier)")
        } else {
            Menu { choices } label: {
                Text(text("I’ll do it", "Mach ich"))
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.onToken)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .background(theme.token, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            } primaryAction: {
                assign(outing.ownID)
            }
            .accessibilityLabel(text("\(words.thing(thing)), I’ll do it", "\(words.thing(thing)), mach ich"))
            .accessibilityIdentifier("outing.thing.\(identifier)")
        }
    }

    private var identifier: String { thing.kind?.rawValue ?? "own" }

    @ViewBuilder private var choices: some View {
        // Somebody with their own app takes or returns a job themselves.
        if thing.bringer.map(outing.answersAlone) != true {
            Section(text("Who brings it?", "Wer bringt es mit?")) {
                Button(text("I do", "Ich")) { assign(outing.ownID) }
                ForEach(outing.members.filter { !outing.answersAlone($0.id) }) { member in Button(member.name) { assign(member.id) } }
                if thing.bringer != nil { Button(text("Still open", "Noch offen")) { assign(nil) } }
            }
        }
        Button(text("Remove from the list", "Von der Liste nehmen"), systemImage: "trash", role: .destructive) {
            appModel.outings.change(outing.id) { $0.things.removeAll { $0.id == thing.id } }
        }
    }

    private func assign(_ member: UUID?) {
        appModel.outings.change(outing.id) { outing in
            guard let index = outing.things.firstIndex(where: { $0.id == thing.id }) else { return }
            outing.things[index].bringer = member
        }
    }
}

/// Adds something to bring: a known thing with one tap, or the person's own words.
struct OutingThingSheet: View {
    let id: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var own = ""

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        let words = OutingWords(language: languageController.language)
        let used = Set(appModel.outings.outing(id)?.things.compactMap(\.kind) ?? [])
        OutingSheetPage(title: text("What else?", "Was noch?"), doneLabel: text("Done", "Fertig")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 150 : 100), spacing: 10)], spacing: 10) {
                ForEach(OutingThing.Kind.allCases.filter { !used.contains($0) }, id: \.self) { kind in
                    Button { add(OutingThing(kind: kind)) } label: {
                        VStack(spacing: 5) {
                            WanderfulItemImage(OutingThing(kind: kind).item ?? .map, size: 42)
                            Text(words.name(of: kind)).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 92)
                    }
                    .buttonStyle(LipTileStyle())
                    .accessibilityIdentifier("outing.kind.\(kind.rawValue)")
                }
            }
            HStack(spacing: 10) {
                TextField(text("Something of your own", "Etwas Eigenes"), text: $own)
                    .submitLabel(.done)
                    .onSubmit(addOwn)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 56)
                    .background(theme.inset, in: Capsule())
                    .accessibilityIdentifier("outing.ownThing")
                Button(action: addOwn) {
                    Image(systemName: "plus").font(.title3.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 56, height: 56).background(theme.selection, in: Circle())
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .disabled(cleanOwn.isEmpty)
                .opacity(cleanOwn.isEmpty ? 0.5 : 1)
                .accessibilityLabel(text("Add", "Hinzufügen"))
            }
        }
        .roomyDetents([.medium, .large])
    }

    private var cleanOwn: String { Outing.clean(own, limit: OutingThing.labelLimit) }

    private func addOwn() {
        guard !cleanOwn.isEmpty else { return }
        add(OutingThing(label: cleanOwn))
    }

    private func add(_ thing: OutingThing) {
        appModel.outings.change(id) { outing in
            guard outing.things.count < Outing.thingLimit else { return }
            outing.things.append(thing)
        }
        dismiss()
    }
}
