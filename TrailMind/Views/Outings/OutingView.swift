import SwiftUI

/// One outing: the group in the evening light, its days, and who brings what.
struct OutingView: View {
    let id: UUID

    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: Sheet?
    @State private var asksToDelete = false
    @State private var asksToStop = false
    @State private var problem: String?
    @Environment(\.scenePhase) private var scenePhase
    @State private var cheer = 0
    @State private var ready: TrailRoute?

    private enum Sheet: Identifiable {
        case edit, people, thing
        case times(UUID)
        case saved(day: Int)
        var id: String {
            switch self {
            case .edit: "edit"
            case .people: "people"
            case .thing: "thing"
            case let .times(id): "times.\(id)"
            case let .saved(day): "saved.\(day)"
            }
        }
    }

    private var language: AppLanguage { languageController.language }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    var body: some View {
        Group {
            if let outing = appModel.outings.outing(id) { page(outing) } else { theme.meadowPage.ignoresSafeArea() }
        }
        .navigationBarTitleDisplayMode(.inline)
        // A deleted outing leaves its page.
        .onChange(of: appModel.outings.outing(id) == nil) { _, isGone in if isGone { dismiss() } }
        .onChange(of: appModel.outings.celebrated, initial: true) { _, celebrated in
            guard celebrated == id else { return }
            appModel.outings.finishCelebration()
            cheer += 1
        }
        .sensoryFeedback(.success, trigger: cheer)
        // Friends may be changing it right now.
        .task(id: [scenePhase == .active, isShared]) {
            if scenePhase == .active, isShared { await appModel.sharedOutings?.follow(id) }
        }
    }

    private var isShared: Bool { appModel.outings.outing(id)?.sharing != nil }

