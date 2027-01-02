import XCTest
@testable import TrailMind

/// A hike over several days: where each day ends, and each day as a tour of its own.
@MainActor
final class TourDaysTests: XCTestCase {
    private func trip(days: Int = 3) throws -> TrailRoute { try XCTUnwrap(ReviewRoutes.oneWay(days: days)) }

    // MARK: Ends of a day

    func testADayEndsAtAnotherPlaceOnTheWayWithoutANewRoute() throws {
        let trip = try trip(), before = HikingStage.of(trip)
        let choices = trip.dayEndChoices(for: 1)
        XCTAssertEqual(choices.map(\.town.name), ["Altendorf", "Rathen", "Porschdorf"], "In walking order, with the present end among them.")
        XCTAssertEqual(choices.map(\.isCurrent), [false, true, false])
        XCTAssertEqual(choices[1].kilometers, before[0].kilometers, accuracy: 0.001)
        XCTAssertEqual(choices[1].nextKilometers, before[1].kilometers, accuracy: 0.001)

        let changed = trip.endingDay(1, at: choices[2]), after = HikingStage.of(changed)
        XCTAssertEqual(after.map(\.town?.name), ["Porschdorf", "Hohnstein", nil])
        XCTAssertEqual(after[0].kilometers, choices[2].kilometers, accuracy: 0.001)
        XCTAssertEqual(after[1].kilometers, choices[2].nextKilometers, accuracy: 0.001)
        XCTAssertEqual(after[2].range, before[2].range, "Only the days beside the end change.")
        XCTAssertEqual(changed.path, trip.path)
        XCTAssertTrue(changed.isVerifiedRoutedResult)
        XCTAssertNotEqual(changed.stagesID, trip.stagesID)

        // The place the day ended at stays within reach, and choosing it restores the old days.
        let back = changed.dayEndChoices(for: 1)
        XCTAssertEqual(back.map(\.town.name), ["Altendorf", "Rathen", "Porschdorf"])
        XCTAssertEqual(HikingStage.of(changed.endingDay(1, at: back[1])).map(\.range), before.map(\.range))
        XCTAssertEqual(trip.endingDay(1, at: choices[1]), trip, "The present end changes nothing.")
        XCTAssertTrue(trip.dayEndChoices(for: 3).isEmpty, "The last day ends at the finish.")
        XCTAssertTrue(trip.dayEndChoices(for: 0).isEmpty)
    }

    func testEveryDayKnowsItsNextShorterAndLongerEnd() throws {
        let trip = try trip(), moves = trip.dayMoves
        XCTAssertEqual(moves.keys.sorted(), [1, 2, 3])
        XCTAssertEqual(moves[1]?.shorter?.town.name, "Altendorf")
        XCTAssertEqual(moves[1]?.longer?.town.name, "Porschdorf")
        // The finish stays, so the last day changes with the night before it.
        XCTAssertEqual(moves[3]?.night, 2)
        XCTAssertEqual(moves[3]?.shorter, moves[2]?.longer)
        XCTAssertEqual(moves[3]?.longer, moves[2]?.shorter)
        XCTAssertTrue(try XCTUnwrap(ReviewRoutes.oneWay()).dayMoves.isEmpty)
    }

    func testNoDayBecomesShorterThanAKilometre() throws {
        var trip = try trip()
        let along = HikingStage.distances(on: trip.path)
        func town(_ id: Int, at index: Int) -> StageTown {
            StageTown(day: 1, id: "osm:node:\(id)", name: "Place \(id)", kind: .place,
                      coordinate: .init(latitude: trip.path[index].latitude, longitude: trip.path[index].longitude), lodgings: 1, offsetMeters: 0, alongMeters: Int(along[index]))
        }
        let early = try XCTUnwrap(along.firstIndex { $0 > 400 }), late = try XCTUnwrap(along.firstIndex { $0 > 1_300 })
        trip.stageOptions = [town(1, at: early), town(2, at: late)]
        XCTAssertEqual(trip.dayEndChoices(for: 1).map(\.town.name), ["Place 2", "Rathen"])
    }

