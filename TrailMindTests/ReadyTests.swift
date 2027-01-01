import Foundation
import XCTest
@testable import TrailMind

/// The screen before the start: one forecast for the day, moved to every start on it.
@MainActor
final class ReadyTests: XCTestCase {
    private var berlin: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }
    private func date(_ hour: Int, _ minute: Int = 0, day: Int = 8) -> Date {
        berlin.date(from: DateComponents(year: 2027, month: 5, day: day, hour: hour, minute: minute))!
    }

    /// A day that is dry until 13:00, wet until 18:00 and dry afterwards.
    private func rainyAfternoon(kind: RouteWeather.PrecipitationKind = .rain, temperature: Double = 12, chance: Double = 0.1, rainAt: Range<Int> = 13..<18) -> RouteDayWeather {
        let hours = (0..<30).map { hour -> RouteWeather.Conditions in
            let wet = rainAt.contains(hour)
            return .init(date: date(0).addingTimeInterval(Double(hour) * 3_600), temperatureC: temperature, precipitationChance: wet ? 0.7 : chance,
                         precipitationMm: wet ? 0.8 : 0, precipitation: wet ? kind : .none, windKmh: 10, gustKmh: 20, uvIndex: 3,
                         symbolName: wet ? "cloud.rain" : "cloud.sun")
        }
        let point = GeoPoint(latitude: 51.8, longitude: 10.6), url = URL(string: "https://example.invalid")!
        return RouteDayWeather(samples: RouteWeatherPlan.sampleFractions.map { .init(fraction: $0, point: point) },
                               forecasts: Dictionary(uniqueKeysWithValues: RouteWeatherPlan.sampleFractions.map { ($0, hours) }),
                               source: .init(serviceName: "Test", legalPageURL: url, markLightURL: url, markDarkURL: url), daylight: nil,
                               checkedAt: .now, updatedAt: .now, expiresAt: .now.addingTimeInterval(3_600))
    }

    private func conditions(at start: Date, hours: Double = 4.8, weather: RouteDayWeather?, dark: Date? = nil) -> TourConditions {
        TourConditions(start: start, durationHours: hours, weather: weather, dark: dark)
    }

    // MARK: Forecast

    func testMovingTheStartReadsAnotherPartOfTheSameForecast() {
        let day = rainyAfternoon()
        let late = conditions(at: date(10), weather: day)
        XCTAssertEqual(late.sky, .wet(from: date(13), until: nil, kind: .rain))
        XCTAssertEqual(late.buddyWeather, .rain)
        XCTAssertEqual(try XCTUnwrap(late.rainFromKilometer(distanceKM: 14.4)), 9, accuracy: 0.01)

        let early = conditions(at: date(8), weather: day)
        XCTAssertEqual(early.sky, .dry)
        XCTAssertTrue(early.rainAfterwards)
        XCTAssertNil(early.rainFromKilometer(distanceKM: 14.4))
        XCTAssertEqual(early.buddyWeather, .fair)

        let evening = conditions(at: date(18), weather: day)
        XCTAssertEqual(evening.sky, .dry)
        XCTAssertFalse(evening.rainAfterwards)
    }

    func testRainFromTheStartHasNoLaterBeginning() {
        let conditions = conditions(at: date(14, 15), hours: 6, weather: rainyAfternoon())
        XCTAssertEqual(conditions.sky, .wet(from: date(14, 15), until: date(18), kind: .rain))
        XCTAssertEqual(conditions.rainFromKilometer(distanceKM: 10), 0)
    }

    func testColdHotAndSnowDressBuddy() {
        XCTAssertEqual(conditions(at: date(8), weather: rainyAfternoon(temperature: 3, rainAt: 0..<0)).buddyWeather, .cold)
        XCTAssertEqual(conditions(at: date(8), weather: rainyAfternoon(temperature: 28, rainAt: 0..<0)).buddyWeather, .hot)
        XCTAssertEqual(conditions(at: date(10), weather: rainyAfternoon(kind: .snow, temperature: 0)).buddyWeather, .cold)
    }

    func testAnExpiredOrShortForecastSaysNothing() {
        let day = rainyAfternoon()
        let expired = TourConditions(start: date(10), durationHours: 4.8, weather: day, dark: nil, now: .now.addingTimeInterval(7_200))
        XCTAssertNil(expired.sky)
        XCTAssertNil(expired.lowC)
        // The forecast ends before this tour does.
        XCTAssertNil(conditions(at: date(23), hours: 9, weather: day).sky)
    }

    func testTheDayIsAskedForOnceAndReachesIntoTheNight() {
        let window = RouteWeatherPlan.dayWindow(of: date(10), durationHours: 4.8, now: date(9, 20), calendar: berlin)
        XCTAssertEqual(window.start, date(9))
        XCTAssertGreaterThanOrEqual(window.end, date(4, day: 9))
        let tomorrow = RouteWeatherPlan.dayWindow(of: date(10, day: 9), durationHours: 4.8, now: date(9, 20), calendar: berlin)
        XCTAssertEqual(tomorrow.start, date(0, day: 9))
    }

    // MARK: Words

    private func words(_ language: AppLanguage = .german, uses24Hours: Bool = true, now: Date? = nil) -> ReadyWords {
        ReadyWords(language: language, calendar: berlin, now: now ?? date(7), uses24Hours: uses24Hours)
    }

    func testTimesAndDays() {
        XCTAssertEqual(words().span(date(10), date(14, 49)), "10:00 bis 14:49")
        XCTAssertEqual(words(.english, uses24Hours: false).span(date(10), date(14, 49)), "10:00 AM to 2:49 PM")
        XCTAssertEqual(words().hour(date(13)), "13 Uhr")
        XCTAssertEqual(words(.english, uses24Hours: false).hour(date(13)), "1 PM")
        XCTAssertEqual(words().day(date(10)), "Heute")
        XCTAssertEqual(words().day(date(10, day: 9)), "Morgen")
        XCTAssertEqual(words().day(date(10, day: 15)), "Samstag, 15. Mai")
        XCTAssertEqual(words().shortDay(date(10, day: 15)), "Sa., 15.")
        XCTAssertEqual(words(.english).shortDay(date(10, day: 15)), "Sat 15")
        XCTAssertEqual(words(.english).day(date(10, day: 15)), "Saturday, May 15")
    }

    func testDurationsReadLikeEstimates() {
        let german = words()
        XCTAssertEqual(german.roughly(hours: 4.82), "knapp 5 Stunden")
        XCTAssertEqual(german.roughly(hours: 3.2), "gut 3 Stunden")
        XCTAssertEqual(german.roughly(hours: 4.5), "rund 4,5 Stunden")
        XCTAssertEqual(german.roughly(hours: 1), "1 Stunde")
        XCTAssertEqual(german.roughly(hours: 0.6), "rund 40 Minuten")
        XCTAssertEqual(words(.english).roughly(hours: 4.82), "just under 5 hours")
        XCTAssertEqual(german.roughly(hours: .nan), "die Tour")
    }

    func testBuddySaysTheMostImportantThing() {
        let day = rainyAfternoon()
        func line(_ conditions: TourConditions?, packed: Bool = false, _ forecast: ReadyWords.Forecast = .ready) -> String {
            words().line(isPacked: packed, conditions: conditions, forecast: forecast)
        }
        XCTAssertEqual(line(nil), "Wann wollen wir los?")
        XCTAssertEqual(line(conditions(at: date(10), weather: day)), "Ab 13 Uhr soll es regnen. Regenjacke mit!")
        XCTAssertEqual(line(conditions(at: date(8), weather: day)), "Laut Vorhersage sind wir vor dem Regen zurück!")
        XCTAssertEqual(line(conditions(at: date(8), weather: rainyAfternoon(rainAt: 0..<0))), "Laut Vorhersage bleibt es trocken!")
        XCTAssertEqual(line(conditions(at: date(17), weather: day, dark: date(21))), "Wir kommen im Dunkeln an. Stirnlampe mit!")
        XCTAssertEqual(line(conditions(at: date(10), weather: nil, dark: date(21)), .tooFar), "Noch keine Vorhersage. Packen geht schon!")
        XCTAssertEqual(line(conditions(at: date(10), weather: nil, dark: date(21)), .off), "Wir sind vor der Dunkelheit zurück!")
        XCTAssertEqual(line(conditions(at: date(10), weather: nil), .off), "Was nehmen wir mit?")
        XCTAssertEqual(line(conditions(at: date(10), weather: day), packed: true), "Alles drin. Los geht’s!")
        // One of several days ends somewhere new.
        let early = conditions(at: date(8), weather: day), bright = conditions(at: date(10), weather: nil, dark: date(21))
        XCTAssertEqual(words().line(isPacked: false, conditions: early, forecast: .ready, isOneOfSeveral: true), "Laut Vorhersage sind wir vor dem Regen da!")
        XCTAssertEqual(words().line(isPacked: false, conditions: bright, forecast: .off, isOneOfSeveral: true), "Wir sind vor der Dunkelheit da!")
    }

    func testStatusNamesRainAndDaylight() {
        let day = rainyAfternoon()
        XCTAssertEqual(words().status(conditions(at: date(10), weather: day)), "Regen ab 13 Uhr")
        XCTAssertEqual(words().status(conditions(at: date(14), hours: 6, weather: day)), "Regen bis 18 Uhr")
        XCTAssertEqual(words().status(conditions(at: date(8), weather: day)), "Trocken")
        XCTAssertEqual(words().status(conditions(at: date(8), weather: rainyAfternoon(chance: 0.3, rainAt: 0..<0))), "Schauer möglich")
        XCTAssertEqual(words().status(conditions(at: date(10), weather: nil, dark: date(21, 10))), "Hell bis 21:10")
        XCTAssertEqual(words().status(conditions(at: date(18), weather: nil, dark: date(21, 10))), "Dunkel ab 21:10")
        XCTAssertNil(words().status(conditions(at: date(10), weather: nil)))
    }

    private func packing(_ conditions: TourConditions?, activity: PreparationActivity = .hiking, language: AppLanguage = .german, own: Bool = false) -> PackingWords {
        PackingWords(words: words(language), activity: activity, distanceKM: 14.4, durationHours: 4.8, climbMeters: 463, conditions: conditions, waterLitres: 2.5, ownWater: own)
    }

    func testPackingReasonsComeFromTheTour() throws {
        let input = PreparationInput(routeID: UUID(), isHiking: true, distanceKM: 14.4, durationHours: 4.8, ascentMeters: 463)
        func item(_ id: String) throws -> PreparationItem { try XCTUnwrap(PreparationCatalogue.items(for: input, stay: .day).first { $0.id == id }) }
        let german = Locale(identifier: "de")
        let wet = packing(conditions(at: date(10), weather: rainyAfternoon(), dark: date(21)))
        XCTAssertEqual(wet.name(try item("layers"), locale: german), "Regenjacke und Pulli")
        XCTAssertEqual(wet.reason(try item("layers")), "Regen ab Kilometer 9")
        XCTAssertEqual(wet.name(try item("water"), locale: german), "2,5 Liter Wasser")
        XCTAssertEqual(wet.reason(try item("water")), "Richtwert für knapp 5 Stunden")
        XCTAssertEqual(wet.reason(try item("footwear")), "463 m Anstieg")
        XCTAssertEqual(wet.reason(try item("light")), "falls es später wird, dunkel ab 21:00")
        XCTAssertEqual(packing(nil, own: true).reason(try item("water")), "deine Menge")
        XCTAssertEqual(packing(nil).reason(try item("layers")), "für Pausen und Wetterwechsel")
        XCTAssertEqual(packing(conditions(at: date(18), weather: nil, dark: date(21))).reason(try item("light")), "zurück um 22:48, dunkel ab 21:00")
        XCTAssertEqual(wet.rain(from: 0), "Regen schon am Start")
        XCTAssertEqual(wet.rain(from: 0.7), "Regen ab Kilometer 1")
        XCTAssertEqual(wet.rain(from: .nan), "Regen schon am Start")
    }

    func testEveryCatalogueThingHasShortWordsInBothLanguagesAndAPicture() {
        for activity in [PreparationActivity.hiking, .trailRunning, .biking] {
            let input = PreparationInput(routeID: UUID(), isHiking: activity == .hiking, distanceKM: 20, durationHours: 6, activity: activity)
            for stay in PreparationStay.allCases {
                for item in PreparationCatalogue.items(for: input, stay: stay) {
                    let german = packing(nil, activity: activity), english = packing(nil, activity: activity, language: .english)
                    XCTAssertNotEqual(PackingWords.picture(item), .star, item.id)
                    XCTAssertNotEqual(german.reason(item), "von dir", item.id)
                    XCTAssertNotEqual(german.reason(item), english.reason(item), item.id)
                    XCTAssertLessThanOrEqual(german.name(item, locale: Locale(identifier: "de")).count, 28, item.id)
                }
            }
        }
        for addition in PreparationAddition.allCases {
            XCTAssertEqual(packing(nil).reason(addition.item), "Vorschlag der KI")
            XCTAssertNotEqual(PackingWords.picture(addition.item), .star, addition.rawValue)
        }
    }

    // MARK: The bar

    func testBarShowsTheDayAndMovesInQuarterHours() {
        let scale = TourTrackScale(start: date(10), durationHours: 4.8, now: date(12, day: 7), calendar: berlin)
        XCTAssertEqual(scale.lower, 7)
        XCTAssertEqual(scale.upper, 19)
        XCTAssertEqual(scale.fraction(date(13)), 0.5, accuracy: 0.001)
        XCTAssertEqual(scale.start(at: 0.0868), date(8))
        XCTAssertEqual(scale.start(moving: date(10), by: -1.0 / 12), date(9))
        // The whole tour stays on the bar.
        XCTAssertEqual(scale.start(at: 1), date(14))
        XCTAssertEqual(scale.start(at: 0), date(7))
        XCTAssertEqual(scale.labels.map(\.hour), [8, 10, 12, 14, 16, 18])
    }

    func testBarGrowsAroundEarlyAndLateToursAndNeverGoesIntoThePast() {
        let early = TourTrackScale(start: date(5, 30), durationHours: 6, now: date(12, day: 7), calendar: berlin)
        XCTAssertEqual(early.lower, 4)
        let late = TourTrackScale(start: date(17), durationHours: 4.8, now: date(12, day: 7), calendar: berlin)
        XCTAssertEqual(late.upper, 23)
        let today = TourTrackScale(start: date(13), durationHours: 3, now: date(11, 5), calendar: berlin)
        XCTAssertEqual(today.start(at: 0), date(11, 15))
        XCTAssertFalse(TourTrackScale.fits(durationHours: 15))
    }

    // MARK: Outings

    func testAnOpenOutingGetsItsDateFromTheTour() throws {
        let model = OutingsModel(store: MemoryOutings(), packing: PreparationStore(defaults: UserDefaults(suiteName: "Ready." + UUID().uuidString)!))
        let outing = try XCTUnwrap(model.create(title: "Harz", firstDay: nil, dayCount: 2))
        model.change(outing.id) { $0.add(route: Self.first, day: 1) }
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2027, month: 5, day: 9, hour: 9, minute: 30)))
        XCTAssertNil(model.start(of: Self.first))
        XCTAssertEqual(model.setStart(start, of: Self.first), start)
        XCTAssertEqual(model.outing(outing.id)?.firstDay, OutingDay(year: 2027, month: 5, day: 8))
        XCTAssertNil(model.days(of: Self.first), "A single tour takes the date along.")

        model.change(outing.id) { $0.add(route: UUID(), day: 0) }
        let days = try XCTUnwrap(model.days(of: Self.first))
        XCTAssertEqual(OutingDay(days.lowerBound), OutingDay(year: 2027, month: 5, day: 8))
        XCTAssertEqual(OutingDay(days.upperBound), OutingDay(year: 2027, month: 5, day: 9))
    }

    private static let first = UUID()

    private nonisolated struct MemoryOutings: OutingStoring {
        func load() throws -> [Outing] { [] }
        func save(_ outings: [Outing]) throws {}
    }

    // MARK: The list

    private func list(_ defaults: UserDefaults, id: UUID = UUID(), suggest: PreparationEnrichment? = nil) -> PackingList {
        let input = PreparationInput(routeID: id, isHiking: true, distanceKM: 14, durationHours: 4.8)
        let list = PackingList(input: input, store: PreparationStore(defaults: defaults)) { _, _ in
            guard let suggest else { throw URLError(.notConnectedToInternet) }
            return suggest
        }
        list.load(input)
        return list
    }

    func testChangesAreKeptAndEarlierPackedThingsMoveAside() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "Ready." + UUID().uuidString)), id = UUID()
        let first = list(defaults, id: id)
        first.toggle("water")
        first.exclude("fire")
        first.setWater(20)
        first.add("Fernglas")
        XCTAssertFalse(first.isStowed("water"), "A thing just packed stays where it is.")
        XCTAssertEqual(first.progress.packed, 1)

        let second = list(defaults, id: id)
        XCTAssertTrue(second.isStowed("water"))
        XCTAssertEqual(second.excluded.map(\.id), ["fire"])
        XCTAssertEqual(second.state.waterLitres, 10)
        let own = try XCTUnwrap(second.state.customItems.first)
        second.rename(own.id, to: " Kamera ")
        XCTAssertEqual(second.recent, ["Kamera"])
        XCTAssertTrue(second.recentSuggestions.isEmpty)
        second.delete(own.id)
        XCTAssertEqual(second.recentSuggestions, ["Kamera"])
        second.restore("fire")
        XCTAssertTrue(second.excluded.isEmpty)
        second.active.map(\.id).filter { !second.isPacked($0) }.forEach(second.toggle)
        XCTAssertTrue(second.isComplete)
    }

    func testAnUnreadableListIsNeverOverwritten() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "Ready." + UUID().uuidString)), id = UUID()
        let key = PreparationStore(defaults: defaults).key(id), newer = Data(#"{"version":9}"#.utf8)
        defaults.set(newer, forKey: key)
        let list = list(defaults, id: id)
        XCTAssertEqual(list.failure, .unreadable)
        list.toggle("water")
        list.add("Fernglas")
        list.setStay(.hut)
        XCTAssertEqual(defaults.data(forKey: key), newer)
        XCTAssertFalse(list.isComplete)
    }

    func testExtrasNeedPermissionAndOnlyAddReviewedThings() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "Ready." + UUID().uuidString))
        let extras = PreparationEnrichment(version: 1, stay: .day, distanceKM: 14, durationHours: 4.8, additions: [.sitMat], checks: [])
        let list = list(defaults, suggest: extras)
        list.requestExtras { false }
        XCTAssertEqual(list.extras, .idle)
        list.requestExtras { true }
        XCTAssertEqual(list.extras, .loading)
        for _ in 0..<100 where list.extras == .loading { await Task.yield() }
        XCTAssertEqual(list.extras, .added(1))
        XCTAssertTrue(list.active.contains { $0.id == "ai.sitMat" })

        let offline = self.list(defaults)
        offline.requestExtras { true }
        for _ in 0..<100 where offline.extras == .loading { await Task.yield() }
        XCTAssertEqual(offline.extras, .failed)
    }
}
