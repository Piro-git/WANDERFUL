import SwiftUI

/// Where each day of a tour begins and ends, in short words.
struct TripStageCopy {
    let route: TrailRoute
    let stages: [HikingStage]
    let language: AppLanguage

    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    static func stages(of route: TrailRoute) -> [HikingStage] {
        guard let days = route.hikingDayCount, days > 1 else { return [] }
        return HikingStage.plan(path: route.path, days: days,
                                stays: route.routeStays?.isStale() == false ? (route.routeStays?.candidates ?? []) : [], towns: route.stageTowns)
    }

    /// "Wehlen bis Rathen"
    func way(_ stage: HikingStage) -> String {
        let index = stage.id - 1
        let from = index == 0 ? RouteLocalizedCopy.shortPlace(route.waypoints.first?.name) : stages.indices.contains(index - 1) ? name(stages[index - 1]) : nil
        let to = stage.id == stages.count ? RouteLocalizedCopy.shortPlace(route.waypoints.last?.name) : name(stage)
        return switch (from, to) {
        case let (from?, to?) where from == to: text("Round trip from \(to)", "Runde ab \(to)")
        case let (from?, to?): text("\(from) to \(to)", "\(from) bis \(to)")
        case let (nil, to?): text("To \(to)", "Bis \(to)")
        case let (from?, nil): text("From \(from)", "Ab \(from)")
        case (nil, nil): text("Along the route", "Weiter auf der Route")
        }
    }

    /// "Tagesziele: Rathen und Hohnstein". Only where a day ends, never the promise of a bed.
    var dayEnds: String? {
        let names = stages.dropLast().compactMap(name)
        guard !names.isEmpty, names.count == stages.count - 1 else { return nil }
        return names.count == 1 ? text("Day 1 ends: \(names[0])", "Tagesziel: \(names[0])")
            : text("Days end: ", "Tagesziele: ") + names.formatted(.list(type: .and).locale(language.locale))
    }

    private func name(_ stage: HikingStage) -> String? { RouteLocalizedCopy.shortPlace(stage.town?.name) }
}

/// A tour over several days, day by day: each one starts where the last one ended.
struct TripStages: View {
    let route: TrailRoute
    let stages: [HikingStage]
    let language: AppLanguage
    let fill: Color
    let identifier: String
    let dayTitle: (Int) -> String
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        let copy = RouteLocalizedCopy(route: route, language: language)
        let words = TripStageCopy(route: route, stages: stages, language: language)
        VStack(spacing: 0) {
            ForEach(stages) { stage in
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        Text("\(stage.id)")
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                            .foregroundStyle(theme.onToken)
                            .frame(minWidth: 36, minHeight: 36)
                            .background(theme.token, in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(dayTitle(stage.id - 1))
                                .font(.system(.footnote, weight: .semibold))
                                .foregroundStyle(theme.changeText)
                            Text(words.way(stage)).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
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
                    .accessibilityIdentifier("\(identifier).\(stage.id)")
                    if stage.id < stages.count { Divider().padding(.leading, 50) }
                }
            }
        }
        .padding(.horizontal, 14)
        .background(fill, in: .rect(cornerRadius: 26, style: .continuous))
    }
}
