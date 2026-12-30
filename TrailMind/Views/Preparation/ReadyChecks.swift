import SwiftUI

/// What is left to do before leaving. Kept apart from the things in the pack.
struct ReadyChecks: View {
    let list: PackingList
    let words: ReadyWords
    let conditions: TourConditions?
    let forecastCheckedAt: Date?
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func text(_ english: String, _ german: String) -> String { words.text(english, german) }

    var body: some View {
        let checks = list.checks
        let done = checks.filter { list.isPacked($0.id) }.count
        VStack(alignment: .leading, spacing: 0) {
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text(text("Before we go", "Vor dem Losgehen"))
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(theme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(text("\(done) of \(checks.count)", "\(done) von \(checks.count)"))
                    .font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(theme.inkSecondary)
            }
            .padding(.bottom, 4)
            ForEach(checks, id: \.self) { check in
                ReadyRow(picture: picture(check), title: title(check), detail: detail(check), isOn: list.isPacked(check.id),
                         states: (text("Done", "Erledigt"), text("Not done", "Offen"))) { list.toggle(check.id) }
                    .accessibilityIdentifier("preparation.check." + check.rawValue)
            }
            ForEach(list.state.enrichment?.checks ?? [], id: \.self) { check in
                HStack(spacing: 12) {
                    WanderfulItemImage(.star, size: 34).padding(4)
                    Text(LocalizedStringKey(check.text)).font(.subheadline).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 56)
            }
        }
        .disabled(list.isBlocked)
    }

    private func picture(_ check: DepartureCheck) -> WanderfulItemImage.Item {
        switch check {
        case .charge: .power
        case .offline: .map
        case .forecast: .cloud
        case .rules: .sign
        case .water: .water
        case .share: .chat
        case .overnight: list.state.stay == .camping ? .tent : .hut
        }
    }

    private func title(_ check: DepartureCheck) -> String {
        switch check {
        case .charge: text("Charge the phone", "Handy laden")
        case .offline: text("Save a map for offline use", "Karte offline sichern")
        case .forecast: text("Check the forecast again", "Wetter noch mal prüfen")
        case .rules: text("Check rules and trail conditions", "Regeln und Wegzustand prüfen")
        case .water: text("Work out where to get water", "Wasser unterwegs klären")
        case .share: text("Tell someone the route", "Jemandem die Route sagen")
        case .overnight: list.state.stay == .camping ? text("Check where camping is allowed", "Klären, wo Zelten erlaubt ist") : text("Confirm the hut", "Hütte bestätigen")
        }
    }

    private func detail(_ check: DepartureCheck) -> String? {
        switch check {
        case .charge: text("and the power bank", "und die Powerbank")
        case .offline: text("in case there is no signal", "falls es kein Netz gibt")
        case .forecast: forecastCheckedAt.map { text("last checked at \(words.time($0))", "zuletzt um \(words.time($0)) geprüft") } ?? text("right before you leave", "kurz vor dem Start")
        case .rules: text("closures, dogs, nature reserves", "Sperrungen, Hunde, Schutzgebiete")
        case .water: text("we have not checked the sources", "Quellen sind nicht geprüft")
        case .share: conditions.flatMap { $0.dark == nil ? nil : text("back at about \(words.time($0.end))", "Rückkehr gegen \(words.time($0.end))") } ?? text("and when you will be back", "und wann du zurück bist")
        case .overnight: list.state.stay == .camping ? text("and how to store food", "und wie du Essen lagerst") : text("booking, meals, blankets", "Buchung, Essen, Decken")
        }
    }
}

/// Where the list comes from and what it does not know.
struct ReadyFinePrint: View {
    let words: ReadyWords
    let explainsLocation: Bool
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(words.text("The list is general advice for this route and your choices. We have not checked trail conditions, water, access or places to sleep. Look over it again before every start.",
                            "Die Liste ist ein allgemeiner Vorschlag für diese Route und deine Auswahl. Wegzustand, Wasser, Zugang und Schlafplätze haben wir nicht geprüft. Geh sie vor jedem Start noch einmal durch."))
            if explainsLocation { Text(RouteDetailPage.guidanceLocationNotice) }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(PreparationSource.allCases, id: \.self) { source in
                    Link(destination: source.url) {
                        Text(LocalizedStringKey(source.title)).fontWeight(.semibold).multilineTextAlignment(.leading).frame(minHeight: 44, alignment: .leading)
                    }
                }
            }
            .tint(theme.meadowText)
        }
        .font(.footnote)
        .foregroundStyle(theme.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }
}