    func testOnlyEndsThatFitTheRouteAreUsed() {
        let path = (0...30).map { GeoPoint(latitude: 50, longitude: 10 + Double($0) * 0.001) }
        XCTAssertEqual(HikingStage.plan(path: path, days: 3, ends: [4, 25]).map(\.range), [0...4, 4...25, 25...30], "An end somebody chose may be uneven.")
        for broken in [[4], [25, 4], [0, 4], [4, 30], [4, 99], [-1, 4]] {
            XCTAssertEqual(HikingStage.plan(path: path, days: 3, ends: broken).map(\.range), [0...10, 10...20, 20...30])
        }
    }

    func testPlacesToSleepAreCheckedAndNeverRepaired() throws {
        let here = DynamicResearchCoordinate(latitude: 50, longitude: 10)
        func stay(_ id: String = "osm:node:1", name: String = "Gasthof Linde", website: String? = nil, phone: String? = nil, meters: Int = 100) -> StageStay {
            StageStay(id: id, name: name, kind: .guestHouse, coordinate: here, website: website.flatMap(URL.init), phone: phone, meters: meters)
        }
        let good = stay(website: "https://example.org/linde", phone: "+49 30 000000")
        XCTAssertEqual(StageStay.checked([good]), [good])
        XCTAssertTrue(StageStay.checked([stay("x"), stay(name: "<b>"), stay(meters: -1)]).isEmpty)
        XCTAssertEqual(StageStay.checked([good, good]).count, 1)
        for site in ["javascript:alert(1)", "https://name:secret@example.org", "https://localhost", "ftp://example.org"] {
            XCTAssertNil(try XCTUnwrap(StageStay.checked([stay(website: site)]).first).website, site)
        }
        for phone in ["call me", "12", "+49;ext=1#*"] { XCTAssertNil(try XCTUnwrap(StageStay.checked([stay(phone: phone)]).first).phone, phone) }
        XCTAssertEqual(StageStay.checked((1...12).map { stay("osm:node:\($0)") }).count, 8)
    }

    func testAPlaceWithoutALodgingIsAChoiceButNeverASuggestedEnd() throws {
        let trip = try trip()
        let bare = try XCTUnwrap(trip.stageOptions.first { $0.lodgings == 0 })
        XCTAssertTrue(StageTown.checked([bare], days: 3, path: trip.path).isEmpty)
        XCTAssertEqual(StageTown.checked([bare], days: 3, path: trip.path, chosen: true).map(\.id), [bare.id])
        XCTAssertEqual(StageTown.checkedOptions(trip.stageOptions.reversed(), days: 3, path: trip.path).map(\.id), trip.stageOptions.map(\.id))
        XCTAssertTrue(StageTown.checkedOptions(trip.stageOptions, days: 1, path: trip.path).isEmpty)
    }

