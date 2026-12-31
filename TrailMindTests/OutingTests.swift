import XCTest
@testable import TrailMind

@MainActor
final class OutingTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite = ""
    private let berlin: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    override func setUp() {
        suite = "OutingTests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func model(_ store: any OutingStoring = MemoryOutingStore()) -> OutingsModel {
        let model = OutingsModel(store: store, packing: PreparationStore(defaults: defaults))
        model.loadIfNeeded()
        return model
    }

    private func route(_ index: Int = 0) -> TrailRoute { ReviewRoutes.routes[index] }

    // MARK: Days

    func testDaysCountOverMonthsAndClockChanges() {
        let day = OutingDay(year: 2027, month: 3, day: 27)
        XCTAssertEqual(day.adding(2, calendar: berlin), OutingDay(year: 2027, month: 3, day: 29))
        XCTAssertEqual(day.days(until: OutingDay(year: 2027, month: 4, day: 1), calendar: berlin), 5)
        XCTAssertLessThan(OutingDay(year: 2026, month: 12, day: 31), OutingDay(year: 2027, month: 1, day: 1))
        let start = day.adding(1, calendar: berlin).date(minutes: 600, calendar: berlin)!
        XCTAssertEqual(berlin.component(.hour, from: start), 10, "Ten o'clock stays ten o'clock on the day the clocks change.")
    }

    // MARK: Changes

    func testATourAloneIsSettledAndInAGroupASuggestion() {
        var outing = Outing(title: "Harz", dayCount: 2)
        outing.add(route: UUID(), day: 0)
        XCTAssertTrue(outing.tours[0].isFixed)
        outing.members = [OutingMember(id: UUID(), name: "Anna", look: .classic)]
        outing.add(route: UUID(), day: 1)
        XCTAssertFalse(outing.tours[1].isFixed)
        XCTAssertEqual(outing.tours[1].votes, [outing.ownID])
    }

    func testALongTourStretchesTheOutingAndFewerDaysKeepEveryTour() {
        var outing = Outing(title: "Harz")
        outing.add(route: UUID(), day: 0, spanning: 3)
        XCTAssertEqual(outing.dayCount, 3)
        outing.add(route: UUID(), day: 2)
        outing.setDays(1)
        XCTAssertEqual(outing.tours.map(\.day), [0, 0])
        outing.setDays(99)
        XCTAssertEqual(outing.dayCount, Outing.dayLimit)
    }

    func testLeavingOpensVotesAndThingsAgain() {
        let anna = OutingMember(id: UUID(), name: "Anna", look: .classic)
        var outing = Outing(title: "Harz")
        outing.members = [anna]
        outing.add(route: UUID(), day: 0)
        outing.toggleVote(for: outing.tours[0].id, by: anna.id)
        outing.things[0].bringer = anna.id
        outing.remove(member: anna.id)
        XCTAssertFalse(outing.tours[0].votes.contains(anna.id))
        XCTAssertNil(outing.things[0].bringer)
        XCTAssertFalse(outing.isTogether)
    }

    func testSettledToursComeBeforeSuggestionsAndThoseByVotes() {
        var outing = Outing(title: "Harz")
        outing.members = [OutingMember(id: UUID(), name: "Anna", look: .classic)]
        let ids = [UUID(), UUID(), UUID()]
        ids.forEach { outing.add(route: $0, day: 0) }
        outing.toggleVote(for: ids[1], by: outing.members[0].id)
        outing.tours[2].isFixed = true
        XCTAssertEqual(outing.tours(on: 0).map(\.id), [ids[2], ids[1], ids[0]])
    }

    func testNamesAreCleanedAndCut() {
        XCTAssertEqual(Outing.clean("  Harz\nWochenende  ", limit: 60), "Harz Wochenende")
        XCTAssertEqual(Outing(title: String(repeating: "a", count: 100)).title.count, Outing.titleLimit)
    }

    // MARK: Model

    func testARouteIsInOneOutingOnly() {
        let model = model()
        let first = model.create(title: "A", firstDay: nil, dayCount: 1)!, second = model.create(title: "B", firstDay: nil, dayCount: 1)!
        model.add(route(), to: first.id, day: 0)
        model.add(route(), to: second.id, day: 0)
        XCTAssertEqual(model.outing(first.id)?.tours.count, 0)
        XCTAssertEqual(model.outing(with: route().id)?.id, second.id)
        XCTAssertEqual(model.celebrated, second.id)
    }

    func testStartFollowsTheOutingAndASingleTourTakesItsDateAlong() {
        let model = model()
        let day = OutingDay(.now).adding(10)
        let outing = model.create(title: "A", firstDay: day, dayCount: 1)!
        model.add(route(), to: outing.id, day: 0)
        XCTAssertEqual(model.start(of: route().id), day.date(minutes: 600))
        let later = day.adding(5).date(minutes: 7 * 60 + 30)!
        XCTAssertEqual(model.setStart(later, of: route().id), later)
        XCTAssertEqual(model.outing(outing.id)?.firstDay, day.adding(5))
    }

    func testOneOfSeveralToursStaysWithinTheOuting() {
        let model = model()
        let day = OutingDay(.now).adding(10)
        let outing = model.create(title: "A", firstDay: day, dayCount: 2)!
        model.add(route(0), to: outing.id, day: 0)
        model.add(route(1), to: outing.id, day: 1)
        let moved = model.setStart(day.adding(6).date(minutes: 540)!, of: route(0).id)
        XCTAssertEqual(moved, day.adding(1).date(minutes: 540))
        XCTAssertEqual(model.outing(outing.id)?.firstDay, day)
    }

    func testUpcomingPastAndOpenDates() {
        let model = model()
        let today = OutingDay(.now)
        let past = model.create(title: "Past", firstDay: today.adding(-5), dayCount: 2)!
        let open = model.create(title: "Open", firstDay: nil, dayCount: 1)!
        let later = model.create(title: "Later", firstDay: today.adding(9), dayCount: 1)!
        let running = model.create(title: "Running", firstDay: today.adding(-1), dayCount: 2)!
        XCTAssertEqual(model.upcoming(from: today).map(\.id), [running.id, later.id, open.id])
        XCTAssertEqual(model.past(before: today).map(\.id), [past.id])
        XCTAssertEqual(model.next(from: today)?.id, running.id)
    }

    // MARK: Store

    func testOutingsSurviveARestart() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FileOutingStore(directory: folder)
        let model = model(store)
        let outing = model.create(title: "Harz-Wochenende", firstDay: OutingDay(year: 2027, month: 5, day: 8), dayCount: 2)!
        model.add(route(), to: outing.id, day: 1)
        XCTAssertEqual(self.model(store).outings, model.outings)
        let values = try folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
    }

    func testAnUnreadableOrNewerFileIsNeverReplaced() throws {
        for text in ["not json", #"{"version":99,"outings":[]}"#] {
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: folder) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: "outings.json")
            try Data(text.utf8).write(to: file)
            let model = model(FileOutingStore(directory: folder))
            XCTAssertEqual(model.failure, .unreadable)
            XCTAssertNil(model.create(title: "New", firstDay: nil, dayCount: 1))
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), text)
        }
    }

    // MARK: Packing

    func testPackedThingsMoveIntoTheOutingAndTheTourKeepsItsList() throws {
        let packing = PreparationStore(defaults: defaults)
        let input = route().preparationInput
        var state = try packing.load(input)
        state.statuses = ["water": .packed, "fire": .excluded]
        state.add("Kartenspiel")
        try packing.save(state)
        let model = model()
        let outing = model.create(title: "A", firstDay: nil, dayCount: 1)!
        model.add(route(), to: outing.id, day: 0)
        let shared = try packing.load(PreparationInput(routeID: outing.id, isHiking: true, distanceKM: 14, durationHours: 5))
        XCTAssertEqual(shared.status("water"), .packed)
        XCTAssertEqual(shared.status("fire"), .excluded)
        XCTAssertEqual(shared.customItems.map(\.label), ["Kartenspiel"])
        XCTAssertEqual(try packing.load(input).status("water"), .packed)
        model.delete(outing.id)
        XCTAssertNil(defaults.data(forKey: packing.key(outing.id)))
    }

    func testOneListIsMadeForTheLongestTour() async {
        let app = AppModel(savedRoutes: SavedRoutesModel(store: InMemorySavedRouteStore()), outings: model())
        await app.savedRoutes.loadIfNeeded()
        let outing = app.outings.create(title: "A", firstDay: nil, dayCount: 2)!
        let isIn = await app.put(route(1), into: outing.id, day: 0)
        XCTAssertTrue(isIn)
        XCTAssertTrue(app.savedRoutes.isSaved(route(1)), "A tour in an outing is always saved as well.")
        _ = await app.put(route(0), into: outing.id, day: 1)
        let input = app.packingInput(for: route(1))
        XCTAssertEqual(input.routeID, outing.id)
        XCTAssertEqual(input.durationHours, max(route(0).durationHours, route(1).durationHours))
        await app.removeSaved(route(0).id)
        XCTAssertEqual(app.outings.outing(outing.id)?.tours.map(\.id), [route(1).id])
    }

    // MARK: Words

    func testDatesAndPeopleInWords() {
        var german = OutingWords(language: .german, calendar: berlin, today: OutingDay(year: 2027, month: 5, day: 2), uses24Hours: true)
        let english = OutingWords(language: .english, calendar: berlin, today: OutingDay(year: 2027, month: 5, day: 2), uses24Hours: false)
        var outing = Outing(title: "Harz-Wochenende", firstDay: OutingDay(year: 2027, month: 5, day: 8), dayCount: 2)
        outing.members = [OutingMember(id: UUID(), name: "Anna", look: .classic), OutingMember(id: UUID(), name: "Tim", look: .classic)]
        XCTAssertEqual(german.subtitle(of: outing), "8. bis 9. Mai mit Anna und Tim")
        XCTAssertEqual(english.subtitle(of: outing), "May 8 to 9 with Anna and Tim")
        XCTAssertEqual(german.soon(outing), "Samstag")
        XCTAssertEqual(german.countdown(to: outing), "Am Samstag geht’s los!")
        german.today = OutingDay(year: 2027, month: 5, day: 7)
        XCTAssertEqual(german.soon(outing), "Morgen")
        outing.add(route: UUID(), day: 0)
        XCTAssertEqual(german.line(for: outing.tours[0], of: outing), "Samstag, noch offen")
        outing.tours[0].isFixed = true
        outing.tours[0].meetingMinutes = 585
        outing.tours[0].meetingPlace = "am Marktplatz"
        XCTAssertEqual(german.line(for: outing.tours[0], of: outing), "Samstag, 9:45 am Marktplatz")
        outing.tours[0].meetingPlace = "Marktplatz"
        XCTAssertEqual(english.line(for: outing.tours[0], of: outing), "Saturday, 9:45 AM, Marktplatz")
        outing.firstDay = nil
        XCTAssertEqual(german.subtitle(of: outing), "2 Tage, Termin noch offen, mit Anna und Tim")
        outing.firstDay = OutingDay(year: 2027, month: 4, day: 30)
        XCTAssertEqual(german.dates(of: outing), "30. April bis 1. Mai")
    }

    func testTheMessageNamesToursAndWhoBringsWhat() {
        let words = OutingWords(language: .german, calendar: berlin, today: OutingDay(year: 2027, month: 5, day: 2), uses24Hours: true)
        var outing = Outing(title: "Harz", firstDay: OutingDay(year: 2027, month: 5, day: 8))
        outing.members = [OutingMember(id: UUID(), name: "Anna", look: .classic)]
        outing.add(route: UUID(), day: 0, startMinutes: 600)
        outing.tours[0].isFixed = true
        outing.things[0].bringer = outing.members[0].id
        let message = words.message(for: outing) { _ in ("Ilsefälle", "14,3 km") }
        XCTAssertEqual(message, "Harz\nSamstag, 8. Mai\n\nSamstag, Start 10:00\nIlsefälle\n14,3 km\n\nWer bringt was mit\nErste Hilfe: Anna")
    }

    // MARK: Planning a trip

    private func trip(_ title: String = "Freunde", area: String? = "Sächsische Schweiz", days: Int = 3) -> Outing {
        Outing(title: title, area: area, firstDay: OutingDay(.now).adding(5), dayCount: days)
    }

    func testAWholeTripNeedsOnlyItsArea() {
        let draft = OutingPlan.wholeTrip(of: trip(), profile: nil)
        XCTAssertFalse(draft.needsPlace)
        XCTAssertEqual(draft.prompt(here: "", language: .german), "3-tägige Wanderung in der Region Sächsische Schweiz")
        XCTAssertNotNil(draft.plannedStart)
        XCTAssertTrue(OutingPlan.wholeTrip(of: trip(area: nil), profile: nil).needsPlace, "Three days somewhere needs a where.")
        XCTAssertEqual(OutingPlan.suggestedPlace(of: trip("Elbsandsteingebirge mit Anna", area: nil)), "Elbsandsteingebirge")
        XCTAssertEqual(OutingPlan.wholeTrip(of: trip("Harz-Wochenende", area: nil, days: 2), profile: nil).startPlace, "Harz")
    }

    func testTheNextDayStartsWhereTheLastOneEnded() throws {
        let way = try XCTUnwrap(ReviewRoutes.oneWay())
        var outing = trip()
        XCTAssertNil(OutingPlan.continues(0, of: outing) { _ in way })
        let first = OutingPlan.day(0, of: outing, profile: nil) { _ in way }
        XCTAssertEqual(first.prompt(here: "", language: .german), "Streckenwanderung in der Region Sächsische Schweiz, ungefähr 10 km")
        XCTAssertFalse(first.needsPlace)
        XCTAssertEqual(OutingPlan.day(0, of: trip(days: 1), profile: nil) { _ in nil }.shape, .loop)
        outing.add(route: way.id, day: 0)
        for day in 1...2 {
            let next = try XCTUnwrap(OutingPlan.continues(day, of: outing) { $0 == way.id ? way : nil })
            XCTAssertEqual(next.start.coordinate.latitude, try XCTUnwrap(way.path.last).latitude, accuracy: 0.000_001)
            XCTAssertFalse(next.isBase)
            let draft = OutingPlan.day(day, of: outing, profile: nil) { $0 == way.id ? way : nil }
            XCTAssertEqual(draft.shape, .pointToPoint)
            XCTAssertEqual(draft.pinnedStart, next.start)
            XCTAssertTrue(draft.hasOpenDestination)
            XCTAssertFalse(draft.needsPlace)
            XCTAssertEqual(draft.prompt(here: "", language: .german), "Streckenwanderung ab Schmilka mit offenem Ziel, ungefähr 10 km, nicht zurück nach Wehlen")
        }
    }

    func testATripIsSplitIntoItsDaysWithTheirVillages() throws {
        let trip = try XCTUnwrap(ReviewRoutes.oneWay(days: 3))
        let stages = HikingStage.plan(path: trip.path, days: 3, towns: trip.stageTowns)
        XCTAssertEqual(stages.map(\.town?.name), ["Rathen", "Hohnstein", nil])
    }

    func testARoundTourKeepsTheGroupAtItsBase() throws {
        let loop = try XCTUnwrap(ReviewRoutes.routes.first { $0.routeType == .loop })
        var outing = trip()
        outing.add(route: loop.id, day: 0)
        let draft = OutingPlan.day(1, of: outing, profile: nil) { _ in loop }
        XCTAssertEqual(draft.shape, .loop)
        XCTAssertTrue(draft.startsAtPlace)
        XCTAssertTrue(draft.comesFrom.isEmpty)
    }

    func testTheAreaStaysOnThisPhoneAndOldOutingsStillOpen() throws {
        let outing = trip()
        XCTAssertEqual(try JSONDecoder().decode(Outing.self, from: JSONEncoder().encode(outing)).area, "Sächsische Schweiz")
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(outing)) as? [String: Any])
        old["area"] = nil
        XCTAssertNil(try JSONDecoder().decode(Outing.self, from: JSONSerialization.data(withJSONObject: old)).area)
        XCTAssertNil(Outing(title: "Harz", area: "  ").area)
    }
}
