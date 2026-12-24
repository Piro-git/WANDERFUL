import Foundation
import XCTest
@testable import TrailMind

@MainActor
final class HikingStageTests: XCTestCase {
    func testThreeDaysShareBoundariesAndCoverTheWholePath() {
        let path = (0...30).map { GeoPoint(latitude: 50, longitude: 10 + Double($0) * 0.001) }
        let stages = HikingStage.plan(path: path, days: 3)
        XCTAssertEqual(stages.map(\.range), [0...10, 10...20, 20...30])
        XCTAssertTrue(stages.allSatisfy { $0.ascent == nil && $0.nearbyStay == nil })
        XCTAssertEqual(stages.map(\.kilometers).reduce(0,+), stages.last?.finishKilometers ?? 0, accuracy: 0.001)
        XCTAssertTrue(HikingStage.plan(path: path, days: 31).isEmpty)
        XCTAssertTrue(HikingStage.plan(path: Array(path.prefix(3)), days: 3).isEmpty)
    }

    func testSparseLineCanSplitAtAnExistingVertex() {
        let path = [0.0, 0.01, 0.023, 0.036].map { GeoPoint(latitude: 50, longitude: $0) }
        XCTAssertEqual(HikingStage.plan(path: path, days: 2).map(\.range), [0...2, 2...3])
    }

    func testAscentChangesTheBreakWithoutChangingTheLine() {
        let path = (0...20).map { GeoPoint(latitude: 50, longitude: 10 + Double($0) * 0.001,
                                           elevationMeters: Double(min($0, 5)) * 10) }
        let stages = HikingStage.plan(path: path, days: 2)
        XCTAssertEqual(stages.count, 2)
        XCTAssertLessThan(stages.first?.range.upperBound ?? 20, 10)
        XCTAssertEqual(stages.compactMap(\.ascent).reduce(0,+), 50)
    }

    private func town(_ name: String, day: Int, at index: Int, north: Double = 0, lodgings: Int = 3) -> StageTown {
        .init(day: day, id: "osm:node:\(index + 1)", name: name, kind: .place,
              coordinate: .init(latitude: 50 + north, longitude: 10 + Double(index) * 0.001),
              lodgings: lodgings, offsetMeters: Int(north * 111_195))
    }

    func testDaysEndAtTheMappedVillageAndKeepTheEvenSplitElsewhere() {
        let path = (0...30).map { GeoPoint(latitude: 50, longitude: 10 + Double($0) * 0.001) }
        let village = town("Village", day: 1, at: 12, north: 0.005)
        let stages = HikingStage.plan(path: path, days: 3, towns: [village])
        XCTAssertEqual(stages.map(\.range), [0...12, 12...20, 20...30])
        XCTAssertEqual(stages.map(\.town), [village, nil, nil])
        XCTAssertEqual(stages.map(\.kilometers).reduce(0,+), stages.last?.finishKilometers ?? 0, accuracy: 0.001)
        // Too uneven: the split stays as it was, even where the route already comes near.
        let even = HikingStage.plan(path: path, days: 3, towns: [town("Uneven", day: 1, at: 20)])
        XCTAssertEqual(even.map(\.range), [0...10, 10...20, 20...30])
        XCTAssertTrue(even.allSatisfy { $0.town == nil })
    }

    func testMalformedVillagesAreDropped() {
        let path = (0...30).map { GeoPoint(latitude: 50, longitude: 10 + Double($0) * 0.001) }
        let valid = town("Village", day: 1, at: 12, north: 0.005)
        XCTAssertEqual(StageTown.checked([valid], days: 3, path: path), [valid])
        for bad in [town("Late", day: 3, at: 12), town("Empty", day: 1, at: 12, lodgings: 0),
                    town("<b>", day: 1, at: 12), town("Far", day: 1, at: 12, north: 0.02)] {
            XCTAssertTrue(StageTown.checked([bad], days: 3, path: path).isEmpty)
        }
        XCTAssertTrue(StageTown.checked([valid, town("Same day", day: 1, at: 11)], days: 3, path: path).isEmpty)
        XCTAssertTrue(StageTown.checked([valid], days: 1, path: path).isEmpty)
    }

    func testInvalidOrOldMapGeometryIsOptional() {
        let now = Date()
        func line(_ points: [[Double]]) -> MappedTrailLine {
            .init(id: "123.0", version: 1, snapshotAt: ISO8601DateFormatter().string(from: now), points: points)
        }
        let valid = line([[10,50],[10.01,50]])
        XCTAssertEqual(MappedTrailLine.checked([valid], now: now), [valid])
        XCTAssertTrue(MappedTrailLine.checked([valid,valid], now: now).isEmpty)
        XCTAssertTrue(MappedTrailLine.checked([valid], now: now.addingTimeInterval(8*86400)).isEmpty)
        XCTAssertTrue(MappedTrailLine.checked([line([[10],[20,95]])], now: now).isEmpty)
    }
}