    func testChosenEndsSurviveSaving() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let trip = try trip(), changed = trip.endingDay(1, at: try XCTUnwrap(trip.dayEndChoices(for: 1).last))
        _ = try await LocalSavedRouteStore(directoryURL: directory).save(changed, at: .now)
        let restored = try await LocalSavedRouteStore(directoryURL: directory).load().snapshots.first?.route
        XCTAssertEqual(restored?.stageEnds, changed.stageEnds)
        XCTAssertEqual(restored?.stageTowns, changed.stageTowns)
        XCTAssertEqual(restored?.stageOptions, changed.stageOptions)
        XCTAssertEqual(restored?.stagesID, changed.stagesID)
        XCTAssertEqual(restored.map { HikingStage.of($0).map(\.range) }, HikingStage.of(changed).map(\.range))
    }

    // MARK: Each day on its own

    private var berlin: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }
    private func date(_ day: Int, _ hour: Int) -> Date { berlin.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour))! }

    func testTheMomentDecidesWhatComesNext() {
        let now = date(27, 15)
        func moment(_ start: Date?, days: Int = 3) -> TourMoment { TourMoment(start: start, dayCount: days, now: now, calendar: berlin) }
        XCTAssertEqual(moment(nil), .open)
        XCTAssertEqual(moment(date(28, 9)), .ahead)
        XCTAssertEqual(moment(date(27, 9)), .today(day: 1), "This morning still counts.")
        XCTAssertEqual(moment(date(27, 20)), .today(day: 1))
        XCTAssertEqual(moment(date(25, 9)), .today(day: 3))
        XCTAssertEqual(moment(date(24, 9)), .open)
        XCTAssertEqual(moment(date(26, 9), days: 1), .open)
        XCTAssertEqual(TourMoment.start(ofDay: 3, from: date(26, 9), calendar: berlin), date(28, 9), "The clock change keeps the hour.")
    }

    func testEveryDayIsAVerifiedTourAndTogetherTheyAreTheWholeTour() throws {
        let trip = try trip(), days = trip.dayRoutes(language: .german), stages = HikingStage.of(trip)
        XCTAssertEqual(days.map(\.title), ["Tag 1: Wehlen bis Rathen", "Tag 2: Rathen bis Hohnstein", "Tag 3: Hohnstein bis Schmilka"])
        for (day, stage) in zip(days, stages) {
            XCTAssertTrue(RouteGuidanceEligibility(route: day).isEligible, "\(day.title): \(String(describing: RouteGuidanceEligibility(route: day).failure))")
            XCTAssertEqual(day.path, Array(trip.path[stage.range]))
            XCTAssertEqual(day.routeType, .pointToPoint)
            XCTAssertNil(day.hikingDayCount)
            XCTAssertGreaterThan(day.durationHours, 0)
        }
        XCTAssertEqual(days.reduce(0) { $0 + $1.durationHours }, trip.durationHours, accuracy: 0.001)
        XCTAssertEqual(Double(days.reduce(0) { $0 + $1.elevationGainMeters }), Double(trip.elevationGainMeters), accuracy: 2)
        XCTAssertEqual(Double(days.reduce(0) { $0 + ($1.elevationLossMeters ?? 0) }), Double(trip.elevationLossMeters ?? 0), accuracy: 2)
        XCTAssertEqual(Set(days.map(\.id) + [trip.id]).count, 4)
        XCTAssertEqual(trip.dayRoutes(language: .english).map(\.id), days.map(\.id))
        XCTAssertTrue(try self.trip(days: 1).dayRoutes(language: .german).isEmpty)
    }

    func testADayTakesItsOwnTurnsAndStopsAlong() throws {
        let plain = try trip(), stages = HikingStage.of(plain)
        func turn(_ text: String, at index: Int) -> RouteInstruction {
            RouteInstruction(text: text, streetName: nil, distanceMeters: 100, durationSeconds: 80, sign: 0,
                             coordinate: Coordinate(latitude: plain.path[index].latitude, longitude: plain.path[index].longitude))
        }
        let turns = stages.map { turn("Turn of day \($0.id)", at: ($0.range.lowerBound + $0.range.upperBound) / 2) } + [turn("Arrive", at: plain.path.count - 1)]
        let provenance = RouteProvenance.routingEngineOutput(
            provider: .openRouteService, strategy: .backend, activity: .hiking, routeType: .multiDay, distanceKilometers: plain.distanceKilometers,
            elevationGainMeters: plain.elevationGainMeters, elevationLossMeters: plain.elevationLossMeters, durationHours: plain.durationHours,
            difficulty: plain.difficulty, path: plain.path, routeInstructions: turns, verifiedCharacteristics: nil)
        var trip = TrailRoute(
            id: plain.id, provenance: provenance, title: plain.title, location: plain.location, activity: .hiking, distanceKilometers: plain.distanceKilometers,
            elevationGainMeters: plain.elevationGainMeters, elevationLossMeters: plain.elevationLossMeters, durationHours: plain.durationHours,
            difficulty: plain.difficulty, routeType: .multiDay, summary: "", whyItMatches: "", highlights: [], waypoints: plain.waypoints, days: [],
            safetyNotes: [], elevationProfile: plain.elevationProfile, path: plain.path, routeInstructions: turns)
        trip.hikingDayCount = 3
        trip.stageTowns = plain.stageTowns
        let days = trip.dayRoutes(language: .english)
        XCTAssertEqual(days.map { $0.routeInstructions.map(\.text) }, [["Turn of day 1"], ["Turn of day 2"], ["Turn of day 3", "Arrive"]])
        XCTAssertTrue(days.allSatisfy { RouteGuidanceEligibility(route: $0).isEligible })
    }

    func testAnUnverifiedTourHasNoVerifiedDays() throws {
        let trip = try trip()
        let longer = TrailRoute(
            id: trip.id, provenance: trip.provenance, title: trip.title, location: trip.location, activity: .hiking, distanceKilometers: trip.distanceKilometers + 1,
            elevationGainMeters: trip.elevationGainMeters, elevationLossMeters: trip.elevationLossMeters, durationHours: trip.durationHours,
            difficulty: trip.difficulty, routeType: .multiDay, summary: "", whyItMatches: "", highlights: [], waypoints: trip.waypoints, days: [],
            safetyNotes: [], elevationProfile: trip.elevationProfile, path: trip.path)
        var changed = longer
        changed.hikingDayCount = 3
        XCTAssertFalse(changed.isVerifiedRoutedResult)
        XCTAssertEqual(changed.dayRoutes(language: .german).count, 3)
        XCTAssertTrue(changed.dayRoutes(language: .german).allSatisfy { !RouteGuidanceEligibility(route: $0).isEligible })
    }

    // MARK: Words

    func testThePackNamesTheDayItIsFor() throws {
        func packing(_ day: PackingWords.Day?) -> PackingWords {
            PackingWords(words: ReadyWords(language: .german, calendar: berlin, now: date(20, 7), uses24Hours: true), activity: .hiking, distanceKM: 40,
                         durationHours: 5, climbMeters: 900, conditions: TourConditions(start: date(27, 15), durationHours: 5, weather: nil, dark: date(27, 19)),
                         waterLitres: 2, day: day)
        }
        let input = PreparationInput(routeID: UUID(), isHiking: true, distanceKM: 40, durationHours: 5, ascentMeters: 900)
        let light = try XCTUnwrap(PreparationCatalogue.items(for: input, stay: .day).first { $0.id == "light" })
        XCTAssertEqual(packing(nil).reason(light), "zurück um 20:00, dunkel ab 19:00")
        XCTAssertEqual(packing(.init(number: 2, distanceKM: 12)).reason(light), "Tag 2: da um 20:00, dunkel ab 19:00")
    }

    func testTheDayWithTheMostToPackForComesFirst() {
        func demands(dark: Date?) -> Int { TourConditions(start: date(27, 15), durationHours: 5, weather: nil, dark: dark).demands }
        XCTAssertGreaterThan(demands(dark: date(27, 19)), demands(dark: date(27, 22)))
    }

    // MARK: Saving

    func testATakenTourIsSavedOnceAndKeepsItsDate() async throws {
        let app = AppModel(savedRoutes: SavedRoutesModel(store: InMemorySavedRouteStore()))
        var trip = try trip()
        trip.plannedStartAt = nil
        await app.keep(trip, start: date(27, 9))
        XCTAssertEqual(app.savedRoute(trip.id)?.plannedStartAt, date(27, 9))
        // Opened again from the results, which know nothing of a date set later.
        let changed = trip.endingDay(1, at: try XCTUnwrap(trip.dayEndChoices(for: 1).last))
        await app.keep(changed, start: date(28, 9))
        XCTAssertEqual(app.savedRoutes.snapshots.count, 1)
        XCTAssertEqual(app.savedRoute(trip.id)?.stageEnds, changed.stageEnds)
        XCTAssertEqual(app.savedRoute(trip.id)?.plannedStartAt, date(27, 9))
    }
}
