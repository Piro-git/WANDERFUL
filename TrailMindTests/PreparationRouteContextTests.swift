import Foundation
import XCTest
@testable import TrailMind

final class PreparationRouteContextTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_794_571_200) // 2026-11-14 13:00 UTC

    private func input(_ activity: PreparationActivity? = .hiking, hours: Double = 4.2) -> PreparationInput {
        .init(routeID: UUID(), isHiking: activity == .hiking, distanceKM: 14.2, durationHours: hours,
              activity: activity, ascentMeters: 360)
    }
    private func weather(minC: Double = 10, maxC: Double = 18, wind: Double = 10, rain: Double = 0, rainFromKm: Double? = nil)
        -> PreparationRouteContext.Weather {
        .init(minimumC: minC, maximumC: maxC, maximumWindKmh: wind, maximumPrecipitationMmPerHour: rain,
              rainFromKm: rainFromKm, checkedAt: start)
    }
    private func ids(_ input: PreparationInput) -> Set<String> {
        Set(PreparationCatalogue.items(for: input, stay: .day).map(\.id))
    }

    func testLateArrivalPromotesTheHeadlampFirst() {
        let context = PreparationRouteContext(plannedStart: start, dark: start.addingTimeInterval(4 * 3_600),
                                              weather: weather(minC: 2, maxC: 8, wind: 35, rain: 0.6, rainFromKm: 9))
        let route = input()
        let highlights = PreparationHighlight.highlights(context: context, input: route, available: ids(route), waterLitres: 2.5)
        XCTAssertEqual(highlights.map(\.itemID), ["light", "layers", "water"])
        guard case let .dark(arrival, _) = highlights[0] else { return XCTFail("Expected darkness first") }
        XCTAssertEqual(arrival, start.addingTimeInterval(4.2 * 3_600))
    }

    func testArrivalInDaylightAndMildWeatherOnlyKeepWater() {
        let context = PreparationRouteContext(plannedStart: start, dark: start.addingTimeInterval(8 * 3_600), weather: weather())
        let route = input()
        let highlights = PreparationHighlight.highlights(context: context, input: route, available: ids(route), waterLitres: 2)
        XCTAssertEqual(highlights, [.water(litres: 2)])
    }

    func testWithoutContextNothingIsGuessed() {
        let route = input()
        XCTAssertEqual(PreparationHighlight.highlights(context: nil, input: route, available: ids(route), waterLitres: 1.5),
                       [.water(litres: 1.5)])
        let noStart = PreparationRouteContext(plannedStart: nil, dark: start, weather: nil)
        XCTAssertEqual(PreparationHighlight.highlights(context: noStart, input: route, available: ids(route), waterLitres: 1.5).count, 1)
    }

    func testExcludedItemsAreNeverHighlightedAndTheLimitHolds() {
        let context = PreparationRouteContext(plannedStart: start, dark: start,
                                              weather: weather(minC: 1, maxC: 30, rain: 1))
        let route = input()
        let all = PreparationHighlight.highlights(context: context, input: route, available: ids(route), waterLitres: 3)
        XCTAssertEqual(all.count, PreparationHighlight.limit)
        let withoutLight = PreparationHighlight.highlights(context: context, input: route,
                                                           available: ids(route).subtracting(["light"]), waterLitres: 3)
        XCTAssertEqual(withoutLight.map(\.itemID), ["layers", "sun", "water"])
    }

    func testWaterEstimateIsRoundedUpToHalfLitresAndRisesInHeat() {
        XCTAssertEqual(PreparationHighlight.estimatedWaterLitres(durationHours: 4.2, ascentMeters: 360, maximumC: nil), 2.5)
        XCTAssertEqual(PreparationHighlight.estimatedWaterLitres(durationHours: 4.2, ascentMeters: 360, maximumC: 28), 3.5)
        XCTAssertEqual(PreparationHighlight.estimatedWaterLitres(durationHours: 0.2, ascentMeters: 0, maximumC: nil), 0.5)
        XCTAssertEqual(PreparationHighlight.estimatedWaterLitres(durationHours: .nan, ascentMeters: 0, maximumC: nil), 0.5)
    }

    func testRunningAndRidingGetTheirOwnListsSortedByPlacement() {
        let run = PreparationCatalogue.items(for: input(.trailRunning), stay: .day)
        let ride = PreparationCatalogue.items(for: input(.biking), stay: .day)
        XCTAssertTrue(run.contains { $0.id == "vest" })
        XCTAssertTrue(ride.contains { $0.id == "helmet" && $0.placement == .wear })
        XCTAssertTrue(ride.contains { $0.id == "repair" && $0.placement == .pack })
        XCTAssertFalse(ride.contains { $0.id == "fire" })
        for list in [run, ride, PreparationCatalogue.items(for: input(), stay: .camping)] {
            XCTAssertEqual(Set(list.map(\.id)).count, list.count)
            XCTAssertTrue(list.contains { $0.id == "water" })
            for item in list {
                XCTAssertNotEqual(item.localizedLabel(locale: Locale(identifier: "de")), item.label, item.id)
            }
        }
        XCTAssertEqual(PreparationCatalogue.items(for: input(.hiking), stay: .camping).first { $0.id == "tent" }?.placement, .overnight)
    }

    func testDepartureChecksSurviveReconciliationButNeverCountAsPacking() {
        let route = input()
        var state = PreparationCatalogue.reconcile(.init(routeID: route.routeID), input: route)
        state.statuses[DepartureCheck.share.id] = .packed
        state = PreparationCatalogue.reconcile(state, input: route)
        XCTAssertEqual(state.status(DepartureCheck.share.id), .packed)
        let items = PreparationCatalogue.items(for: route, stay: state.stay)
        XCTAssertEqual(state.progress(items: items).packed, 0)
        XCTAssertFalse(DepartureCheck.overnight.applies(stay: .day))
        XCTAssertTrue(DepartureCheck.overnight.applies(stay: .hut))
    }

    @MainActor
    func testRecentAdditionsAreLocalDeduplicatedAndCapped() throws {
        let defaults = UserDefaults(suiteName: "PreparationRecent." + UUID().uuidString)!
        let store = PreparationStore(defaults: defaults)
        store.remember("Trekking poles")
        store.remember("  ")
        store.remember("trekking poles")
        XCTAssertEqual(store.recentAdditions(), ["trekking poles"])
        for index in 0..<12 { store.remember("Item \(index)") }
        XCTAssertEqual(store.recentAdditions().count, 8)
        XCTAssertEqual(store.recentAdditions().first, "Item 11")
    }

    @MainActor
    func testRenamingARecentItemReplacesTheOldSpellingAndKeepsUnrelatedItems() {
        let defaults = UserDefaults(suiteName: "PreparationRename." + UUID().uuidString)!
        let store = PreparationStore(defaults: defaults)
        ["Camera", "Cap", "Camra"].forEach { store.remember($0) }
        store.remember(" Camera ", replacing: "Camra")
        XCTAssertEqual(PreparationStore(defaults: defaults).recentAdditions(), ["Camera", "Cap"])
    }

    @MainActor
    func testRainSamplePositionStaysAtOrBeforeTheFinishInBothLanguages() {
        let en = RouteLocalizedCopy(route: MockRoutes.luneburgLoop, language: .english)
        let de = RouteLocalizedCopy(route: MockRoutes.luneburgLoop, language: .german)
        XCTAssertEqual(en.packingRainLocation(kilometers: 0), "rain at the start")
        XCTAssertEqual(de.packingRainLocation(kilometers: 0), "Regen am Start")
        XCTAssertEqual(en.packingRainLocation(kilometers: 0.325), "rain at about 325 m")
        XCTAssertEqual(de.packingRainLocation(kilometers: 1.789), "Regen bei ca. km 1,7")
        XCTAssertNil(en.packingRainLocation(kilometers: .nan))
    }

    @MainActor
    func testWaterAmountPersistsAndOldRecordsStillLoad() throws {
        let defaults = UserDefaults(suiteName: "PreparationWater." + UUID().uuidString)!
        let store = PreparationStore(defaults: defaults)
        let route = input()
        var state = try store.load(route)
        XCTAssertNil(state.waterLitres)
        state.waterLitres = 3
        try store.save(state)
        XCTAssertEqual(try store.load(route).waterLitres, 3)
    }
}
