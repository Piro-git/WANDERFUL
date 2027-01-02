import SwiftUI

/// The days of an outing. Settled tours come first; suggestions wait for votes.
struct OutingDays: View {
    let outing: Outing
    let words: OutingWords
    let onTimes: (UUID) -> Void
    let onPrepare: (TrailRoute) -> Void
    let onPlan: (Int) -> Void
    let onPlanAll: () -> Void
    let onTalk: () -> Void
    let onSaved: (Int) -> Void

    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme

    private func text(_ english: String, _ german: String) -> String { words.language == .german ? german : english }

    /// Days a tour over several days already fills.
    private var covered: Set<Int> {
        Set(outing.tours.flatMap { tour in
            let days = appModel.savedRoute(tour.id)?.hikingDayCount ?? 1
            return Array(tour.day + 1..<max(tour.day + 1, tour.day + days))
        })
    }

    private func isPlanned(_ day: Int) -> Bool { covered.contains(day) || outing.tours.contains { $0.day == day } }

    var body: some View {
        VStack(spacing: 10) {
            if outing.tours.isEmpty, outing.dayCount > 1 {
                OutingWholeTrip(outing: outing, words: words, onPlan: onPlanAll, onTalk: onTalk)
                Text(text("Or day by day", "Oder Tag für Tag"))
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(theme.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(0..<outing.dayCount, id: \.self) { day in
                let tours = outing.tours(on: day)
                if tours.isEmpty {
                    if !covered.contains(day) { OutingEmptyDay(day: outing.dayCount > 1 ? words.numberedDay(day, of: outing) : words.dayName(day, of: outing),
                                                               continuesFrom: isPlanned(day - 1) ? RouteLocalizedCopy.shortPlace(OutingPlan.continues(day, of: outing, route: appModel.savedRoute)?.start.name) : nil,
                                                               hasSaved: hasLooseTours, isGerman: words.language == .german, isQuiet: outing.tours.isEmpty && outing.dayCount > 1,
                                                               onPlan: { onPlan(day) }, onSaved: { onSaved(day) }) }
                } else {
                    ForEach(tours) { tour in
                        let route = appModel.savedRoute(tour.id)
                        OutingTourCard(outing: outing, tour: tour, route: route, words: words, onTimes: onTimes, onPrepare: onPrepare)
                        if let route, (route.hikingDayCount ?? 1) > 1 { OutingStages(route: route, day: tour.day, outing: outing, words: words) }
                    }
                }
            }
        }
        .padding(.top, 14)
        .animation(.smooth(duration: 0.3), value: outing.tours)
    }

    private var hasLooseTours: Bool { appModel.hasSavedTours(outside: outing) }
}

/// Adds a tour to a day, new or saved.
struct OutingMoreTours: View {
    let outing: Outing
    let words: OutingWords
    let onPlan: (Int) -> Void
    let onSaved: (Int) -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme

    private func text(_ english: String, _ german: String) -> String { words.language == .german ? german : english }

    var body: some View {
        Menu {
            if outing.dayCount == 1 {
                choices(day: 0)
            } else {
                ForEach(0..<outing.dayCount, id: \.self) { day in
                    Menu(words.dayName(day, of: outing)) { choices(day: day) }
                }
            }
        } label: {
            OutingTile(title: text("Another tour", "Weitere Tour"), detail: outing.isTogether ? text("Suggest one", "Vorschlagen") : text("Plan or pick", "Planen, wählen")) {
                Image(systemName: "plus").font(.body.weight(.bold)).foregroundStyle(theme.onToken)
                    .frame(width: 36, height: 36).background(theme.token, in: Circle())
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("outing.moreTours")
    }

    @ViewBuilder private func choices(day: Int) -> some View {
        Button(text("Plan a new tour", "Neue Tour planen"), systemImage: "map") { onPlan(day) }
        if appModel.hasSavedTours(outside: outing) {
            Button(text("Take a saved tour", "Gespeicherte Tour nehmen"), systemImage: "bookmark") { onSaved(day) }
        }
    }
}

/// A day without a tour, ready to be filled.
private struct OutingEmptyDay: View {
    let day: String
    /// Where the tour of the day before ended.
    let continuesFrom: String?
    let hasSaved: Bool
    let isGerman: Bool
    /// The whole trip is still to be planned, which is the easier way.
    let isQuiet: Bool
    let onPlan: () -> Void
    let onSaved: () -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 14) {
            if !dynamicTypeSize.isAccessibilitySize {
                WanderfulItemImage(.map, size: 48)
                    .frame(width: 92, height: 92)
                    .background(theme.inset, in: .rect(cornerRadius: 22, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(day).font(.system(.subheadline, weight: .semibold)).foregroundStyle(theme.changeText)
                Text(continuesFrom.map { isGerman ? "Weiter ab \($0)" : "Continue from \($0)" } ?? (isGerman ? "Noch keine Tour" : "No tour yet"))
                    .font(.wanderfulCardTitle)
                    .foregroundStyle(theme.ink)
                let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    Button(isGerman ? "Tour planen" : "Plan a tour", action: onPlan)
                        .buttonStyle(OutingPillStyle(isOn: !isQuiet))
                        .accessibilityIdentifier("outing.planTour")
                    if hasSaved {
                        Button(isGerman ? "Gespeicherte" : "Saved", action: onSaved)
                            .buttonStyle(OutingPillStyle())
                            .accessibilityLabel(isGerman ? "Gespeicherte Tour nehmen" : "Take a saved tour")
                            .accessibilityIdentifier("outing.savedTour")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(theme.tileLine, style: StrokeStyle(lineWidth: 2, dash: [7, 6]))
        }
    }
}

/// One tour on its day. The card opens the route; votes and the menu have their own buttons.
private struct OutingTourCard: View {
    let outing: Outing
    let tour: OutingTour
    let route: TrailRoute?
    let words: OutingWords
    let onTimes: (UUID) -> Void
    let onPrepare: (TrailRoute) -> Void

    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func text(_ english: String, _ german: String) -> String { words.language == .german ? german : english }
    private var isSettled: Bool { tour.isFixed || !outing.isTogether }
    private var line: String { words.line(for: tour, of: outing, days: route?.hikingDayCount ?? 1) }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            OutingMapThumb(route: route).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 0) {
                facts.allowsHitTesting(false).accessibilityHidden(route != nil)
                actions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        }
        .padding(8)
        .background { surface }
        .overlay(alignment: .topTrailing) { menu }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("outing.tour.\(tour.id.uuidString.lowercased())")
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(line)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(theme.changeText)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(0.9)
                .padding(.trailing, 34)
            if let route {
                let copy = RouteLocalizedCopy(route: route, language: words.language)
                Text(copy.headline)
                    .font(.wanderfulCardTitle)
                    .foregroundStyle(theme.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                Text("\(copy.distance) · \(copy.duration)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(theme.inkSecondary)
            } else {
                Text(missing)
                    .font(.wanderfulRowTitle)
                    .foregroundStyle(theme.ink)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Tours of friends arrive a moment after their card.
    private var missing: String {
        guard outing.sharing != nil else { return text("This tour is no longer saved", "Diese Tour ist nicht mehr gespeichert") }
        return appModel.sharedOutings?.unreadableRoutes.contains(tour.id) == true
            ? text("This tour can’t be opened here. Update the app.", "Diese Tour lässt sich hier nicht öffnen. Aktualisiere die App.")
            : text("Tour is on its way …", "Tour wird geladen …")
    }

    @ViewBuilder private var surface: some View {
        if let route {
            let copy = RouteLocalizedCopy(route: route, language: words.language)
            NavigationLink { RouteDetailView(route: route) } label: { EmptyView() }
                .buttonStyle(OutingCardSurface())
                .accessibilityLabel("\(line). \(copy.headline), \(copy.accessibilitySummary)")
                .accessibilityIdentifier("outing.tour.open.\(tour.id.uuidString.lowercased())")
        } else {
            RoundedRectangle(cornerRadius: 30, style: .continuous).fill(theme.panel)
        }
    }

    // MARK: Buttons

    @ViewBuilder private var actions: some View {
        if let route {
            if isSettled {
                Button(text("Get ready", "Bereit machen")) { onPrepare(route) }
                    .buttonStyle(OutingPillStyle())
                    .accessibilityIdentifier("outing.prepare")
            } else {
                let isIn = tour.votes.contains(outing.ownID)
                HStack(spacing: 8) {
                    BuddyHeads(heads: outing.heads(for: tour), size: 32)
                    Button(isIn ? text("You’re in", "Du bist dabei") : text("I’m in", "Bin dabei")) {
                        appModel.outings.change(outing.id) { $0.toggleVote(for: tour.id, by: $0.ownID) }
                    }
                    .buttonStyle(OutingPillStyle(isOn: isIn))
                    .sensoryFeedback(.impact(weight: .light), trigger: isIn)
                    .accessibilityValue(voters)
                    .accessibilityAddTraits(isIn ? .isSelected : [])
                    .accessibilityIdentifier("outing.vote")
                }
            }
        }
    }

    private var voters: String {
        let names = outing.members.filter { tour.votes.contains($0.id) }.map(\.name)
        guard !names.isEmpty else { return "" }
        return text("Also: ", "Außerdem: ") + names.joined(separator: ", ")
    }

    private var menu: some View {
        Menu {
            if outing.isTogether {
                Button(tour.isFixed ? text("Open again", "Wieder offen lassen") : text("Settle on this tour", "Tour festlegen"),
                       systemImage: tour.isFixed ? "questionmark.circle" : "checkmark.circle") { change { $0.isFixed.toggle() } }
                // People with their own app vote for themselves.
                let guests = outing.members.filter { !outing.answersAlone($0.id) }
                if !guests.isEmpty { Menu(text("Who’s in?", "Wer ist dabei?"), systemImage: "person.2") {
                    ForEach(guests) { member in
                        Toggle(member.name, isOn: Binding(
                            get: { tour.votes.contains(member.id) },
                            set: { _ in appModel.outings.change(outing.id) { $0.toggleVote(for: tour.id, by: member.id) } }))
                    }
                } }
            }
            Button(text("Day, start and meeting point", "Tag, Start und Treffpunkt"), systemImage: "clock") { onTimes(tour.id) }
            Button(text("Take out of the trip", "Aus dem Ausflug nehmen"), systemImage: "minus.circle", role: .destructive) {
                appModel.outings.remove(route: tour.id)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.bold))
                .foregroundStyle(theme.inkSecondary)
                .frame(width: 48, height: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel(text("More for this tour", "Mehr zu dieser Tour"))
        .accessibilityIdentifier("outing.tour.menu")
    }

    private func change(_ edit: (inout OutingTour) -> Void) {
        appModel.outings.change(outing.id) { outing in
            guard let index = outing.tours.firstIndex(where: { $0.id == tour.id }) else { return }
            edit(&outing.tours[index])
        }
    }
}
