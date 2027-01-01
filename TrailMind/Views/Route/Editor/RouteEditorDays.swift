import SwiftUI

/// The days of a tour while it is changed. Tapping one shows where it ends.
struct RouteEditorDays: View {
    let stages: [HikingStage]
    let words: RouteEditorWords
    let onSelect: (Int) -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 8) { chips }
        } else if stages.count > 3 {
            ScrollView(.horizontal) { HStack(spacing: 8) { chips } }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
        } else {
            HStack(spacing: 8) { chips }
        }
    }

    private var chips: some View {
        ForEach(stages) { stage in
            Button { onSelect(stage.id) } label: {
                VStack(spacing: 1) {
                    Text(words.day(stage.id)).font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(theme.changeText)
                    Text(words.length(stage.kilometers)).font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit().foregroundStyle(theme.ink)
                        .contentTransition(.numericText())
                }
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(theme.inset, in: .rect(cornerRadius: 16, style: .continuous))
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint(words.text("Shows where the day ends.", "Zeigt, wo der Tag endet."))
            .accessibilityIdentifier("editor.day.\(stage.id)")
        }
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
