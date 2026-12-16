import SwiftUI

struct RouteLocalConditionsView: View {
    @Environment(TrailTheme.self) private var theme
    let conditions: RouteLocalConditions?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 14) {
                Label("Before you set off", systemImage: "leaf")
                    .font(.wanderfulSection)
                if let conditions {
                    let stale = conditions.needsRefresh(at: context.date)
                    let status: LocalizedStringKey = if !conditions.hasCheckedSources {
                        "No local source could be checked for this route."
                    } else if stale {
                        "Saved information needs a fresh check."
                    } else {
                        "A limited check of local sources."
                    }
                    Text(status)
                        .font(.subheadline.weight(.medium))
                        .accessibilityIdentifier("route.conditions.status")
                    if conditions.hasCheckedSources {
                        let timing: LocalizedStringKey = conditions.visitTime == nil
                             ? "No hiking date was provided. These reports describe the checked time, not a future trip."
                             : "Reports were compared with your planned start. Conditions can still change."
                        Text(timing)
                            .font(.caption).foregroundStyle(theme.inkSecondary)
                    } else {
                        Text("Review official local notices, weather and signs before starting.")
                            .font(.caption).foregroundStyle(theme.inkSecondary)
                    }
                    if conditions.sources.contains(where: { $0.reason == "final_itinerary_changed" }) {
                        Text("The route changed after the local search. Added areas or stops have not been checked.")
                            .font(.subheadline).foregroundStyle(theme.inkSecondary)
                    }
                    if conditions.hasCheckedSources && conditions.notices.isEmpty {
                        Text("No relevant report was returned by the listed sources. This does not confirm that paths are open.")
                            .font(.subheadline).foregroundStyle(theme.inkSecondary)
                    }
                    ForEach(Array(conditions.notices.prefix(3))) { notice in
                        noticeRow(notice, stale: stale)
                    }
                    if conditions.notices.count > 3 {
                        DisclosureGroup {
                            ForEach(Array(conditions.notices.dropFirst(3))) { notice in
                                noticeRow(notice, stale: stale).padding(.top, 10)
                            }
                        } label: {
                            Text("More local reports (\(conditions.notices.count - 3))").frame(minHeight: 44, alignment: .leading)
                        }.font(.subheadline)
                    }
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(conditions.sources) { source in
                                VStack(alignment: .leading, spacing: 3) {
                                    if let url = source.url {
                                        Link(destination: url) { Text(source.name).frame(minHeight: 44, alignment: .leading) }
                                    } else { Text(source.name) }
                                    let coverage: LocalizedStringKey = source.state == "checked" ? "Checked within the search area; coverage is limited."
                                         : source.state == "unavailable" ? "Could not be checked." : "Not checked for this area."
                                    Text(coverage)
                                        .foregroundStyle(theme.inkSecondary)
                                }
                            }
                            Text("Check weather, local rules and signs before starting. A lack of reports is not an assurance of access or safety.")
                                .foregroundStyle(theme.inkSecondary)
                        }.font(.caption).padding(.top, 8)
                    } label: {
                        Text("Sources and coverage").frame(minHeight: 44, alignment: .leading)
                    }.font(.subheadline)
                    if let research = conditions.researchEvidence, research.isAvailable(at: context.date) {
                        DynamicRouteEvidenceView(stops: [], explanation: nil, research: research)
                    }
                    if conditions.hasCheckedSources, let checked = PlanningEvidenceDate.parse(conditions.checkedAt) {
                        Text("Checked: \(checked.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption2).foregroundStyle(theme.inkSecondary)
                    }
                } else {
                    Text("Current local conditions have not been checked for this route.")
                        .font(.subheadline).accessibilityIdentifier("route.conditions.status")
                    Text("Review official local notices, weather and signs before starting.")
                        .font(.caption).foregroundStyle(theme.inkSecondary)
                }
            }
            .wanderfulCard()
            .accessibilityIdentifier("route.conditions")
        }
    }

    private func noticeRow(_ notice: RouteLocalConditions.Notice, stale: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(notice.title).font(.system(.subheadline, design: .rounded, weight: .bold))
            Text(notice.areaLabel).font(.caption)
            let location: LocalizedStringKey = notice.spatial == "route" ? "The route intersects the reported area."
                 : notice.spatial == "area" ? "Reported in the surrounding area; route impact is unconfirmed."
                 : "Location could not be matched to the route."
            Text(location)
                .font(.caption).foregroundStyle(theme.inkSecondary)
            Text(validityLabel(notice, stale: stale)).font(.caption.weight(.medium))
            if let start = PlanningEvidenceDate.parse(notice.validFrom),
               let end = PlanningEvidenceDate.parse(notice.validUntil) {
                Text("Applies: \(start.formatted(date: .abbreviated, time: .shortened)) – \(end.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2).foregroundStyle(theme.inkSecondary)
            }
            if let reason = notice.relevanceReason { Text(reason).font(.caption).foregroundStyle(theme.inkSecondary) }
            Text(notice.action).font(.caption)
            if let excerpt = notice.sourceExcerpt {
                DisclosureGroup { Text(excerpt).font(.caption).padding(.top, 6) } label: {
                    Text("Reported details").frame(minHeight: 44, alignment: .leading)
                }.font(.caption)
            }
            Link(destination: notice.source.url) { Text(notice.source.name).frame(minHeight: 44, alignment: .leading) }.font(.caption)
            if let published = PlanningEvidenceDate.parse(notice.publishedAt) {
                Text("Published: \(published.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2).foregroundStyle(theme.inkSecondary)
            } else {
                Text("Publication date not provided.").font(.caption2).foregroundStyle(theme.inkSecondary)
            }
        }.padding(.vertical, 4)
    }

    private func validityLabel(_ notice: RouteLocalConditions.Notice, stale: Bool) -> LocalizedStringKey {
        if stale { return "Saved report — check the source again." }
        switch notice.validity {
        case "active": return "Reported as active for the checked time."
        case "expired": return "The reported period has ended; current access is unconfirmed."
        case "revoked": return "This report was withdrawn; other restrictions may still apply."
        case "conflicting": return "Sources disagree. Confirm the situation with the operator."
        case "future": return "Reported for a later period."
        case "stale": return "The report is too old to confirm current conditions."
        default: return "The applicable period is unconfirmed."
        }
    }
}

#Preview { RouteLocalConditionsView(conditions: nil).environment(TrailTheme()) }