    private func page(_ outing: Outing) -> some View {
        let words = OutingWords(language: language)
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let hero: CGFloat = isLarge ? 230 : 306
        return ScrollView {
            VStack(spacing: 0) {
                OutingHero(outing: outing, cheer: cheer).frame(height: hero)
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(outing.title)
                            .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                            .foregroundStyle(theme.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("outing.title")
                        Text([words.area(of: outing), words.subtitle(of: outing)].compactMap(\.self).joined(separator: " · ")).foregroundStyle(theme.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    if let shared = appModel.sharedOutings { OutingSharingNotice(id: id, shared: shared) }
                    OutingDays(outing: outing, words: words, onTimes: { sheet = .times($0) }, onPrepare: { ready = $0 },
                               onPlan: { plan(outing, day: $0) }, onPlanAll: { plan(outing, day: 0, isWholeTrip: true) }, onTalk: { talk(outing) }, onSaved: { sheet = .saved(day: $0) })
                    if !outing.tours.isEmpty || outing.dayCount == 1 {
                        OutingTalkRow(hasTalk: appModel.talks.talk(of: id) != nil, language: language) { talk(outing) }.padding(.top, 10)
                    }
                    let row = isLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
                    row {
                        if !outing.tours.isEmpty {
                            OutingMoreTours(outing: outing, words: words, onPlan: { plan(outing, day: $0) }, onSaved: { sheet = .saved(day: $0) })
                        }
                        OutingPackingRow(outing: outing) { ready = $0 }
                    }
                    .padding(.top, 10)
                    if outing.isTogether {
                        OutingThingsSection(outing: outing, words: words) { sheet = .thing }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.meadowPage, in: UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous))
                .padding(.top, -34)
            }
            .background(alignment: .top) {
                LandscapeView(landscape: .gold, ground: hero + 50 + 400)
                    .frame(height: hero + 400)
                    .padding(.top, -400)
            }
        }
        .scrollIndicators(.hidden)
        .refreshesOutings(isShared ? appModel.sharedOutings : nil, id)
        .clearsHeroEdge()
        .ignoresSafeArea(edges: .top)
        .background { theme.meadowPage.ignoresSafeArea() }
        .overlay { ConfettiView(trigger: cheer).ignoresSafeArea() }
        .accessibilityIdentifier("outing.page")
        .toolbar { toolbar(outing, words: words) }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .edit: OutingFormSheet(outing: outing)
            case .people: OutingPeopleSheet(id: id)
            case .thing: OutingThingSheet(id: id)
            case let .times(tour): OutingTimesSheet(outing: outing, tourID: tour)
            case let .saved(day): SavedTourPicker(outing: outing, day: day)
            }
        }
        .navigationDestination(item: $ready) { route in
            ReadyView(route: route, start: Binding(get: { appModel.outings.start(of: route.id) }, set: { start in
                if let start { appModel.outings.setStart(start, of: route.id) }
            }), days: appModel.outings.days(of: route.id))
        }
        .confirmationDialog(leaves(outing) ? text("Leave “\(outing.title)”?", "„\(outing.title)“ verlassen?") : text("Delete “\(outing.title)”?", "„\(outing.title)“ löschen?"),
                            isPresented: $asksToDelete, titleVisibility: .visible) {
            Button(leaves(outing) ? text("Leave trip", "Ausflug verlassen") : text("Delete trip", "Ausflug löschen"), role: .destructive) { remove(outing) }
        } message: {
            Text(leaves(outing) ? text("Your votes go with you. The tours stay saved.", "Deine Stimmen gehen mit. Die Touren bleiben gespeichert.")
                 : outing.sharing != nil ? text("Sharing ends and the others keep a copy. The tours stay saved.", "Das Teilen endet, die anderen behalten eine Kopie. Die Touren bleiben gespeichert.")
                 : text("The tours stay saved.", "Die Touren bleiben gespeichert."))
        }
        .confirmationDialog(text("Stop sharing?", "Nicht mehr teilen?"), isPresented: $asksToStop, titleVisibility: .visible) {
            Button(text("Stop sharing", "Teilen beenden"), role: .destructive) { together { try await $0.stop(id) } }
        } message: {
            Text(text("Everybody keeps their own copy. Changes are no longer passed on.", "Alle behalten eine eigene Kopie. Änderungen kommen nicht mehr bei den anderen an."))
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} }
    }

    /// In somebody else's outing there is nothing to delete, only to leave.
    private func leaves(_ outing: Outing) -> Bool { outing.sharing?.isOwner == false }

    private func remove(_ outing: Outing) {
        guard let sharing = outing.sharing, appModel.sharedOutings != nil else { appModel.outings.delete(id); return }
        together { shared in
            if sharing.isOwner {
                try await shared.stop(id)
                shared.dismissNotice(for: id)
                appModel.outings.delete(id)
            } else { try await shared.leave(id) }
        }
    }

    private func together(_ action: @escaping (SharedOutingsModel) async throws -> Void) {
        guard let shared = appModel.sharedOutings else { return }
        Task {
            do { try await action(shared) } catch { problem = OutingShareWords(language: language).message(for: error) }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ outing: Outing, words: OutingWords) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { sheet = .people } label: {
                HStack(spacing: 6) {
                    Image(systemName: "person.badge.plus")
                    Text(outing.isTogether ? text("People", "Leute") : text("Invite", "Einladen")).font(.system(.body, design: .rounded, weight: .semibold))
                }
                .padding(.horizontal, 4)
            }
            .accessibilityIdentifier("outing.people")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button(text("Name, area and date", "Name, Region und Termin"), systemImage: "calendar") { sheet = .edit }
                ShareLink(item: message(outing, words: words)) { Label(text("Send the plan", "Plan verschicken"), systemImage: "square.and.arrow.up") }
                if outing.sharing?.isOwner == true, appModel.sharedOutings != nil {
                    Button(text("Stop sharing", "Teilen beenden"), systemImage: "person.2.slash") { asksToStop = true }
                        .accessibilityIdentifier("outing.stopSharing")
                }
                Button(leaves(outing) ? text("Leave trip", "Ausflug verlassen") : text("Delete trip", "Ausflug löschen"),
                       systemImage: leaves(outing) ? "rectangle.portrait.and.arrow.right" : "trash", role: .destructive) { asksToDelete = true }
                    .accessibilityIdentifier("outing.delete")
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel(text("More", "Mehr"))
            .accessibilityIdentifier("outing.more")
        }
    }

    private func message(_ outing: Outing, words: OutingWords) -> String {
        words.message(for: outing) { id in
            appModel.savedRoute(id).map { route in
                let copy = RouteLocalizedCopy(route: route, language: language)
                return (copy.headline, "\(copy.distance), \(copy.duration), ↑ \(copy.climb)")
            }
        }
    }

    /// Goes to Buddy; the tour both agree on comes back here.
    private func talk(_ outing: Outing) { appModel.outings.target = .init(outing: outing.id, day: 0, isWholeTrip: outing.dayCount > 1, isTalk: true) }

    /// Goes to the plan sheet; the finished tour comes back to this day.
    private func plan(_ outing: Outing, day: Int, isWholeTrip: Bool = false) {
        appModel.outings.target = .init(outing: outing.id, day: day, isWholeTrip: isWholeTrip)
    }
}

