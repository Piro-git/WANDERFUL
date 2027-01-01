import SwiftUI

/// Names and numbers for the night between two days of a tour. Never the promise of a bed.
struct NightWords {
    let language: AppLanguage

    func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    /// "Nacht in Bad Schandau"
    func title(_ stage: HikingStage) -> String {
        guard let town = stage.town else { return text("Night \(stage.id)", "Nacht \(stage.id)") }
        return town.kind == .place ? text("Night in \(town.name)", "Nacht in \(town.name)") : text("Night near \(town.name)", "Nacht bei \(town.name)")
    }

    func detail(_ stage: HikingStage) -> String {
        guard let town = stage.town else { return text("Choose where the day ends", "Tagesziel wählen") }
        return lodgings(of: town) ?? text("See places to stay", "Unterkünfte ansehen")
    }

    /// Nil when nobody has looked yet.
    func lodgings(of town: StageTown) -> String? {
        switch town.lodgings {
        case 0: town.stays == nil ? nil : text("No place to stay on the map", "Keine Unterkunft auf der Karte")
        case 1: text("1 place to stay", "1 Unterkunft")
        default: text("\(town.lodgings) places to stay", "\(town.lodgings) Unterkünfte")
        }
    }

    func length(_ kilometers: Double) -> String {
        kilometers.formatted(.number.precision(.fractionLength(1)).locale(language.locale)) + " km"
    }

    func kind(_ kind: StageStay.Kind) -> String {
        switch kind {
        case .hotel: "Hotel"
        case .hostel: "Hostel"
        case .motel: "Motel"
        case .guestHouse: text("Guest house", "Pension")
        case .hut: text("Mountain hut", "Berghütte")
        case .campsite: text("Campsite", "Campingplatz")
        }
    }

    func symbol(_ kind: StageStay.Kind) -> String {
        switch kind {
        case .hotel, .hostel, .motel, .guestHouse: "bed.double.fill"
        case .hut: "house.fill"
        case .campsite: "tent.fill"
        }
    }

    /// A straight line, rounded the way people say it.
    func distance(_ meters: Int) -> String {
        if meters < 75 { return text("right there", "direkt am Tagesziel") }
        if meters < 1000 { return text("\(Int((Double(meters) / 50).rounded()) * 50) m away", "\(Int((Double(meters) / 50).rounded()) * 50) m entfernt") }
        return text("\(length(Double(meters) / 1000)) away", "\(length(Double(meters) / 1000)) entfernt")
    }
}

/// Where one day of a tour ends, and where one could sleep there.
struct DayEndSheet: View {
    let day: Int
    let onChange: (TrailRoute) -> Void
    /// Opens the map to put the day's end anywhere else.
    let onMap: (() -> Void)?

    @State private var model: RouteEditorModel
    private let canSearch: Bool
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss

    init(route: TrailRoute, day: Int, client: (any RouteEditServing)?, language: AppLanguage, onChange: @escaping (TrailRoute) -> Void, onMap: (() -> Void)? = nil) {
        // The sheet keeps its own copy and hands every change on at once.
        _model = State(initialValue: RouteEditorModel(route: route, client: client, language: language))
        canSearch = client != nil && RouteEditing.isOffered(for: route)
        self.day = day
        self.onChange = onChange
        self.onMap = onMap
    }

    private var words: NightWords { NightWords(language: languageController.language) }
    private func text(_ english: String, _ german: String) -> String { words.text(english, german) }

    var body: some View {
        let stage = model.stages.first { $0.id == day }
        OutingSheetPage(title: text("End of day \(day)", "Ende von Tag \(day)"), doneLabel: text("Done", "Fertig")) {
            if let stage {
                ends(stage)
                beds(stage)
            }
        } footer: {
            if let onMap {
                Button(text("Change on the map", "Auf der Karte ändern"), systemImage: "map") { dismiss(); onMap() }
                    .buttonStyle(.quietLip)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .sheetFooter()
                    .accessibilityIdentifier("dayEnd.map")
            }
        }
        .roomyDetents([.fraction(0.72), .large])
        .onChange(of: model.index) { onChange(model.route) }
        .onDisappear(perform: model.cancel)
        .sheet(isPresented: $model.needsPermission, onDismiss: model.declinePermissionIfWaiting) {
            OnlinePlanningPermissionSheet(onAllow: model.continueAfterPermission)
        }
        .accessibilityIdentifier("dayEnd.sheet")
    }

    // MARK: The place

