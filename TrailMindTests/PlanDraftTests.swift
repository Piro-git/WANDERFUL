import CoreLocation
import XCTest
@testable import TrailMind

@MainActor
final class PlanDraftTests: XCTestCase {
    private func parsed(_ draft: PlanDraft, _ language: AppLanguage) throws -> ParsedRoutePrompt {
        try RoutePromptParser().parse(draft.prompt(here: "Ilsenburg", language: language))
    }

    func testLoopPromptAlwaysNamesPlaceAndLength() {
        XCTAssertEqual(PlanDraft(activity: .hiking, distanceKm: 12).prompt(here: "Ilsenburg", language: .english),
                       "Hiking loop from Ilsenburg, about 12 km")
        XCTAssertEqual(PlanDraft(activity: .hiking, distanceKm: 12).prompt(here: "Ilsenburg", language: .german),
                       "Rundwanderung ab Ilsenburg, ungefähr 12 km")
        XCTAssertEqual(PlanDraft(activity: .trailRunning, distanceKm: 8).prompt(here: "Innsbruck", language: .english),
                       "Trail run loop from Innsbruck, about 8 km")
        XCTAssertEqual(PlanDraft(activity: .biking, distanceKm: 40).prompt(here: "Lyon", language: .german),
                       "Radtour als Runde ab Lyon, ungefähr 40 km")
    }

    /// The local parser is the fallback when the online reading is missing, so every
    /// sentence the sheet can build has to survive it.
    func testEverySentenceIsReadBackTheWayItWasTapped() throws {
        for language in AppLanguage.allCases {
            for activity in ActivityType.allCases {
                for shape in PlanDraft.shapes {
                    for (withWishes, own) in [(false, ""), (true, ""), (false, "an der Ilse entlang"), (true, "Café am Ende")] {
                        var draft = PlanDraft(activity: activity)
                        draft.shape = shape
                        draft.start = .place
                        draft.startPlace = " Ilsenburg "
                        draft.destination = " Schierke "
                        if withWishes { PlanDraft.wishChoices.forEach { draft.toggleWish($0) }; draft.wantsFood = true }
                        draft.extraWish = own
                        let prompt = draft.prompt(here: "", language: language)
                        let parsed = try RoutePromptParser().parse(prompt)
                        XCTAssertEqual(parsed.startLocationQuery, "Ilsenburg", prompt)
                        XCTAssertEqual(parsed.activityType, activity, prompt)
                        XCTAssertEqual(parsed.endLocationQuery, shape == .loop ? nil : "Schierke", prompt)
                        XCTAssertEqual(parsed.routeType, shape == .loop ? .loop : .pointToPoint, prompt)
                        if withWishes { XCTAssertEqual(Set(parsed.desiredFeatures), Set(PlanDraft.wishChoices), prompt) }
                        if shape == .loop { XCTAssertEqual(parsed.preferredDistanceKilometers, Double(draft.distanceKm), prompt) }
                        XCTAssertEqual(MultiDayPromptReading.requestedDays(in: prompt), shape == .multiDay ? draft.days : nil, prompt)
                    }
                }
            }
        }
    }

    func testALengthInTimeIsReadBack() throws {
        for language in AppLanguage.allCases {
            for minutes in [30, 60, 90, 120, 300] {
                var draft = PlanDraft(activity: .trailRunning)
                draft.measure = .duration
                draft.setMinutes(minutes)
                let parsed = try parsed(draft, language)
                XCTAssertEqual(parsed.preferredDurationHours, Double(minutes) / 60, "\(minutes) \(language)")
                XCTAssertNil(parsed.preferredDistanceKilometers)
                XCTAssertEqual(parsed.startLocationQuery, "Ilsenburg")
            }
        }
    }

