#if DEBUG && targetEnvironment(simulator)
import SwiftUI

/// The outings screens with an example group and the checked-in example tours.
struct OutingReview: View {
    let screen: String
    @Environment(AppModel.self) private var appModel
    @State private var id: UUID?
    @State private var planner = UITestLaunchComposition.resolve()?.planner ?? PlannerViewModel()

    static let screens: Set<String> = ["home-outing", "trips", "trips-empty", "outing", "outing-alone", "outing-new", "outing-add", "outing-trip", "outing-trip-planned", "outing-trip-next",
                                       "outing-people", "outing-times", "outing-saved", "outing-thing", "outing-form",
                                       "outing-shared", "outing-shared-people", "outing-share", "outing-share-signin", "outing-share-link",
                                       "outing-join", "outing-join-signin", "outing-join-ended", "outing-offline"]
    private let server = SharedOutingFixture()

    var body: some View {
        Group {
            if id != nil, screen.hasPrefix("outing-join") {
                AppShellView(planner: planner, startsOn: .saved).onAppear {
                    appModel.sharedOutings?.followed = .init(token: screen == "outing-join-ended" ? "gone" : SharedOutingFixture.link)
                }
            } else if let id, let outing = appModel.outings.outing(id) {
                switch screen {
                case "outing-add": Color.clear.sheet(isPresented: .constant(true)) { AddToOutingSheet(route: ReviewRoutes.routes[2]) }
                case "outing-people", "outing-shared-people": Color.clear.sheet(isPresented: .constant(true)) { OutingPeopleSheet(id: id) }
                case "outing-times": Color.clear.sheet(isPresented: .constant(true)) { OutingTimesSheet(outing: outing, tourID: outing.tours[0].id) }
                case "outing-saved": Color.clear.sheet(isPresented: .constant(true)) { SavedTourPicker(outing: outing, day: 1) }
                case "outing-thing": Color.clear.sheet(isPresented: .constant(true)) { OutingThingSheet(id: id) }
                case "outing-form": Color.clear.sheet(isPresented: .constant(true)) { OutingFormSheet(outing: outing) }
                case "outing-share", "outing-share-signin", "outing-share-link":
                    Color.clear.sheet(isPresented: .constant(true)) {
                        if let shared = appModel.sharedOutings { NavigationStack { OutingInvitePage(id: id, shared: shared) } }
                    }
                default: AppShellView(planner: planner, startsOn: screen == "home-outing" ? .plan : .saved)
                }
            } else if screen == "trips-empty" {
                AppShellView(planner: planner, startsOn: .saved)
            } else if screen == "outing-new" {
                Color.clear.sheet(isPresented: .constant(true)) { OutingFormSheet() }
            } else {
                Color.clear
            }
        }
        .task { await seed() }
    }

    private func seed() async {
        guard id == nil, screen != "trips-empty", screen != "outing-new" else { return }
        let routes = ReviewRoutes.routes
        await appModel.savedRoutes.loadIfNeeded()
        for route in routes.prefix(screen == "outing" ? 2 : 3) { await appModel.savedRoutes.save(route) }
        let saturday = OutingDay(.now).adding(3)
        if screen.hasPrefix("outing-trip") {
            guard let trip = appModel.outings.create(title: "Mit Anna und Tim", area: "Sächsische Schweiz", firstDay: saturday, dayCount: 3) else { return }
            let tour = switch screen { case "outing-trip-planned": ReviewRoutes.oneWay(days: 3); case "outing-trip-next": ReviewRoutes.oneWay(); default: TrailRoute?.none }
            if let tour {
                await appModel.savedRoutes.save(tour)
                appModel.outings.change(trip.id) { $0.add(route: tour.id, day: 0, spanning: tour.hikingDayCount ?? 1) }
            }
            id = trip.id
            appModel.outings.opening = trip.id
            return
        }
        guard let outing = appModel.outings.create(title: screen == "outing-alone" ? "Feierabendrunde" : "Harz-Wochenende", firstDay: saturday,
                                                   dayCount: screen == "outing-alone" ? 1 : 2) else { return }
        let anna = OutingMember(id: UUID(), name: "Anna", look: BuddyPreset.bloom.look)
        let tim = OutingMember(id: UUID(), name: "Tim", look: BuddyPreset.bike.look)
        appModel.outings.change(outing.id) { outing in
            outing.add(route: routes[0].id, day: 0)
            outing.tours[0].startMinutes = 10 * 60
            guard screen != "outing-alone" else { return }
            outing.tours[0].isFixed = true
            outing.tours[0].meetingMinutes = 9 * 60 + 45
            outing.tours[0].meetingPlace = "am Marktplatz"
            outing.members = [anna, tim]
            if screen != "outing-saved" { outing.add(route: routes[1].id, day: 1) }
            if let index = outing.tours.indices.last, index > 0 { outing.tours[index].votes = [anna.id] }
            outing.things = [OutingThing(kind: .aid), OutingThing(kind: .pot), OutingThing(kind: .power)]
            outing.things[0].bringer = anna.id
            outing.things[1].bringer = tim.id
        }
        if screen.hasPrefix("outing-share") || screen.hasPrefix("outing-join") || screen == "outing-offline" { await share(outing.id) }
        id = outing.id
        if ["outing", "outing-alone", "outing-shared", "outing-offline"].contains(screen) { appModel.outings.opening = outing.id }
    }

    /// Mia follows the link of an outing that starts on this phone, or this phone gets the link.
    private func share(_ id: UUID) async {
        let joins = screen.hasPrefix("outing-join"), signedOut = screen.hasSuffix("signin")
        let owner = person("me", appModel.outings, appModel.savedRoutes)
        if screen != "outing-share", screen != "outing-share-signin" {
            _ = try? await owner.share(id, as: "Kim")
        }
        if screen == "outing-shared" || screen == "outing-shared-people" {
            let friend = person("mia", OutingsModel(store: MemoryOutingStore()), SavedRoutesModel(store: InMemorySavedRouteStore()))
            _ = try? await friend.join(SharedOutingFixture.link, name: "Mia", as: nil)
            await owner.sync(id)
        }
        if joins {
            // The outing is on somebody else's phone.
            appModel.outings.delete(id)
            for route in ReviewRoutes.routes { await appModel.savedRoutes.remove(routeID: route.id) }
        }
        if screen == "outing-offline" { await server.fail(with: .offline) }
        appModel.sharedOutings = joins || signedOut ? person(signedOut ? "" : "guest", appModel.outings, appModel.savedRoutes) : owner
    }

    private func person(_ token: String, _ outings: OutingsModel, _ routes: SavedRoutesModel) -> SharedOutingsModel {
        let defaults = UserDefaults(suiteName: "wanderful.review.\(token)")!
        defaults.removePersistentDomain(forName: "wanderful.review.\(token)")
        return SharedOutingsModel(service: server, account: AccountStore(service: ReviewAccountService(), storage: SignedInFixture(token: token)),
                                  authenticator: AppleAccountAuthenticator(), outings: outings, savedRoutes: routes, ownLook: { token == "mia" ? BuddyPreset.scout.look : .classic }, defaults: defaults)
    }
}
#endif
