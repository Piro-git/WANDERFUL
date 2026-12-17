import SwiftUI

struct HikingStageList: View {
    let stages: [HikingStage]
    let count: Int
    let copy: RouteLocalizedCopy
    let open: (HikingStage) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ValleySectionTitle(title: copy.text("Suggested stages · \(count) days", "Etappenvorschlag · \(count) Tage"))
            if stages.isEmpty {
                Text(copy.text("The route has too few suitable points for this split. Review the full route.",
                               "Für diese Aufteilung fehlen geeignete Etappenpunkte. Prüfe die Gesamtstrecke."))
            } else {
                VStack(spacing: 0) {
                    ForEach(stages) { stage in
                        Button { open(stage) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(copy.text("Day \(stage.id)", "Tag \(stage.id)")).font(.headline)
                                    Text(copy.distance(stage.kilometers) + (stage.ascent.map { " · +\($0) m" } ?? ""))
                                        .font(.subheadline.weight(.semibold))
                                    Text(destination(stage)).font(.subheadline)
                                    if let stay = stage.nearbyStay {
                                        Text(copy.text("Nearby · \(stay)", "In der Nähe · \(stay)")).font(.subheadline)
                                    }
                                }
                                Spacer()
                                Image(systemName: "map").accessibilityHidden(true)
                            }
                            .foregroundStyle(.white)
                            .padding(14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(copy.text("Show stage on the map", "Etappe auf der Karte zeigen"))
                        .accessibilityIdentifier("route.stage.\(stage.id)")
                        if stage.id < count { Divider().overlay(.white.opacity(0.16)) }
                    }
                }
                .valleyGroup()
                Text(copy.text("Breaks follow the route. Check access, overnight permission and availability separately.",
                               "Etappenpunkte liegen auf der Route. Prüfe Zugang, Übernachtungserlaubnis und Verfügbarkeit separat."))
                    .font(.footnote)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func destination(_ stage: HikingStage) -> String {
        if stage.id == count { return copy.route.waypoints.last?.name ?? copy.text("Finish", "Ziel") }
        let km = copy.distance(stage.finishKilometers)
        return copy.text("Break after \(km) total", "Etappenende nach insgesamt \(km)")
    }
}
