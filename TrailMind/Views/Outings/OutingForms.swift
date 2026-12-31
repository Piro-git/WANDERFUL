import SwiftUI

/// The common frame of the small sheets around an outing.
struct OutingSheetPage<Header: View, Content: View, Footer: View>: View {
    let title: String
    let doneLabel: String
    /// A sheet that saves with its own button closes with a cross instead.
    var closes = false
    /// Stays above the list, so a field in it never slides away while the list grows.
    @ViewBuilder var header: Header
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header.padding(.horizontal, 20).padding(.vertical, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) { content }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            .background(theme.panel.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if closes {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button(doneLabel) { dismiss() }.fontWeight(.semibold) }
                }
            }
        }
        .tint(theme.meadowText)
    }
}

extension OutingSheetPage where Header == EmptyView {
    init(title: String, doneLabel: String, closes: Bool = false, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(title: title, doneLabel: doneLabel, closes: closes, header: { EmptyView() }, content: content, footer: footer)
    }
}

extension OutingSheetPage where Header == EmptyView, Footer == EmptyView {
    init(title: String, doneLabel: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, doneLabel: doneLabel, header: { EmptyView() }, content: content, footer: { EmptyView() })
    }
}

extension View {
    /// The main button at the bottom of a sheet. Content disappears behind it, not below it.
    func sheetFooter() -> some View { modifier(SheetFooter()) }
}

private struct SheetFooter: ViewModifier {
    @Environment(TrailTheme.self) private var theme
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8).background { theme.panel.ignoresSafeArea() }
    }
}

/// Name, date and length while they are being chosen.
struct OutingDraft: Equatable {
    var title = ""
    var area = ""
    var hasDate = false
    var date = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    var days = 1

    init() {}

    init(outing: Outing) {
        title = outing.title
        area = outing.area ?? ""
        days = outing.dayCount
        if let day = outing.firstDay?.date(minutes: 720) { hasDate = true; date = day }
    }

    /// A first idea for the outing around a tour.
    init(route: TrailRoute, start: Date?, language: AppLanguage) {
        let place = route.location.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        area = Outing.cleanArea(place) ?? ""
        if !place.isEmpty { title = Outing.clean(language == .german ? "Ausflug \(place)" : "Trip to \(place)", limit: Outing.titleLimit) }
        days = max(1, route.hikingDayCount ?? 1)
        if let start, start > .now { hasDate = true; date = start }
    }

    var cleanTitle: String { Outing.clean(title, limit: Outing.titleLimit) }
    var firstDay: OutingDay? { hasDate ? OutingDay(date) : nil }
}

/// What an outing starts with.
struct OutingFields: View {
    @Binding var draft: OutingDraft
    /// A new outing around a tour already knows where it goes.
    var asksForArea = true
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        VStack(spacing: 10) {
            TextField(text("Name, for example Harz weekend", "Name, z. B. Harz-Wochenende"), text: $draft.title)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .submitLabel(.done)
                .padding(.horizontal, 18)
                .frame(minHeight: 60)
                .background(theme.inset, in: .rect(cornerRadius: 24, style: .continuous))
                .accessibilityLabel(text("Name of the trip", "Name des Ausflugs"))
                .accessibilityIdentifier("outing.name")
            if asksForArea {
                HStack(spacing: 12) {
                    Image(systemName: "mappin.and.ellipse").foregroundStyle(theme.selection).accessibilityHidden(true)
                    TextField(text("Where to? Area or place", "Wohin? Region oder Ort"), text: $draft.area)
                        .submitLabel(.done)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityLabel(text("Area or place, optional", "Region oder Ort, freiwillig"))
                        .accessibilityIdentifier("outing.area")
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 54)
                .background(theme.inset, in: .rect(cornerRadius: 24, style: .continuous))
            }
            VStack(spacing: 0) {
                Toggle(text("Date is set", "Termin steht fest"), isOn: $draft.hasDate.animation(.smooth))
                    .tint(theme.selection)
                    .frame(minHeight: 54)
                    .accessibilityIdentifier("outing.hasDate")
                if draft.hasDate {
                    Divider()
                    let title = draft.days > 1 ? text("First day", "Erster Tag") : text("Day", "Tag")
                    ControlRow(title: title) {
                        DatePicker(title, selection: $draft.date, displayedComponents: .date).accessibilityIdentifier("outing.date")
                    }
                }
                Divider()
                Stepper(value: $draft.days, in: 1...Outing.dayLimit) {
                    Text(draft.days == 1 ? text("1 day", "1 Tag") : text("\(draft.days) days", "\(draft.days) Tage")).monospacedDigit()
                }
                .frame(minHeight: 54)
                .accessibilityIdentifier("outing.days")
            }
            .padding(.horizontal, 18)
            .background(theme.inset, in: .rect(cornerRadius: 24, style: .continuous))
        }
        .foregroundStyle(theme.ink)
        .environment(\.locale, languageController.language.locale)
    }
}

