import SwiftUI

/// A tour over several days, day by day: each one starts where the last one ended.
struct OutingStages: View {
    let route: TrailRoute
    let day: Int
    let outing: Outing
    let words: OutingWords
    @Environment(TrailTheme.self) private var theme
    @State private var stages: [HikingStage] = []

    private func text(_ english: String, _ german: String) -> String { words.language == .german ? german : english }

    var body: some View {
        let copy = RouteLocalizedCopy(route: route, language: words.language)
        VStack(spacing: 0) {
            ForEach(stages) { stage in
                HStack(spacing: 14) {
                    Text("\(stage.id)")
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .foregroundStyle(theme.onToken)
                        .frame(minWidth: 36, minHeight: 36)
                        .background(theme.token, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(words.numberedDay(day + stage.id - 1, of: outing))
                            .font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(theme.changeText)
                        Text(way(stage)).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
                        Text(copy.distance(stage.kilometers) + (stage.ascent.map { " · ↑ \($0) m" } ?? ""))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(theme.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("outing.stage.\(stage.id)")
                if stage.id < stages.count { Divider().padding(.leading, 50) }
            }
        }
        .padding(.horizontal, 14)
        .background(theme.panel, in: .rect(cornerRadius: 26, style: .continuous))
        .task(id: route.id) {
            guard let days = route.hikingDayCount else { return stages = [] }
            stages = HikingStage.plan(path: route.path, days: days,
                                      stays: route.routeStays?.isStale() == false ? (route.routeStays?.candidates ?? []) : [], towns: route.stageTowns)
        }
    }

    private func way(_ stage: HikingStage) -> String {
        let from = stage.id == 1 ? short(route.waypoints.first?.name) : stages[stage.id - 2].town?.name
        let to = stage.id == stages.count ? short(route.waypoints.last?.name) : stage.town?.name
        return switch (from, to) {
        case let (from?, to?): text("\(from) to \(to)", "\(from) bis \(to)")
        case let (nil, to?): text("To \(to)", "Bis \(to)")
        case let (from?, nil): text("From \(from)", "Ab \(from)")
        case (nil, nil): text("Along the route", "Weiter auf der Route")
        }
    }

    private func short(_ name: String?) -> String? {
        let first = name?.split(separator: ",").first?.trimmingCharacters(in: .whitespaces) ?? ""
        return first.isEmpty ? nil : first
    }
}

/// The easiest way into a trip of several days: everything at once.
struct OutingWholeTrip: View {
    let outing: Outing
    let words: OutingWords
    let onPlan: () -> Void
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
        }
        .padding(18)
        .background(theme.panel, in: .rect(cornerRadius: 30, style: .continuous))
    }
}