    func testWishesAreOptionalAndKeepTheirOrder() {
        var draft = PlanDraft(activity: .hiking, distanceKm: 10)
        draft.toggleWish(.water)
        draft.toggleWish(.forest)
        XCTAssertEqual(draft.prompt(here: "Lüneburg", language: .german),
                       "Rundwanderung ab Lüneburg, ungefähr 10 km, durch den Wald, am Wasser entlang")
        draft.toggleWish(.water)
        draft.extraWish = "  an der Ilmenau\nentlang  "
        XCTAssertEqual(draft.prompt(here: "Lüneburg", language: .german),
                       "Rundwanderung ab Lüneburg, ungefähr 10 km, durch den Wald. an der Ilmenau entlang")
        draft.toggleWish(.forest)
        draft.extraWish = " \n "
        XCTAssertEqual(draft.prompt(here: "Lüneburg", language: .german), "Rundwanderung ab Lüneburg, ungefähr 10 km")
        draft.extraWish = String(repeating: "x", count: 5_000)
        XCTAssertLessThan(draft.prompt(here: "Lüneburg", language: .german).count, 300)
    }

    func testOnlyTappedWishesCountAsStated() {
        var draft = PlanDraft(activity: .hiking, distanceKm: 10)
        func state() -> AdventureIntentPreferenceFieldStateV1 {
            RoutePromptParser().hikingPreferenceExplicitness(in: draft.prompt(here: "Lüneburg", language: .german)).requestedExperiences
        }
        XCTAssertEqual(state(), .omitted, "Without a wish the Trail Profile may still shape the walk.")
        draft.toggleWish(.quiet)
        XCTAssertEqual(state(), .specified)
    }

    func testDefaultsComeFromTheTrailProfile() {
        let byDistance = PlanDraft(profile: HikingPreferenceProfileV1(
            defaultActivity: .trailRunning, comfortableOuting: .distanceKilometers(minimum: 10, maximum: 14)))
        XCTAssertEqual(byDistance.activity, .trailRunning)
        XCTAssertEqual(byDistance.distanceKm, 12)
        XCTAssertEqual(byDistance.measure, .distance)
        let byTime = PlanDraft(profile: HikingPreferenceProfileV1(comfortableOuting: .durationMinutes(minimum: 60, maximum: 120)))
        XCTAssertEqual(byTime.measure, .duration)
        XCTAssertEqual(byTime.minutes, 90)
        XCTAssertEqual(PlanDraft(profile: nil), PlanDraft(activity: .hiking, distanceKm: 10))
    }

    func testLengthIsClampedAndSnappedPerActivity() {
        XCTAssertEqual(PlanDraft(activity: .hiking, distanceKm: 200).distanceKm, 30)
        XCTAssertEqual(PlanDraft(activity: .hiking, distanceKm: 1).distanceKm, 3)
        XCTAssertEqual(PlanDraft(activity: .biking, distanceKm: 27).distanceKm, 25)
        XCTAssertEqual(PlanDraft(activity: .biking, distanceKm: 3).distanceKm, 10)
        XCTAssertEqual(PlanDraft(activity: .biking, distanceKm: Int.max).distanceKm, 100)
        var draft = PlanDraft()
        draft.setMinutes(10_000)
        XCTAssertEqual(draft.minutes, 600)
        draft.setMinutes(100)
        XCTAssertEqual(draft.minutes, 90)
        draft.setDays(1)
        XCTAssertEqual(draft.days, 2)
    }

    func testAnotherActivityGetsItsTypicalLengthAndKeepsTheRest() {
        var draft = PlanDraft(activity: .hiking, distanceKm: 18)
        draft.start = .place
        draft.startPlace = "Goslar"
        draft.toggleWish(.water)
        draft.selectActivity(.biking)
        XCTAssertEqual(draft.distanceKm, 25)
        XCTAssertEqual(draft.startPlace, "Goslar")
        XCTAssertEqual(draft.wishes, [.water])
    }

