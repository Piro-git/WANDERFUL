import SwiftUI

/// The next outing on Home: who goes, when, and what is still missing.
struct HomeOutingRow: View {
    let outing: Outing
    let onOpen: () -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var note: String?

    var body: some View {
        let words = OutingWords(language: languageController.language)
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        Button(action: onOpen) {
            layout {
                BuddyHeads(heads: outing.heads, size: 44, ring: .white)
                VStack(alignment: .leading, spacing: 1) {
                    Text(outing.title).font(.wanderfulRowTitle).lineLimit(isLarge ? nil : 1)
                    // Without a day and without a tour, the missing tour is the news.
                    Text([outing.firstDay == nil && outing.tours.isEmpty ? nil : words.soon(outing), note].compactMap(\.self).joined(separator: " · ").capitalizedFirst)
                        .font(.subheadline)
                        .opacity(0.85)
                        .lineLimit(isLarge ? nil : 2)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !isLarge { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7).accessibilityHidden(true) }
            }
            .foregroundStyle(theme.ink)
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .padding(.vertical, isLarge ? 12 : 0)
            .frame(minHeight: 72)
            .contentShape(.rect(cornerRadius: 30))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 30))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.nextOuting")
        .task(id: outing) { note = state() }
    }

    private func state() -> String {
        let german = languageController.language == .german
        guard !outing.tours.isEmpty else { return german ? "noch keine Tour" : "no tour yet" }
        guard let input = appModel.packingInput(for: outing), let progress = PreparationStore().progress(for: input), progress.total > 0 else {
            return german ? "Rucksack packen" : "pack your bag"
        }
        let left = progress.total - progress.packed
        if left == 0 { return german ? "alles gepackt" : "all packed" }
        if progress.packed == 0 { return german ? "Rucksack leer" : "nothing packed" }
        return german ? "noch \(left) einpacken" : "\(left) left to pack"
    }
}
