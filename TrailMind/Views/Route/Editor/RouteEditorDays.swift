import SwiftUI

/// The days of a tour while it is changed, side by side. Minus and plus move the end of a
/// day to the next place on the way; tapping the day shows every place.
struct RouteEditorDays: View {
    let stages: [HikingStage]
    let moves: [Int: DayMoves]
    /// Where the tour ends, for the last day.
    let finish: String?
    let words: RouteEditorWords
    let onSelect: (Int) -> Void
    let onMove: (_ day: Int, _ longer: Bool) -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) { cards }
        } else if stages.count > 3 {
            ScrollView(.horizontal) { HStack(spacing: 8) { cards }.padding(.horizontal, 20) }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -20)
        } else {
            HStack(spacing: 8) { cards }
        }
    }

    private var cards: some View {
        ForEach(stages) { stage in
            VStack(spacing: 4) {
                Button { onSelect(stage.id) } label: { day(stage) }
                    .buttonStyle(.plain)
                    .accessibilityLabel([words.day(stage.id), words.length(stage.kilometers), end(of: stage).map { words.text("to \($0)", "bis \($0)") }].compactMap(\.self).joined(separator: ", "))
                    .accessibilityHint(words.text("Shows where the day ends.", "Zeigt, wo der Tag endet."))
                    .accessibilityIdentifier("editor.day.\(stage.id)")
                if !moves.isEmpty {
                    HStack(spacing: 4) {
                        step(stage.id, longer: false, to: moves[stage.id]?.shorter)
                        step(stage.id, longer: true, to: moves[stage.id]?.longer)
                    }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .frame(width: stages.count > 3 && !dynamicTypeSize.isAccessibilitySize ? 112 : nil)
            .background(theme.inset, in: .rect(cornerRadius: 20, style: .continuous))
        }
    }

    private func day(_ stage: HikingStage) -> some View {
        VStack(spacing: 0) {
            Text(words.day(stage.id)).font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(theme.changeText)
            Text(words.length(stage.kilometers)).font(.system(.headline, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
                .contentTransition(.numericText())
            Text(end(of: stage) ?? " ").font(.caption).foregroundStyle(theme.inkSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, minHeight: 56)
        .contentShape(.rect)
    }

    private func end(of stage: HikingStage) -> String? {
        RouteLocalizedCopy.shortPlace(stage.id == stages.count ? finish : stage.town?.name)
    }

    private func step(_ day: Int, longer: Bool, to choice: DayEndChoice?) -> some View {
        Button { onMove(day, longer) } label: {
            Image(systemName: longer ? "plus" : "minus")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(theme.ink.opacity(choice == nil ? 0.25 : 1))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(theme.panel.opacity(choice == nil ? 0.5 : 1), in: .rect(cornerRadius: 14, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .disabled(choice == nil)
        .accessibilityLabel(longer ? words.text("Make day \(day) longer", "Tag \(day) länger") : words.text("Make day \(day) shorter", "Tag \(day) kürzer"))
        .accessibilityIdentifier("editor.day.\(day)." + (longer ? "longer" : "shorter"))
    }
}

/// Other places on the way at which a day could end, in walking order.
struct RouteEditorDayEnds: View {
    let choices: [DayEndChoice]
    let words: RouteEditorWords
    let onChoose: (DayEndChoice) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 8) { chips }
        } else {
            ScrollViewReader { reader in
                ScrollView(.horizontal) { HStack(spacing: 8) { chips }.padding(.horizontal, 20) }
                    .scrollIndicators(.hidden)
                    .padding(.horizontal, -20)
                    .onAppear { reader.scrollTo(choices.first(where: \.isCurrent)?.id, anchor: .center) }
            }
        }
    }

    private var chips: some View {
        ForEach(choices) { choice in
            Button { onChoose(choice) } label: {
                VStack(spacing: 1) {
                    Text(choice.town.name).font(.system(.subheadline, design: .rounded, weight: .bold)).lineLimit(1)
                    Text(words.length(choice.kilometers)).font(.footnote).monospacedDigit().opacity(0.8)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 54)
            }
            .buttonStyle(LipTileStyle(isOn: choice.isCurrent, cornerRadius: 18))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(choice.isCurrent ? .isSelected : [])
            .accessibilityIdentifier("editor.dayEnd.\(choice.id)")
            .id(choice.id)
        }
    }
}