    func testSwitchingBetweenLengthAndTimeCarriesTheAmountOver() {
        var draft = PlanDraft(activity: .hiking, distanceKm: 12)
        draft.switchMeasure()
        XCTAssertEqual(draft.minutes, 180)
        draft.switchMeasure()
        XCTAssertEqual(draft.distanceKm, 12)
        XCTAssertEqual(PlanDraft(activity: .hiking, distanceKm: 10).estimatedMinutes, 150)
        XCTAssertEqual(PlanDraft(activity: .biking, distanceKm: 25).estimatedMinutes, 90)
    }

    func testARegionIsAllThatIsEverAskedFor() {
        var draft = PlanDraft()
        XCTAssertFalse(draft.needsPlace, "A tour from here needs nothing else.")
        for shape in PlanDraft.shapes {
            draft.shape = shape
            draft.start = .here
            XCTAssertFalse(draft.needsPlace)
            draft.start = .place
            draft.startPlace = "  "
            XCTAssertTrue(draft.needsPlace)
            draft.startPlace = "Goslar"
            XCTAssertFalse(draft.needsPlace, "Nobody has to know a destination.")
            XCTAssertEqual(draft.hasOpenDestination, shape != .loop)
        }
    }

    func testARegionLeavesTheStartOpen() {
        var draft = PlanDraft(activity: .hiking, distanceKm: 12)
        draft.start = .place
        draft.startPlace = " Sächsische Schweiz "
        XCTAssertEqual(draft.prompt(here: "", language: .german), "Rundwanderung in der Region Sächsische Schweiz, ungefähr 12 km")
        XCTAssertEqual(draft.prompt(here: "", language: .english), "Hiking loop in the Sächsische Schweiz area, about 12 km")
        draft.shape = .pointToPoint
        XCTAssertEqual(draft.prompt(here: "", language: .german), "Streckenwanderung in der Region Sächsische Schweiz, ungefähr 12 km")
        draft.shape = .multiDay
        XCTAssertEqual(draft.prompt(here: "", language: .german), "3-tägige Wanderung in der Region Sächsische Schweiz")
        draft.destination = "Schmilka"
        XCTAssertEqual(draft.prompt(here: "", language: .german), "3-tägige Wanderung in der Region Sächsische Schweiz nach Schmilka")
    }

    func testAKnownStartLeavesOnlyTheEndOpen() {
        var draft = PlanDraft(activity: .hiking, distanceKm: 12)
        draft.shape = .pointToPoint
        XCTAssertEqual(draft.prompt(here: "Schmilka", language: .german), "Streckenwanderung ab Schmilka mit offenem Ziel, ungefähr 12 km")
        XCTAssertEqual(draft.prompt(here: "Schmilka", language: .english), "One-way hike from Schmilka with an open finish, about 12 km")
        draft.start = .place
        draft.startPlace = "Schmilka"
        draft.startsAtPlace = true
        draft.shape = .multiDay
        XCTAssertEqual(draft.prompt(here: "", language: .german), "3-tägige Wanderung ab Schmilka mit offenem Ziel")
        draft.comesFrom = "Wehlen"
        XCTAssertFalse(draft.prompt(here: "", language: .german).contains("Wehlen"), "Only a tour that goes on from yesterday avoids yesterday's start.")
        draft.knownStart = LocationCandidate(id: "1", name: "Schmilka", displayName: "Schmilka", coordinate: Coordinate(latitude: 50.9, longitude: 14.2),
                                             semanticKind: .settlement, provider: .legacyCoordinateAdapter)
        XCTAssertEqual(draft.prompt(here: "", language: .german), "3-tägige Wanderung ab Schmilka mit offenem Ziel, nicht zurück nach Wehlen")
        XCTAssertNotNil(draft.pinnedStart)
        draft.startPlace = "Bad Schandau"
        XCTAssertNil(draft.pinnedStart, "Another place has other coordinates.")
    }

