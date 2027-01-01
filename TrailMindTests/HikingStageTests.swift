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