/// The group together. Everybody brings their own Buddy.
private struct OutingHero: View {
    let outing: Outing
    let cheer: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var taps = 0

    var body: some View {
        GeometryReader { proxy in
            let scale = min(1.15, proxy.size.width / 402) * (dynamicTypeSize.isAccessibilitySize ? 0.7 : 1)
            let feet = proxy.size.height - 22
            ZStack {
                if !dynamicTypeSize.isAccessibilitySize {
                    ForEach(Array(outing.members.prefix(4))) { member in
                        buddy(member.look, width: Self.width(place(of: member)) * scale, motion: .lively)
                            .position(x: proxy.size.width / 2 + Self.side(place(of: member)) * scale, y: feet - Self.height(place(of: member)) * scale)
                            .zIndex(place(of: member) < 2 ? 1 : 0)
                    }
                }
                BuddyView(pose: .wave, motion: .lively, cheer: cheer + taps)
                    .frame(width: 176 * scale, height: 185 * scale)
                    .contentShape(.rect)
                    .onTapGesture { taps += 1 }
                    .position(x: proxy.size.width / 2, y: feet - 82 * scale)
                    .zIndex(2)
            }
        }
        .accessibilityHidden(true)
    }

    private func place(of member: OutingMember) -> Int { outing.members.firstIndex(of: member) ?? 0 }

    private func buddy(_ look: BuddyLook, width: CGFloat, motion: BuddyMotion) -> some View {
        BuddyView(pose: .wave, look: look, motion: motion, cheer: cheer)
            .frame(width: width, height: width * 1.05)
    }

    // Two beside the person, two more a little further up the meadow.
    private static func width(_ place: Int) -> CGFloat { place < 2 ? 150 : 104 }
    private static func side(_ place: Int) -> CGFloat { [-124, 125, -62, 66][min(place, 3)] }
    private static func height(_ place: Int) -> CGFloat { place < 2 ? 78 : 128 }
}

/// How far the shared packing list is.
private struct OutingPackingRow: View {
    let outing: Outing
    let onOpen: (TrailRoute) -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @State private var progress: (packed: Int, total: Int)?

    var body: some View {
        if let route = appModel.packedTours(of: outing).first, let input = appModel.packingInput(for: outing) {
            let german = languageController.language == .german
            Button { onOpen(route) } label: {
                OutingTile(title: german ? "Rucksack" : "Your pack", detail: status(german: german)) { WanderfulItemImage(.coat, size: 36) }
            }
            .buttonStyle(PressableStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("outing.packing")
            .onChange(of: input, initial: true) { progress = PreparationStore().progress(for: input) }
            // Packing happens on another screen.
            .onAppear { progress = PreparationStore().progress(for: input) }
        }
    }

    private func status(german: Bool) -> String {
        guard let progress, progress.total > 0 else { return german ? "Liste ansehen" : "See the list" }
        if progress.packed == progress.total { return german ? "Alles gepackt" : "All packed" }
        return german ? "\(progress.packed) von \(progress.total)" : "\(progress.packed) of \(progress.total)"
    }
}

/// A small tile with a picture, a word and how far it is.
struct OutingTile<Picture: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var picture: Picture
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        HStack(spacing: 10) {
            picture
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(.callout, design: .rounded, weight: .bold)).foregroundStyle(theme.ink)
                Text(detail).font(.footnote).monospacedDigit().foregroundStyle(theme.inkSecondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 62)
        .background(theme.panel, in: .rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26))
    }
}