    /// Without the online reading, an open start or finish must still reach the right question.
    func testOpenPlacesAreReadBackOnThePhone() throws {
        for language in AppLanguage.allCases {
            for activity in ActivityType.allCases {
                var draft = PlanDraft(activity: activity)
                draft.start = .place
                draft.startPlace = "Goslar"
                let loop = try parsed(draft, language), prompt = draft.prompt(here: "", language: language)
                XCTAssertEqual(loop.startLocationQuery, "Goslar", prompt)
                XCTAssertEqual(loop.routeType, .loop, prompt)
                XCTAssertEqual(loop.activityType, activity, prompt)
            }
        }
    }

    func testFreeTextFillsTheSentence() {
        var draft = PlanDraft()
        draft.adopt(words: "Radtour von Lüneburg nach Amelinghausen mit Aussicht")
        XCTAssertEqual(draft.activity, .biking)
        XCTAssertEqual(draft.shape, .pointToPoint)
        XCTAssertEqual(draft.startPlace, "Lüneburg")
        XCTAssertEqual(draft.destination, "Amelinghausen")
        XCTAssertEqual(draft.wishes, [.viewpoint])
        var loop = PlanDraft()
        loop.adopt(words: "15 km Rundwanderung um Ilsenburg")
        XCTAssertEqual(loop.distanceKm, 15)
        XCTAssertEqual(loop.startPlace, "Ilsenburg")
        XCTAssertFalse(loop.startsAtPlace, "Around a place means somewhere near it.")
        let untouched = PlanDraft()
        var unreadable = untouched
        unreadable.adopt(words: "irgendwas Schönes")
        XCTAssertEqual(unreadable.extraWish, "irgendwas Schönes", "What no word can say goes along as written.")
        unreadable.extraWish = ""
        XCTAssertEqual(unreadable, untouched)
    }

    func testAWishForSeveralDaysKeepsEverythingThatWasSaid() {
        var draft = PlanDraft()
        draft.adopt(words: "Ich möchte eine mehrtägige Wanderung mit Freunden in der Sächsischen Schweiz, 4 Tage, mit Aussicht und Einkehr")
        XCTAssertEqual(draft.shape, .multiDay)
        XCTAssertEqual(draft.days, 4)
        XCTAssertEqual(draft.startPlace, "Sächsische Schweiz")
        XCTAssertFalse(draft.startsAtPlace)
        XCTAssertFalse(draft.needsPlace)
        XCTAssertEqual(draft.wishes, [.viewpoint])
        XCTAssertTrue(draft.wantsFood)
        XCTAssertEqual(draft.extraWish, "mit Freunden")
    }

    func testOnlyWhatNoWordCanSayStaysAsOwnWords() {
        let expected = [
            ("Ich möchte eine Runde laufen", ""),
            ("Eine gemütliche Runde um Goslar, etwa 12 km", "gemütliche Runde"),
            ("Mit Oma 5 km ab hier", "Mit Oma"),
            ("Drei Tage im Harz wandern mit Aussicht auf den Brocken", "mit Aussicht auf den Brocken"),
            ("Rundwanderung ab Goslar, ungefähr 12 km, durch den Wald, mit schöner Aussicht", ""),
            ("Radtour von Lüneburg nach Amelinghausen, ohne Treppen", "ohne Treppen"),
            ("I want to hike a loop near Keswick with my dog", "with my dog")
        ]
        for (text, own) in expected {
            var draft = PlanDraft()
            draft.adopt(words: text)
            XCTAssertEqual(draft.extraWish, own, text)
        }
    }

    // MARK: Sentence and session

