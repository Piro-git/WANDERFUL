import SwiftUI

/// The days of a longer tour. The chosen one fills the page below.
struct ReadyDays: View {
    let parts: [TrailRoute]
    @Binding var selection: Int
    /// By day, as far as a date and a forecast are known.
    let conditions: [TourConditions?]
    let words: ReadyWords
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isLarge {
                VStack(spacing: 8) { chips }
            } else if parts.count > 4 {
                ScrollViewReader { reader in
                    ScrollView(.horizontal) { HStack(spacing: 8) { chips }.padding(.horizontal, 20) }
                        .scrollIndicators(.hidden)
                        .padding(.horizontal, -20)
                        .onChange(of: selection, initial: true) { reader.scrollTo(selection, anchor: .center) }
                }
            } else {
                HStack(spacing: 8) { chips }
            }
            if parts.indices.contains(selection - 1) { facts(parts[selection - 1]) }
        }
    }

    private var chips: some View {
        ForEach(Array(parts.enumerated()), id: \.element.id) { index, _ in
            let day = index + 1, known = conditions.indices.contains(index) ? conditions[index] : nil
            Button { selection = day } label: {
                HStack(spacing: 7) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(words.text("Day \(day)", "Tag \(day)")).font(.system(.subheadline, design: .rounded, weight: .bold))
                        if let known { Text(words.shortDay(known.start)).font(.footnote).opacity(0.8) }
                    }
                    .lineLimit(1)
                    .fixedSize()
                    if let symbol = symbol(known) { Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.body) }
                    if isLarge { Spacer(minLength: 0) }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(LipTileStyle(isOn: selection == day, cornerRadius: 18))
            .id(day)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([words.text("Day \(day)", "Tag \(day)"), known.map { words.day($0.start) }, known.flatMap(words.status)].compactMap(\.self).joined(separator: ", "))
            .accessibilityAddTraits(selection == day ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("ready.day.\(day)")
        }
    }

    private func facts(_ part: TrailRoute) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(way(part)).font(.wanderfulCardTitle).foregroundStyle(theme.ink)
            Text(words.number(part.distanceKilometers) + " km · ↑ \(part.elevationGainMeters) m").font(.subheadline).monospacedDigit().foregroundStyle(theme.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ready.day.way")
    }

    /// "Rathen bis Hohnstein"
    private func way(_ part: TrailRoute) -> String {
        guard let from = part.waypoints.first?.name, let to = part.waypoints.last?.name else { return part.title }
        return words.text("\(from) to \(to)", "\(from) bis \(to)")
    }

    private func symbol(_ conditions: TourConditions?) -> String? {
        switch conditions?.sky {
        case let .wet(_, _, kind): kind == .snow ? "cloud.snow.fill" : kind == .mixed ? "cloud.sleet.fill" : "cloud.rain.fill"
        case .showers: "cloud.drizzle.fill"
        case .dry: "cloud.sun.fill"
        case nil: nil
        }
    }
}
