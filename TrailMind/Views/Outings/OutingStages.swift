import SwiftUI

/// The days of a tour inside an outing, with their weekdays.
struct OutingStages: View {
    let route: TrailRoute
    let day: Int
    let outing: Outing
    let words: OutingWords
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @State private var stages: [HikingStage] = []
    @State private var dayEnd: DayEnd?

    var body: some View {
        TripStages(route: route, stages: stages, language: words.language, fill: theme.panel, nightFill: theme.inset, identifier: "outing.stage", onEnd: { dayEnd = DayEnd(day: $0) }) {
            words.numberedDay(day + $0, of: outing)
        }
        .task(id: route.stagesID) { stages = HikingStage.of(route) }
        .dayEndSheet($dayEnd, of: route) { route in Task { await appModel.updateSavedTour(route) } }
    }
}

/// The easiest way into a trip of several days: everything at once.
struct OutingWholeTrip: View {
    let outing: Outing
    let words: OutingWords
    let onPlan: () -> Void
    let onTalk: () -> Void
    @Environment(TrailTheme.self) private var theme

    private func text(_ english: String, _ german: String) -> String { words.language == .german ? german : english }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(outing.dayCount == 2 ? text("Both days in one go", "Beide Tage auf einmal") : text("All \(outing.dayCount) days in one go", "Alle \(outing.dayCount) Tage auf einmal"))
                    .font(.wanderfulCardTitle)
                    .foregroundStyle(theme.ink)
                Text(text("Wanderful suggests the start, where each day ends and the finish. The next day begins there.",
                          "Wanderful schlägt dir Start, Tagesziele und Ziel vor. Am nächsten Tag geht es dort weiter."))
                    .font(.subheadline)
                    .foregroundStyle(theme.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Button(text("Plan the whole trip", "Ganze Tour planen"), action: onPlan)
                .buttonStyle(.sun)
                .accessibilityIdentifier("outing.planAll")
            Button(text("Talk it over with Buddy", "Mit Buddy besprechen"), action: onTalk)
                .buttonStyle(.quietLip)
                .accessibilityIdentifier("outing.talk")
        }
        .padding(18)
        .background(theme.panel, in: .rect(cornerRadius: 30, style: .continuous))
    }
}