    func testTheSentenceReadsNaturally() {
        let now = Date(timeIntervalSince1970: 1_798_628_400) // 2026-12-30 12:00 in Berlin
        var draft = PlanDraft(activity: .hiking, distanceKm: 15)
        XCTAssertEqual(PlanSentence(draft: draft, language: .german, now: now).plainText, "Eine Runde zu Fuß, 15 km ab hier irgendwann")
        draft.plannedStart = now.addingTimeInterval(3 * 86_400)
        draft.toggleWish(.viewpoint)
        draft.toggleWish(.water)
        XCTAssertEqual(PlanSentence(draft: draft, language: .german, now: now).plainText,
                       "Eine Runde zu Fuß, 15 km ab hier am Samstag mit Wasser und Aussicht")
        XCTAssertEqual(PlanSentence(draft: draft, language: .english, now: now).plainText,
                       "A loop on foot, 15 km from here on Saturday with water and views")
        draft.shape = .pointToPoint
        draft.start = .place
        XCTAssertTrue(PlanSentence(draft: draft, language: .german, now: now).units.contains { $0.token == .start && $0.isOpen })
        draft.startPlace = "Sächsische Schweiz"
        XCTAssertEqual(PlanSentence(draft: draft, language: .german, now: now).plainText,
                       "Eine Strecke zu Fuß, 15 km in der Region Sächsische Schweiz, Ziel offen, am Samstag mit Wasser und Aussicht")
        draft.extraWish = "gemütlich"
        XCTAssertTrue(PlanSentence(draft: draft, language: .german, now: now).plainText.hasSuffix("mit Wasser und Aussicht, „gemütlich“"))
        draft.extraWish = ""
        draft.startsAtPlace = true
        draft.destination = "Schmilka"
        XCTAssertEqual(PlanSentence(draft: draft, language: .german, now: now).plainText,
                       "Eine Strecke zu Fuß von Sächsische Schweiz nach Schmilka am Samstag mit Wasser und Aussicht")
        for shape in PlanDraft.shapes {
            draft.shape = shape
            let units = PlanSentence(draft: draft, language: .german, now: now).units
            XCTAssertEqual(Set(units.map(\.id)).count, units.count, "Every word has its own identity.")
        }
    }

    // MARK: Tapping and writing

    func testTheWordsNameTheKindUntilSomebodyPicksOne() {
        let session = PlanSession()
        session.describe()
        XCTAssertNil(session.shape)
        session.words = "Ich möchte eine Runde laufen"
        XCTAssertEqual(session.shape, .loop)
        XCTAssertFalse(session.hasChosenShape)
        XCTAssertNil(session.request(here: nil, language: .german).routeType)
        session.words = "Ich möchte eine mehrtägige Wanderung mit Freunden"
        XCTAssertEqual(session.shape, .multiDay)
        XCTAssertTrue(session.asksForDays)
        session.draft.setDays(4)
        XCTAssertEqual(session.request(here: nil, language: .german).prompt, "Ich möchte eine mehrtägige Wanderung mit Freunden, 4 Tage")
        session.words += ", 3 Tage"
        XCTAssertFalse(session.asksForDays)
        session.choose(.pointToPoint)
        XCTAssertEqual(session.shape, .pointToPoint)
        XCTAssertEqual(session.request(here: nil, language: .german).routeType, .pointToPoint)
        session.choose(.pointToPoint)
        XCTAssertEqual(session.shape, .multiDay, "The same tap again leaves it to the words.")
    }

    func testGoingBackAndForthLosesNothing() {
        let session = PlanSession()
        session.describe()
        let text = "Ich möchte eine Runde um Goslar laufen, etwa 12 km, mit meiner Oma"
        session.words = text
        session.showSentence()
        XCTAssertEqual(session.draft.startPlace, "Goslar")
        XCTAssertEqual(session.draft.distanceKm, 12)
        session.showWords(language: .german)
        XCTAssertEqual(session.words, text, "Nothing was tapped, so the own words stay.")
        session.showSentence()
        session.draft.setDistance(15)
        session.showWords(language: .german)
        XCTAssertTrue(session.words.contains("15 km"), session.words)
        XCTAssertTrue(session.words.contains("Oma"), session.words)
        session.showSentence()
        XCTAssertEqual(session.draft.distanceKm, 15)
        XCTAssertEqual(session.draft.startPlace, "Goslar")
    }