/// Starts an outing or changes its name and date.
struct OutingFormSheet: View {
    var outing: Outing?
    var onCreate: (Outing) -> Void = { _ in }
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft: OutingDraft

    init(outing: Outing? = nil, onCreate: @escaping (Outing) -> Void = { _ in }) {
        self.outing = outing
        self.onCreate = onCreate
        _draft = State(initialValue: outing.map(OutingDraft.init(outing:)) ?? OutingDraft())
    }

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        OutingSheetPage(title: outing == nil ? text("New trip", "Neuer Ausflug") : text("Name, area and date", "Name, Region und Termin"), doneLabel: "", closes: true) {
            if outing == nil, !dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 4) {
                    BuddyView(pose: .map, motion: .lively).frame(width: 104, height: 112)
                    SpeechBubble(tail: 0.1) {
                        Text(text("What shall we call it?", "Wie soll er heißen?")).font(.wanderfulCardTitle)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
            OutingFields(draft: $draft)
        } footer: {
            Button(outing == nil ? text("Create trip", "Ausflug anlegen") : text("Save", "Sichern"), action: save)
                .buttonStyle(.sun)
                .disabled(draft.cleanTitle.isEmpty)
                .accessibilityIdentifier("outing.save")
                .sheetFooter()
        }
        .roomyDetents([.height(outing == nil ? 604 : 484), .large])
    }

    private func save() {
        if let outing {
            appModel.outings.change(outing.id) { outing in
                outing.title = draft.cleanTitle
                outing.area = Outing.cleanArea(draft.area)
                outing.firstDay = draft.firstDay
                outing.setDays(draft.days)
            }
            dismiss()
        } else if let created = appModel.outings.create(title: draft.cleanTitle, area: draft.area, firstDay: draft.firstDay, dayCount: draft.days) {
            dismiss()
            onCreate(created)
        }
    }
}

/// Day, start and meeting point of one tour.
struct OutingTimesSheet: View {
    let outing: Outing
    let tourID: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss
    @State private var day: Int
    @State private var start: Date
    @State private var meets: Bool
    @State private var meeting: Date
    @State private var place: String

