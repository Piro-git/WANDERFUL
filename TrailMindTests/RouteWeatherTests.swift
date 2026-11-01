import XCTest
import SwiftUI
@testable import TrailMind

@MainActor
final class RouteWeatherTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_642_600) // fixed fixture clock, no network
    private let source = RouteWeather.Source(
        serviceName: "Apple Weather",
        legalPageURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!,
        markLightURL: URL(string: "https://weatherkit.apple.com/assets/branding/combined-mark-light.png")!,
        markDarkURL: URL(string: "https://weatherkit.apple.com/assets/branding/combined-mark-dark.png")!
    )

    private func hours(from start: Date, count: Int) -> [RouteWeatherPlan.Hour] {
        (0..<count).map { index -> RouteWeatherPlan.Hour in
            let offset = Double(index)
            let precipitation: Double = index == 2 ? 1.2 : 0
            return RouteWeatherPlan.Hour(date: start.addingTimeInterval(offset * 3600),
                                         temperatureC: 8 + offset, windKmh: 10 + offset * 3,
                                         precipitationMm: precipitation)
        }
    }

    private func forecast(start: Date, checked: Date) -> RouteWeather {
        let samples = RouteWeatherPlan.sampleFractions.map { fraction in
            RouteWeather.Sample(fraction: fraction, latitude: 50, longitude: 10 + fraction / 10,
                                temperatureMinC: 8, temperatureMaxC: 14, windMaxKmh: 22,
                                precipitationMaxMmPerHour: 1.2,
                                sourceUpdatedAt: checked.addingTimeInterval(-1800),
                                retrievedAt: checked, expiresAt: checked.addingTimeInterval(3600))
        }
        return RouteWeather(state: .available, plannedStartAt: start, durationHours: 4, checkedAt: checked,
                            windowEnd: start.addingTimeInterval(4 * 3600), source: source, samples: samples)
    }

    func testPrecheckRejectsLongPastAndDistantWindows() {
        XCTAssertNil(RouteWeatherPlan.precheck(start: now.addingTimeInterval(3600), durationHours: 4, now: now))
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now, durationHours: 25, now: now), .durationUnsupported)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now.addingTimeInterval(-7200), durationHours: 4, now: now), .outsideHorizon)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now.addingTimeInterval(239 * 3600), durationHours: 4, now: now), .outsideHorizon)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now, durationHours: 0, now: now), .unavailable)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now, durationHours: .nan, now: now), .unavailable)
    }

    func testHourWindowCoversWholeTripOnHourBoundaries() {
        let start = Date(timeIntervalSince1970: 1_790_643_000) // 10 minutes past an hour
        let window = RouteWeatherPlan.hourWindow(start: start, durationHours: 2.5)
        XCTAssertEqual(window.start.timeIntervalSince1970, 1_790_640_000)
        XCTAssertLessThanOrEqual(window.start, start)
        XCTAssertGreaterThanOrEqual(window.end, start.addingTimeInterval(2.5 * 3600))
        XCTAssertEqual(window.duration.truncatingRemainder(dividingBy: 3600), 0)
    }

    func testSamplePointsFollowRouteDistance() throws {
        let path = TestRouteFixtures.luneburgLoop.path
        let points = RouteWeatherPlan.samplePoints(path: path)
        XCTAssertEqual(points.map(\.fraction), [0, 0.5, 1])
        XCTAssertEqual(points.first?.point, path.first)
        XCTAssertEqual(points.last?.point, path.last)
        XCTAssertTrue(RouteWeatherPlan.samplePoints(path: Array(path.prefix(1))).isEmpty)
        let still = GeoPoint(latitude: 50, longitude: 10)
        XCTAssertTrue(RouteWeatherPlan.samplePoints(path: [still, still]).isEmpty)
    }

    func testSampleSummarizesOnlyHoursInsideWindow() throws {
        let window = DateInterval(start: now, duration: 4 * 3600)
        let all = hours(from: now.addingTimeInterval(-3600), count: 7)
        let sample = try XCTUnwrap(RouteWeatherPlan.sample(
            fraction: 0.5, point: GeoPoint(latitude: 50, longitude: 10), hours: all, window: window,
            updatedAt: now, expiresAt: now.addingTimeInterval(3600), retrievedAt: now))
        // Hours 1...4 of the fixture fall inside the window.
        XCTAssertEqual(sample.temperatureMinC, 9)
        XCTAssertEqual(sample.temperatureMaxC, 12)
        XCTAssertEqual(sample.windMaxKmh, 22)
        XCTAssertEqual(sample.precipitationMaxMmPerHour, 1.2)
    }

    func testPartialForecastIsNotPresentedAsCoverage() {
        let window = DateInterval(start: now, duration: 4 * 3600)
        XCTAssertNil(RouteWeatherPlan.sample(
            fraction: 0, point: GeoPoint(latitude: 50, longitude: 10), hours: hours(from: now, count: 3),
            window: window, updatedAt: now, expiresAt: now, retrievedAt: now))
        var broken = hours(from: now, count: 4)
        broken[1] = RouteWeatherPlan.Hour(date: broken[1].date, temperatureC: .nan, windKmh: 0, precipitationMm: 0)
        XCTAssertNil(RouteWeatherPlan.sample(
            fraction: 0, point: GeoPoint(latitude: 50, longitude: 10), hours: broken,
            window: window, updatedAt: now, expiresAt: now, retrievedAt: now))
    }

    func testFreshnessFollowsExpiryAndModelAge() {
        let value = forecast(start: now.addingTimeInterval(3600), checked: now)
        XCTAssertTrue(value.isFresh(at: now))
        XCTAssertFalse(value.isFresh(at: now.addingTimeInterval(3601)))
        let empty = RouteWeather.unavailable(.outsideHorizon, start: now, durationHours: 4, now: now)
        XCTAssertFalse(empty.isFresh(at: now))
        XCTAssertNil(empty.source)
    }

    func testNativeCardSnapshotsInEnglishGermanAndLargeText() throws {
        let snapshotNow = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970))
        let forecast = forecast(start: snapshotNow.addingTimeInterval(3600), checked: snapshotNow)
        XCTAssertTrue(forecast.isFresh(at: snapshotNow))
        for (language, size, available) in [("en", DynamicTypeSize.large, true), ("de", .large, true), ("de", .accessibility3, true), ("de", .large, false)] {
            let root = ScrollView {
                RouteWeatherCard(route: TestRouteFixtures.luneburgLoop, initialForecast: available ? forecast : nil).padding()
            }.environment(\.locale, Locale(identifier: language)).environment(\.dynamicTypeSize, size)
            let host = UIHostingController(rootView: root)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host; window.makeKeyAndVisible()
            host.view.frame = window.bounds; host.view.setNeedsLayout(); host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date.now.addingTimeInterval(0.1))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                XCTAssertTrue(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
            }
            let pixels = try XCTUnwrap(image.cgImage?.dataProvider?.data) as Data
            XCTAssertGreaterThan(Set(pixels).count, 16)
            let attachment = XCTAttachment(image: image)
            attachment.name = "Weather fixture \(language) \(size) \(available ? "forecast" : "no date")"
            attachment.lifetime = .keepAlways; add(attachment)
            window.isHidden = true
        }
    }
}
