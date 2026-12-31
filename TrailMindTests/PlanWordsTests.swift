import XCTest
@testable import TrailMind

/// What the phone reads from free text on its own, before anything is sent.
@MainActor
final class PlanWordsTests: XCTestCase {
    func testTheKindOfTourIsReadFromOrdinaryWords() {
        let expected: [(String, TrailRouteType?)] = [
            ("Ich möchte eine Runde laufen", .loop),
            ("Ich möchte eine mehrtägige Wanderung mit Freunden", .multiDay),
            ("Hunderunde mit Bruno", .loop),
            ("Rundweg im Harz, 12 km", .loop),
            ("Von Ilsenburg nach Schierke", .pointToPoint),
            ("Wanderung ab hier nach Goslar", .pointToPoint),
            ("Eine Streckenwanderung im Harz", .pointToPoint),
            ("3 Tage durch die Sächsische Schweiz", .multiDay),
            ("Drei Tage von Goslar nach Schierke", .multiDay),
            ("Hüttentour in den Alpen, 5 Tage", .multiDay),
            ("Im Grunde irgendwas Schönes, rund 10 km", nil),
            ("Etwas mit Aussicht am Wochenende", nil),
            ("I want to run a loop", .loop),
            ("A multi-day hike with friends", .multiDay),
            ("From Keswick to Grasmere", .pointToPoint),
            ("A round trip near Keswick", .loop),
            ("", nil)
        ]
        for (text, shape) in expected { XCTAssertEqual(PlanWords(text).shape, shape, text) }
    }

    func testOnlyANamedNumberOfDaysCounts() {
        XCTAssertNil(PlanWords("Eine mehrtägige Wanderung").days)
        XCTAssertEqual(PlanWords("Drei Tage im Harz wandern").days, 3)
        XCTAssertEqual(PlanWords("4-tägige Wanderung im Harz").days, 4)
        XCTAssertEqual(PlanWords("A five day hike").days, 5)
    }

    func testAPlaceIsAnAreaUnlessTheTourStartsThere() {
        let expected: [(String, String?, Bool)] = [
            ("Rundwanderung ab Goslar, 12 km", "Goslar", true),
            ("Start in Bad Schandau, 10 km", "Bad Schandau", true),
            ("Eine Runde um Ilsenburg", "Ilsenburg", false),
            ("Wandern in der Sächsischen Schweiz", "Sächsische Schweiz", false),
            ("Drei Tage im Bayerischen Wald", "Bayerischer Wald", false),
            ("Rundwanderung in der Region Elbsandsteingebirge", "Elbsandsteingebirge", false),
            ("Tour in der Nähe von Frankfurt am Main", "Frankfurt am Main", false),
            ("A hike in the Lake District", "Lake District", false),
            ("A walk near St. Andrews on Sunday", "St. Andrews", false),
            ("Eine Runde im Wald mit Freunden", nil, false),
            ("Am Samstag im Urlaub wandern", nil, false),
            ("Mit Oma 5 km um den Teich", "Teich", false)
        ]
        for (text, place, isExact) in expected {
            let read = PlanWords(text)
            XCTAssertEqual(read.place, place, text)
            XCTAssertEqual(read.isExactStart, isExact, text)
        }
    }

    func testFromHereIsNotADistanceFromHere() {
        for text in ["Runde ab hier", "10 km von hier aus", "Von meinem Standort eine Runde", "A loop from here"] {
            XCTAssertTrue(PlanWords(text).startsHere, text)
        }
        for text in ["Nicht weit von hier", "Höchstens 30 km von hier entfernt", "An hour away from here"] {
            XCTAssertFalse(PlanWords(text).startsHere, text)
        }
    }

    func testAnOutingIsNamedAfterItsPlace() {
        XCTAssertEqual(PlanWords.place(inTitle: "Sächsische Schweiz"), "Sächsische Schweiz")
        XCTAssertEqual(PlanWords.place(inTitle: "Harz-Wochenende"), "Harz")
        XCTAssertEqual(PlanWords.place(inTitle: "Wandern in der Sächsischen Schweiz"), "Sächsische Schweiz")
        XCTAssertEqual(PlanWords.place(inTitle: "Elbsandsteingebirge mit Freunden"), "Elbsandsteingebirge")
        XCTAssertNil(PlanWords.place(inTitle: "Wochenende mit Freunden"))
        XCTAssertNil(PlanWords.place(inTitle: "Wanderurlaub"))
    }
}