    init(outing: Outing, tourID: UUID) {
        self.outing = outing
        self.tourID = tourID
        let tour = outing.tours.first { $0.id == tourID }
        func clock(_ minutes: Int) -> Date { OutingDay(.now).date(minutes: minutes) ?? .now }
        let start = tour?.startMinutes ?? OutingTour.defaultStartMinutes
        _day = State(initialValue: tour?.day ?? 0)
        _start = State(initialValue: clock(start))
        _meets = State(initialValue: tour?.meetingMinutes != nil || tour?.meetingPlace != nil)
        _meeting = State(initialValue: clock(tour?.meetingMinutes ?? max(0, start - 15)))
        _place = State(initialValue: tour?.meetingPlace ?? "")
    }

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        let words = OutingWords(language: languageController.language)
        OutingSheetPage(title: text("When and where", "Wann und wo"), doneLabel: "", closes: true) {
            VStack(spacing: 0) {
                if outing.dayCount > 1 {
                    ControlRow(title: text("Day", "Tag")) {
                        LabeledContent(text("Day", "Tag")) {
                            Picker(text("Day", "Tag"), selection: $day) {
                                ForEach(0..<outing.dayCount, id: \.self) { Text(words.dayName($0, of: outing)).tag($0) }
                            }
                            .accessibilityIdentifier("outing.times.day")
                        }
                    }
                    Divider()
                }
                ControlRow(title: text("Start of the tour", "Start der Tour")) {
                    DatePicker(text("Start of the tour", "Start der Tour"), selection: $start, displayedComponents: .hourAndMinute)
                }
                Divider()
                Toggle(text("Meet beforehand", "Vorher treffen"), isOn: $meets.animation(.smooth))
                    .tint(theme.selection)
                    .frame(minHeight: 54)
                    .accessibilityIdentifier("outing.times.meets")
                if meets {
                    Divider()
                    ControlRow(title: text("Meet at", "Treffen um")) {
                        DatePicker(text("Meet at", "Treffen um"), selection: $meeting, displayedComponents: .hourAndMinute)
                    }
                    Divider()
                    TextField(text("Where? For example at the church", "Wo? Zum Beispiel am Marktplatz"), text: $place)
                        .submitLabel(.done)
                        .frame(minHeight: 54)
                        .accessibilityIdentifier("outing.times.place")
                }
            }
            .padding(.horizontal, 18)
            .background(theme.inset, in: .rect(cornerRadius: 24, style: .continuous))
            .environment(\.locale, languageController.language.locale)
            if meets {
                Text(outing.sharing == nil
                     ? text("The meeting point stays on this iPhone unless you send the plan.", "Der Treffpunkt bleibt auf diesem iPhone, solange du den Plan nicht verschickst.")
                     : text("Everybody in the group sees the meeting point.", "Alle in der Gruppe sehen den Treffpunkt."))
                    .font(.footnote)
                    .foregroundStyle(theme.inkSecondary)
            }
        } footer: {
            Button(text("Save", "Sichern"), action: save).buttonStyle(.sun).accessibilityIdentifier("outing.times.save").sheetFooter()
        }
        .roomyDetents([.height(560), .large])
    }

    private func save() {
        func minutes(_ date: Date) -> Int { Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date) }
        appModel.outings.change(outing.id) { outing in
            guard let index = outing.tours.firstIndex(where: { $0.id == tourID }) else { return }
            outing.tours[index].day = min(day, outing.dayCount - 1)
            outing.tours[index].startMinutes = minutes(start)
            outing.tours[index].meetingMinutes = meets ? minutes(meeting) : nil
            let clean = Outing.clean(place, limit: OutingTour.placeLimit)
            outing.tours[index].meetingPlace = meets && !clean.isEmpty ? clean : nil
        }
        dismiss()
    }
}

/// Who comes along. Names stay on the phone until the person shares the outing; the plan can be sent as a message.
struct OutingPeopleSheet: View {
    let id: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @State private var name = ""
    @FocusState private var isWriting: Bool

