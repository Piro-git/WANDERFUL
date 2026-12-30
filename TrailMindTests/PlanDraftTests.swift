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

    func testMissingPlacesAreNamedInOrder() {
        var draft = PlanDraft()
        XCTAssertNil(draft.missing, "A loop from here needs nothing else.")
        draft.shape = .pointToPoint
        XCTAssertEqual(draft.missing, .destination)
        draft.start = .place
        XCTAssertEqual(draft.missing, .start)
        draft.startPlace = "Goslar"
        draft.destination = "  "
        XCTAssertEqual(draft.missing, .destination)
        draft.destination = "Bad Harzburg"
        XCTAssertNil(draft.missing)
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
        let untouched = PlanDraft()
        var unreadable = untouched
        unreadable.adopt(words: "irgendwas Schönes")
        XCTAssertEqual(unreadable, untouched)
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
        XCTAssertTrue(PlanSentence(draft: draft, language: .german, now: now).units.contains { $0.token == .destination && $0.isOpen })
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