    func testAnEmptyTextKeepsWhatWasTapped() {
        let session = PlanSession()
        session.tapTogether(start: .place)
        XCTAssertEqual(session.activeToken, .start)
        session.draft.shape = .multiDay
        session.showWords(language: .german)
        XCTAssertEqual(session.words, "", "Half a sentence without a place is no start for a text.")
        XCTAssertEqual(session.shape, .multiDay)
        session.showSentence()
        XCTAssertEqual(session.draft.shape, .multiDay)
        XCTAssertEqual(session.draft.start, .place)
    }

    func testTheRequestCarriesWhatWasTapped() {
        let session = PlanSession()
        session.tapTogether(start: .here)
        session.draft.shape = .multiDay
        session.draft.destination = "Schierke"
        let here = CoreLocationCurrentLocationService.candidate(for: CLLocation(latitude: 51.8, longitude: 10.7), placeName: "Ilsenburg")
        let request = session.request(here: here, language: .german)
        XCTAssertEqual(request.prompt, "3-tägige Wanderung von Ilsenburg nach Schierke")
        XCTAssertEqual(request.routeType, .multiDay)
        XCTAssertEqual(request.start, here)

        session.isOpen = false
        session.resume(prompt: request.prompt)
        XCTAssertEqual(session.mode, .sentence, "Changing a tapped wish shows the same sentence again.")
        session.resume(prompt: "Rundwanderung ab Goslar")
        XCTAssertEqual(session.mode, .words)
        XCTAssertEqual(session.words, "Rundwanderung ab Goslar")
    }

    func testOwnWordsAreSentExactlyAsWritten() {
        let session = PlanSession()
        session.describe()
        XCTAssertFalse(session.canSubmit)
        session.words = " Mit Oma 5 km um den Teich, bitte ohne Treppen "
        XCTAssertTrue(session.canSubmit)
        let request = session.request(here: nil, language: .german)
        XCTAssertEqual(request.prompt, "Mit Oma 5 km um den Teich, bitte ohne Treppen")
        XCTAssertNil(request.routeType, "The words decide the kind until someone picks one.")
    }

    func testAChosenDayStartsAtTenOrLaterToday() {
        let calendar = Calendar.current
        let now = calendar.date(bySettingHour: 14, minute: 20, second: 0, of: .now)!
        let today = PlanCopy.start(on: now, keeping: nil, now: now, calendar: calendar)
        XCTAssertEqual(calendar.component(.hour, from: today), 15)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        let start = PlanCopy.start(on: tomorrow, keeping: nil, now: now, calendar: calendar)
        XCTAssertEqual(calendar.component(.hour, from: start), 10)
        XCTAssertTrue(calendar.isDate(start, inSameDayAs: tomorrow))
        XCTAssertGreaterThan(PlanCopy.start(on: now, keeping: nil, now: calendar.date(bySettingHour: 23, minute: 40, second: 0, of: now)!, calendar: calendar), now)
    }

    func testUsableLocationRequiresACurrentValidFix() {
        let now = Date()
        func fix(accuracy: Double, age: TimeInterval) -> CLLocation {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: 52.3, longitude: 13.2),
                       altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1,
                       timestamp: now.addingTimeInterval(-age))
        }
        XCTAssertTrue(CoreLocationCurrentLocationService.isUsable(fix(accuracy: 25, age: 5), now: now))
        XCTAssertFalse(CoreLocationCurrentLocationService.isUsable(fix(accuracy: 300, age: 5), now: now))
        XCTAssertFalse(CoreLocationCurrentLocationService.isUsable(fix(accuracy: 25, age: 60), now: now))
        XCTAssertFalse(CoreLocationCurrentLocationService.isUsable(fix(accuracy: -1, age: 5), now: now))
    }
}
