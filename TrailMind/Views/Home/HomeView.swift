import SwiftUI

/// Buddy asks, one field answers. Everything else sits quietly below.
struct HomeView: View {
    let session: PlanSession
    /// Finished routes that are still waiting for a choice.
    var readyRoutes: [TrailRoute] = []
    var onReturnToRoutes: () -> Void = {}
    var onTalk: () -> Void = {}

    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isGerman: Bool { languageController.language == .german }
    private func text(_ english: String, _ german: String) -> String { isGerman ? german : english }

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            let hero = heroHeight(screen: proxy.size.height + top)
            ScrollView {
                VStack(spacing: 0) {
                    HomeHero(question: question, safeTop: top)
                        .frame(height: hero)
                    VStack(alignment: .leading, spacing: 0) {
                        askPanel
                        if !readyRoutes.isEmpty { readyRow.padding(.top, 12) }
                        BuddyTalkRow(talk: appModel.talks.talk(of: nil), onOpen: onTalk).padding(.top, 12)
                        if let outing = appModel.outings.next() {
                            HomeOutingRow(outing: outing) { appModel.outings.opening = outing.id }.padding(.top, 12)
                        }
                        sections
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
                .background(alignment: .top) {
                    LandscapeView(landscape: .morning, ground: hero - 16 + 400)
                        .padding(.top, -400)
                        .padding(.bottom, -900)
                }
            }
            .ignoresSafeArea(edges: .top)
            .scrollIndicators(.hidden)
        }
        .background { theme.meadowPage.ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Leaves room for the field and a look at what follows, on every screen size.
    private func heroHeight(screen: CGFloat) -> CGFloat {
        if dynamicTypeSize.isAccessibilitySize { return max(300, screen * 0.42) }
        return min(516, max(300, screen * 0.625))
    }

    // MARK: The question

    private var question: String {
        appModel.savedRoutes.snapshots.isEmpty
            ? text("Hi! Where to?", "Hi! Wohin geht’s?")
            : text("Where to today?", "Wohin geht’s heute?")
    }

    private var askPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button { session.describe() } label: {
                    Text(text("Describe your tour", "Beschreib deine Tour"))
                        .font(.title3)
                        .foregroundStyle(theme.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Type your route")
                .accessibilityHint("Opens the route composer with the keyboard.")
                .accessibilityIdentifier("home.typeInstead")
                MicrophoneButton(label: "Plan a route by voice") { session.describe(listening: true) }
                    .accessibilityHint("Opens the route composer and starts microphone permission handling.")
                    .accessibilityIdentifier("home.voice")
            }
            .padding(.leading, 14)
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                startChip(text("From here", "Von hier"), symbol: "location.fill", isMain: true) { session.tapTogether(start: .here) }
                    .accessibilityHint(text("Plan tours from your current location.", "Plane Touren ab deinem Standort."))
                    .accessibilityIdentifier("home.fromHere")
                startChip(text("Area or place", "Region oder Ort"), symbol: "mappin", isMain: false) { session.tapTogether(start: .place) }
                    .accessibilityIdentifier("home.otherPlace")
            }
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(theme.panel)
                .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
        }
    }