    private var language: AppLanguage { languageController.language }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    var body: some View {
        OutingSheetPage(title: text("Who’s coming?", "Wer kommt mit?"), doneLabel: text("Done", "Fertig")) {
            if let outing = appModel.outings.outing(id), outing.members.count < Outing.memberLimit { addRow }
        } content: {
            if let outing = appModel.outings.outing(id) {
                VStack(spacing: 0) {
                    row(look: nil, name: text("You", "Du")) { EmptyView() }
                    ForEach(outing.members) { member in
                        Divider().padding(.leading, 76)
                        let answersAlone = outing.answersAlone(member.id)
                        row(look: member.look, name: member.name, detail: answersAlone ? text("Has the app", "Plant selbst mit") : nil,
                            onChange: answersAlone ? nil : { change(member) }) {
                            if !answersAlone || outing.sharing?.isOwner == true { Button { appModel.outings.change(id) { $0.remove(member: member.id) } } label: {
                                Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(theme.inkSecondary).frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(text("Remove \(member.name)", "\(member.name) entfernen"))
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                .background(theme.inset, in: .rect(cornerRadius: 26, style: .continuous))
                .animation(.smooth(duration: 0.25), value: outing.members)
                Text(outing.sharing != nil
                     ? text("Everybody in the group sees these names. You can vote for people without the app.", "Alle in der Gruppe sehen diese Namen. Für Leute ohne App kannst du mit abstimmen.")
                     : outing.isTogether
                     ? text("Tap a Buddy to give it another look. Names stay on this iPhone.", "Tippe auf einen Buddy, um ihn umzuziehen. Namen bleiben auf diesem iPhone.")
                     : text("Names stay on this iPhone. Your friends don’t need the app.", "Namen bleiben auf diesem iPhone. Deine Freunde brauchen die App nicht."))
                    .font(.footnote)
                    .foregroundStyle(theme.inkSecondary)
                ShareLink(item: message(outing)) {
                    Label(text("Send the plan as a message", "Plan als Nachricht schicken"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.quietLip)
                .accessibilityIdentifier("outing.send")
            }
        } footer: {
            if let shared = appModel.sharedOutings, let outing = appModel.outings.outing(id), !isWriting {
                NavigationLink { OutingInvitePage(id: id, shared: shared) } label: {
                    Text(outing.sharing == nil ? text("Plan together", "Zusammen planen") : text("Invite friends", "Freunde einladen"))
                }
                .buttonStyle(.sun)
                .accessibilityIdentifier("outing.share")
                .sheetFooter()
            }
        }
        .roomyDetents([appModel.sharedOutings == nil ? .medium : .fraction(0.7), .large])
    }

    private var addRow: some View {
        HStack(spacing: 10) {
            TextField(text("Name", "Name"), text: $name)
                .textContentType(.givenName)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($isWriting)
                .onSubmit(add)
                .padding(.horizontal, 18)
                .frame(minHeight: 56)
                .background(theme.inset, in: Capsule())
                .accessibilityIdentifier("outing.person.name")
            Button(action: add) {
                Image(systemName: "plus").font(.title3.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 56, height: 56).background(theme.selection, in: Circle())
            }
            .buttonStyle(PressableStyle(scale: 0.92))
            .disabled(cleanName.isEmpty)
            .opacity(cleanName.isEmpty ? 0.5 : 1)
            .accessibilityLabel(text("Add person", "Person hinzufügen"))
            .accessibilityIdentifier("outing.person.add")
        }
    }

    private func row<Trailing: View>(look: BuddyLook?, name: String, detail: String? = nil, onChange: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 14) {
            if let onChange {
                Button(action: onChange) { BuddyAvatar(look: look, size: 48) }
                    .buttonStyle(PressableStyle(scale: 0.88))
                    .sensoryFeedback(.selection, trigger: look)
                    .accessibilityLabel(text("Change \(name)’s Buddy", "Buddy von \(name) umziehen"))
            } else {
                BuddyAvatar(look: look, size: 48)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
                if let detail { Text(detail).font(.footnote).foregroundStyle(theme.inkSecondary) }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(minHeight: 64)
    }

    private var cleanName: String { Outing.clean(name, limit: OutingMember.nameLimit) }

    private func add() {
        guard !cleanName.isEmpty else { return }
        let person = cleanName
        appModel.outings.change(id) { outing in
            guard outing.members.count < Outing.memberLimit else { return }
            let looks = Self.looks
            outing.members.append(OutingMember(id: UUID(), name: person, look: looks[outing.members.count % looks.count]))
        }
        name = ""
        isWriting = true
    }

    /// The next ready-made look, so everybody can be told apart.
    private func change(_ member: OutingMember) {
        let looks = Self.looks
        let next = looks[((looks.firstIndex(of: member.look) ?? -1) + 1) % looks.count]
        appModel.outings.change(id) { outing in
            guard let index = outing.members.firstIndex(where: { $0.id == member.id }) else { return }
            outing.members[index].look = next
        }
    }

    private static let looks = [BuddyPreset.bloom, .bike, .summit, .winter, .trailRun, .explorer, .rain, .scout].map(\.look)

    private func message(_ outing: Outing) -> String {
        OutingWords(language: language).message(for: outing) { id in
            appModel.savedRoute(id).map { route in
                let copy = RouteLocalizedCopy(route: route, language: language)
                return (copy.headline, "\(copy.distance), \(copy.duration), ↑ \(copy.climb)")
            }
        }
    }
}

/// Puts a saved tour on a day.
struct SavedTourPicker: View {
    let outing: Outing
    let day: Int
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        let routes = appModel.savedRoutes.snapshots.map(\.route).filter { route in !outing.tours.contains { $0.id == route.id } }
        OutingSheetPage(title: text("Saved tours", "Gespeicherte Touren"), doneLabel: "", closes: true) {
            LazyVStack(spacing: 10) {
                ForEach(routes) { route in
                    let copy = RouteLocalizedCopy(route: route, language: languageController.language)
                    Button {
                        Task {
                            _ = await appModel.put(route, into: outing.id, day: day)
                            dismiss()
                        }
                    } label: {
                        layout {
                            OutingMapThumb(route: route, size: 72)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(copy.headline).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
                                Text("\(copy.distance) · \(copy.duration) · ↑ \(copy.climb)").font(.subheadline).foregroundStyle(theme.inkSecondary)
                            }
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(8)
                        .background(theme.inset, in: .rect(cornerRadius: 26, style: .continuous))
                        .contentShape(.rect(cornerRadius: 26))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("outing.pick.\(route.id.uuidString.lowercased())")
                }
            }
        } footer: { EmptyView() }
        .roomyDetents([.medium, .large])
    }
}
