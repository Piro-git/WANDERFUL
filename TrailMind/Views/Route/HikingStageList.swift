import SwiftUI

struct HikingStageList: View {
    let stages: [HikingStage]
    let count: Int
    let copy: RouteLocalizedCopy
    let open: (HikingStage) -> Void
    let onNight: (Int) -> Void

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
                        if stage.id < stages.count {
                            night(stage)
                            Divider().overlay(.white.opacity(0.16))
                        }
                    }
                }
                .valleyGroup()
                VStack(alignment: .leading, spacing: 6) {
                    Text(copy.text("Breaks follow the route. Check access, overnight permission and availability separately.",
                                   "Etappenpunkte liegen auf der Route. Prüfe Zugang, Übernachtungserlaubnis und Verfügbarkeit separat."))
                    if stages.contains(where: { $0.town != nil }) {
                        Text(copy.text("Places to stay come from OpenStreetMap. Free beds are not checked.",
                                       "Unterkünfte stammen aus OpenStreetMap. Freie Betten sind nicht geprüft."))
                    }
                }
                .font(.footnote)
                .foregroundStyle(.white)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func destination(_ stage: HikingStage) -> String {
        if stage.id == count { return copy.route.waypoints.last?.name ?? copy.text("Finish", "Ziel") }
        let km = copy.distance(stage.finishKilometers)
        if let town = stage.town {
            return town.kind == .place
                ? copy.text("To \(town.name) · \(km) total", "Bis \(town.name) · insgesamt \(km)")
                : copy.text("To the area of \(town.name) · \(km) total", "Bis in die Nähe von \(town.name) · insgesamt \(km)")
        }
        return copy.text("Break after \(km) total", "Etappenende nach insgesamt \(km)")
    }

    private func night(_ stage: HikingStage) -> some View {
        let words = NightWords(language: copy.language)
        return Button { onNight(stage.id) } label: {
            HStack(spacing: 12) {
                Image(systemName: "moon.stars.fill").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(words.title(stage)).font(.system(.subheadline, design: .rounded, weight: .bold))
                    Text(([words.detail(stage)] + [offset(stage.town)].compactMap(\.self)).joined(separator: ", ")).font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 50)
            .background(.white.opacity(0.12), in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 8)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityHint(words.text("Change where the day ends and see places to stay.", "Ändere das Tagesziel und sieh dir Unterkünfte an."))
        .accessibilityIdentifier("route.night.\(stage.id)")
    }

    /// The centre of a village right on the route needs no extra note.
    private func offset(_ town: StageTown?) -> String? {
        guard let town, town.offsetMeters >= 150 else { return nil }
        let meters = Int((Double(town.offsetMeters) / 50).rounded()) * 50
        return copy.text("about \(meters) m off the route", "etwa \(meters) m neben der Route")
    }
}