    private func startChip(_ title: String, symbol: String, isMain: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .foregroundStyle(isMain ? theme.onToken : theme.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(isMain ? theme.token : theme.inset, in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }

    /// Back to the routes from the last request.
    private var readyRow: some View {
        Button(action: onReturnToRoutes) {
            HStack(spacing: 12) {
                RouteShapeGlyph(route: readyRoutes[0], color: theme.selection, lineWidth: 3)
                    .frame(width: 34, height: 34)
                    .padding(7)
                    .background(.white, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(readyRoutes.count == 1 ? text("Your route is ready", "Deine Route ist fertig")
                         : text("Your routes are ready", "Deine Routen sind fertig"))
                        .font(.wanderfulRowTitle)
                    Text(readyRoutes.map { RouteDisplayFormat.distance(kilometers: $0.distanceKilometers, language: languageController.language) }
                        .joined(separator: " · "))
                        .font(.subheadline)
                        .opacity(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7).accessibilityHidden(true)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 10)
            .frame(minHeight: 64)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.readyRoutes")
    }

    // MARK: Below the field

    @ViewBuilder private var sections: some View {
        let week = HomeWeekSummary(snapshots: appModel.savedRoutes.snapshots, now: .now)
        let recent = appModel.savedRoutes.recentSnapshots
        if !recent.isEmpty {
            sectionTitle(text("Recent", "Zuletzt"))
            VStack(spacing: 0) {
                ForEach(recent) { snapshot in
                    NavigationLink { RouteDetailView(route: snapshot.route) } label: { HomeRecentRouteRow(route: snapshot.route) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.recent.\(snapshot.id.uuidString.lowercased())")
                    if snapshot.id != recent.last?.id {
                        Divider().overlay(.white.opacity(0.16)).padding(.leading, 70)
                    }
                }
            }
            .valleyGroup()
        }
        if let week {
            sectionTitle(text("Saved this week", "Diese Woche gespeichert"))
            HStack(spacing: 8) {
                weekStat(icon: .hike, value: week.distanceLabel, label: text("Distance", "Distanz"))
                weekStat(icon: .ascent, value: week.ascentLabel, label: text("Ascent", "Anstieg"))
                weekStat(icon: .map, value: week.routeCount.formatted(), label: text("Routes", "Routen"))
            }
        }
        sectionTitle(text("Ideas", "Ideen"))
        VStack(spacing: 0) {
            let ideas = PlanIdea.all(profile: appModel.hikingProfile, language: languageController.language)
            ForEach(ideas) { idea in
                Button { session.open(idea.draft) } label: { ideaRow(idea) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home.example.\(idea.id)")
                if idea.id != ideas.last?.id {
                    Divider().overlay(.white.opacity(0.16)).padding(.leading, 58)
                }
            }
        }
        .valleyGroup()
        Label(text("Real routes on mapped paths. Review before you go.", "Echte Routen auf kartierten Wegen. Prüfe sie vor dem Start."),
              systemImage: "checkmark.shield.fill")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.top, 18)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.wanderfulSection)
            .foregroundStyle(.white)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 6)
            .padding(.top, 24)
            .padding(.bottom, 8)
    }

    private func ideaRow(_ idea: PlanIdea) -> some View {
        HStack(spacing: 12) {
            WanderfulIconDisc(icon: idea.icon, diameter: 34, iconSize: 20)
            Text(idea.title)
                .font(.wanderfulRowTitle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .opacity(0.75)
                .accessibilityHidden(true)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 54)
        .contentShape(.rect)
    }

    private func weekStat(icon: WanderfulIcon, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            WanderfulIconDisc(icon: icon, diameter: 34, iconSize: 21)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption.weight(.semibold))
                .opacity(0.92)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .valleyGroup()
        .accessibilityElement(children: .combine)
    }
}

/// Buddy on the meadow, saying what the field below is for.
private struct HomeHero: View {
    let question: String
    let safeTop: CGFloat
    @State private var cheer = 0

    var body: some View {
        VStack(spacing: 4) {
            SpeechBubble {
                Text(question)
                    .font(.wanderfulQuestion)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 24)
            .layoutPriority(1)
            // A tap makes Buddy hop. It is only a greeting, so it stays out of VoiceOver.
            BuddyView(pose: .wave, motion: .lively, cheer: cheer)
                .frame(maxWidth: 288, maxHeight: 290)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .contentShape(.rect)
                .onTapGesture { cheer += 1 }
                .sensoryFeedback(.impact(weight: .light), trigger: cheer)
        }
        .padding(.top, safeTop + 34)
        .padding(.bottom, 2)
    }
}

/// A ready-made wish that opens in the plan sheet, where only the place is missing.
struct PlanIdea: Identifiable, Equatable {
    let id: String
    let title: String
    let icon: WanderfulIcon
    let draft: PlanDraft

    static func all(profile: HikingPreferenceProfileV1?, language: AppLanguage) -> [PlanIdea] {
        [personal(profile: profile, language: language)].compactMap(\.self) + standard(language: language)
    }

    static func standard(language: AppLanguage) -> [PlanIdea] {
        let german = language == .german
        func draft(_ activity: ActivityType, _ shape: TrailRouteType, _ change: (inout PlanDraft) -> Void = { _ in }) -> PlanDraft {
            var draft = PlanDraft(activity: activity)
            draft.shape = shape
            draft.start = .place
            change(&draft)
            return draft
        }
        return [
            PlanIdea(id: "loop", title: german ? "15-km-Rundweg" : "15 km loop", icon: .loop,
                     draft: draft(.hiking, .loop) { $0.setDistance(15) }),
            PlanIdea(id: "pointToPoint", title: german ? "Streckenwanderung" : "Point-to-point hike", icon: .pointToPoint,
                     draft: draft(.hiking, .pointToPoint)),
            PlanIdea(id: "trailRun", title: german ? "2 Stunden Trailrun" : "2-hour trail run", icon: .run,
                     draft: draft(.trailRunning, .loop) { $0.measure = .duration; $0.setMinutes(120) }),
            PlanIdea(id: "bike", title: german ? "Radtour" : "Bike route", icon: .bike, draft: draft(.biking, .pointToPoint)),
            PlanIdea(id: "weekend", title: german ? "Wochenende mit Übernachtung" : "Weekend with a night out", icon: .calendar,
                     draft: draft(.hiking, .multiDay) { $0.setDays(2) })
        ]
    }

    /// A loop the way the Trail Profile describes a good day out.
    static func personal(profile: HikingPreferenceProfileV1?, language: AppLanguage) -> PlanIdea? {
        guard let profile, let activity = profile.defaultActivity?.activityType,
              profile.preferredRouteShape == .loop, profile.comfortableOuting != nil else { return nil }
        let german = language == .german
        var draft = PlanDraft(profile: profile)
        draft.start = .place
        var extras: [String] = []
        for experience in (profile.requestedExperiences ?? []).prefix(2) {
            switch experience {
            case .viewpoints: draft.toggleWish(.viewpoint)
            case .forest: draft.toggleWish(.forest)
            case .quietNature: draft.toggleWish(.quiet)
            case .waterfalls: extras.append(german ? "Wasserfälle" : "waterfalls")
            case .lakes: extras.append(german ? "Seen" : "lakes")
            case .peaks: extras.append(german ? "Gipfel" : "peaks")
            case .huts: extras.append(german ? "Hütten" : "huts")
            case .landmarks: extras.append(german ? "Sehenswürdigkeiten" : "landmarks")
            }
        }
        draft.extraWish = extras.joined(separator: german ? " und " : " and ")
        let length = PlanSentence.length(of: draft, language: language)
        let name = switch activity {
        case .hiking: german ? "wandern" : "hike"
        case .trailRunning: german ? "Trailrun" : "trail run"
        case .biking: german ? "Rad fahren" : "bike ride"
        }
        return PlanIdea(id: "personalized", title: german ? "Wie du es magst: \(length) \(name)" : "Your kind of day: \(length) \(name)",
                        icon: WanderfulIcon(activity: activity), draft: draft)
    }
}

struct HomeWeekSummary: Equatable {
    let distanceKilometers: Double
    let ascentMeters: Int
    let routeCount: Int

    init?(snapshots: [SavedRouteSnapshot], now: Date, calendar: Calendar = .current) {
        guard let start = calendar.date(byAdding: .day, value: -7, to: now) else { return nil }
        let recent = snapshots.filter { $0.savedAt >= start && $0.savedAt <= now }
        guard !recent.isEmpty else { return nil }
        distanceKilometers = recent.reduce(0) { $0 + $1.route.distanceKilometers }
        ascentMeters = recent.reduce(0) { $0 + $1.route.elevationGainMeters }
        routeCount = recent.count
    }

    var distanceLabel: String {
        distanceKilometers.formatted(.number.precision(.fractionLength(distanceKilometers >= 100 ? 0 : 1))) + " km"
    }

    var ascentLabel: String {
        ascentMeters.formatted() + " m"
    }
}

private struct HomeRecentRouteRow: View {
    @Environment(AppLanguageController.self) private var languageController
    let route: TrailRoute
    private var copy: RouteLocalizedCopy { RouteLocalizedCopy(route: route, language: languageController.language) }

    var body: some View {
        HStack(spacing: 12) {
            RouteThumbnailView(route: route)
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(.white.opacity(0.5), lineWidth: 1)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(copy.headline)
                    .font(.wanderfulRowTitle)
                    .lineLimit(1)
                Text("\(copy.distance) · \(copy.duration) · ↑ \(copy.climb)")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .opacity(0.92)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .opacity(0.75)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(copy.accessibilitySummary)
    }
}