    @ViewBuilder private func ends(_ stage: HikingStage) -> some View {
        let choices = model.route.dayEndChoices(for: day)
        if stage.town == nil {
            Text(text("Day \(day) ends after \(words.length(stage.kilometers)). No place is chosen for it yet.",
                      "Tag \(day) endet nach \(words.length(stage.kilometers)). Ein Ort dafür ist noch nicht gewählt."))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        if choices.count > 1 || (stage.town == nil && !choices.isEmpty) {
            VStack(spacing: 8) { ForEach(choices, content: option) }
        } else if let town = stage.town {
            VStack(alignment: .leading, spacing: 2) {
                Text(town.name).font(.wanderfulScreenTitle).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Text(text("After \(words.length(stage.kilometers))", "Nach \(words.length(stage.kilometers))")).font(.subheadline).foregroundStyle(theme.inkSecondary)
            }
        }
    }

    private func option(_ choice: DayEndChoice) -> some View {
        Button { model.endDay(day, at: choice) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(choice.town.name).font(.wanderfulRowTitle)
                    Text(text("Day \(day): \(words.length(choice.kilometers)), day \(day + 1): \(words.length(choice.nextKilometers))",
                              "Tag \(day): \(words.length(choice.kilometers)), Tag \(day + 1): \(words.length(choice.nextKilometers))"))
                        .font(.subheadline)
                        .monospacedDigit()
                        .opacity(0.8)
                    if let lodgings = words.lodgings(of: choice.town) { Text(lodgings).font(.subheadline).opacity(0.8) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if choice.isCurrent { Image(systemName: "checkmark").font(.body.weight(.bold)) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
        }
        .buttonStyle(LipTileStyle(isOn: choice.isCurrent, cornerRadius: 24))
        .disabled(model.isWorking)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(choice.isCurrent ? .isSelected : [])
        .accessibilityIdentifier("dayEnd.option.\(choice.id)")
    }

    // MARK: Places to sleep

    @ViewBuilder private func beds(_ stage: HikingStage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(stage.town.map { text("Sleep in \($0.name)", "Schlafen in \($0.name)") } ?? text("Places to stay", "Unterkünfte"))
                .font(.wanderfulCardTitle)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let stays = stage.town?.stays, !stays.isEmpty {
                VStack(spacing: 0) {
                    ForEach(stays) { stay in
                        StageStayRow(stay: stay, words: words)
                        if stay.id != stays.last?.id { Divider().padding(.leading, 52) }
                    }
                }
                .padding(.horizontal, 14)
                .background(theme.inset, in: .rect(cornerRadius: 24, style: .continuous))
                note(text("Ask there whether a bed is free. Distances are in a straight line.",
                          "Ob etwas frei ist, erfährst du nur dort. Entfernungen in Luftlinie."))
            } else if stage.town?.stays != nil {
                note(text("The map shows no place to stay here. Choose another village or ask locally.",
                          "Auf der Karte ist hier keine Unterkunft eingetragen. Wähle einen anderen Ort oder frag vor Ort nach."))
            } else {
                search(stage)
            }
            Text("© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL")
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
        }
        .padding(.top, 6)
    }

    @ViewBuilder private func search(_ stage: HikingStage) -> some View {
        if model.isWorking {
            HStack(spacing: 10) {
                ProgressView()
                Text(text("Looking for places to stay …", "Ich suche Unterkünfte …")).foregroundStyle(theme.ink)
            }
            .frame(minHeight: 44)
        } else {
            note(model.remark == nil ? text("I haven't looked for places to stay yet.", "Nach Unterkünften habe ich hier noch nicht gesucht.")
                 : text("I can't reach the map data right now. Try again in a minute.", "Die Kartendaten sind gerade nicht erreichbar. Versuch es in einer Minute noch mal."))
            if canSearch {
                Button(text("Look for places to stay", "Unterkünfte suchen"), systemImage: "magnifyingglass", action: model.lookForPlacesToStay)
                    .buttonStyle(.quietLip)
                    .accessibilityIdentifier("dayEnd.search")
            }
        }
    }

    private func note(_ words: String) -> some View {
        Text(words).font(.subheadline).foregroundStyle(theme.inkSecondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// One place to sleep. Tapping it offers the ways to reach it.
private struct StageStayRow: View {
    let stay: StageStay
    let words: NightWords
    @Environment(TrailTheme.self) private var theme
    @Environment(\.openURL) private var openURL

    var body: some View {
        Menu {
            if let website = stay.website { Button(words.text("Website", "Website"), systemImage: "safari") { openURL(website) } }
            if let call { Button(words.text("Call \(stay.phone ?? "")", "\(stay.phone ?? "") anrufen"), systemImage: "phone") { openURL(call) } }
            if let map { Button(words.text("Open in Maps", "In Karten öffnen"), systemImage: "map") { openURL(map) } }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: words.symbol(stay.kind))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.onToken)
                    .frame(width: 38, height: 38)
                    .background(theme.token, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(stay.name).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
                    Text(words.kind(stay.kind) + ", " + words.distance(stay.meters)).font(.subheadline).foregroundStyle(theme.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "ellipsis").font(.body.weight(.bold)).foregroundStyle(theme.inkSecondary).accessibilityHidden(true)
            }
            .padding(.vertical, 9)
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dayEnd.stay")
    }

    private var call: URL? {
        stay.phone.flatMap { URL(string: "tel:" + $0.filter { $0.isNumber || $0 == "+" }) }
    }

    private var map: URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [URLQueryItem(name: "ll", value: "\(stay.coordinate.latitude),\(stay.coordinate.longitude)"), URLQueryItem(name: "q", value: stay.name)]
        return components?.url
    }
}

/// Which day's end is being looked at.
struct DayEnd: Identifiable, Equatable {
    let day: Int
    var id: Int { day }
}

extension View {
    /// The sheet for one day's end. `onMap` runs once the sheet has gone.
    func dayEndSheet(_ dayEnd: Binding<DayEnd?>, of route: TrailRoute?, onChange: @escaping (TrailRoute) -> Void, onMap: (() -> Void)? = nil) -> some View {
        modifier(DayEndPresentation(dayEnd: dayEnd, route: route, onChange: onChange, onMap: onMap))
    }
}

private struct DayEndPresentation: ViewModifier {
    @Binding var dayEnd: DayEnd?
    let route: TrailRoute?
    let onChange: (TrailRoute) -> Void
    let onMap: (() -> Void)?
    @Environment(\.routeEditClient) private var routeEditClient
    @Environment(AppLanguageController.self) private var languageController
    @State private var opensMap = false

    func body(content: Content) -> some View {
        content.sheet(item: $dayEnd, onDismiss: {
            guard opensMap else { return }
            opensMap = false
            onMap?()
        }) { end in
            if let route {
                DayEndSheet(route: route, day: end.day, client: routeEditClient ?? BackendRouteEditClient.standard, language: languageController.language,
                            onChange: onChange, onMap: onMap == nil ? nil : { opensMap = true })
            }
        }
    }
}
