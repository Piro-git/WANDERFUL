import XCTest
@testable import TrailMind

/// Where the panel over the map comes to rest after a pull.
@MainActor
final class PullUpPanelTests: XCTestCase {
    private let heights: [CGFloat] = [90, 420, 760]

    private func rest(_ level: PanelLevel, _ travel: CGFloat) -> PanelLevel { PanelLevel.landing(from: level, heights: heights, travel: travel) }

    func testAPullDownLeavesOneLineAndAPullUpBringsThePanelBack() {
        XCTAssertEqual(rest(.middle, 300), .small)
        XCTAssertEqual(rest(.small, -300), .middle)
        XCTAssertEqual(rest(.middle, -300), .open)
        XCTAssertEqual(rest(.open, 300), .middle)
    }

    func testAShortFlickIsOneStepAndATouchIsNone() {
        XCTAssertEqual(rest(.middle, 80), .small)
        XCTAssertEqual(rest(.middle, -80), .open)
        XCTAssertEqual(rest(.open, 80), .middle)
        for level in PanelLevel.allCases {
            XCTAssertEqual(rest(level, 20), level)
            XCTAssertEqual(rest(level, -20), level)
        }
    }

    func testALongPullPassesTheMiddleAndTheEndsHold() {
        XCTAssertEqual(rest(.open, 700), .small)
        XCTAssertEqual(rest(.small, -700), .open)
        XCTAssertEqual(rest(.small, 400), .small)
        XCTAssertEqual(rest(.open, -400), .open)
    }

    /// The editor has no third height.
    func testWithoutASecondPartThePanelStaysInTheMiddle() {
        let heights: [CGFloat] = [90, 420, 420]
        XCTAssertEqual(PanelLevel.landing(from: .middle, heights: heights, travel: -300), .middle)
        XCTAssertEqual(PanelLevel.landing(from: .middle, heights: heights, travel: 120), .small)
        XCTAssertEqual(PanelLevel.landing(from: .small, heights: heights, travel: -700), .middle)
        XCTAssertEqual(PanelLevel.landing(from: .middle, heights: [], travel: 300), .middle)
    }
}
