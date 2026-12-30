import XCTest
import SwiftUI
@testable import TrailMind

@MainActor
final class RouteWeatherTests: XCTestCase {
    /// 2026-10-01 08:00:00 UTC, on an hour boundary; fixed fixture clock, no network.
    private let now = Date(timeIntervalSince1970: 1_790_841_600)
    private let source = RouteWeather.Source(
        serviceName: "Apple Weather",
        legalPageURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!,
        markLightURL: URL(string: "https://weatherkit.apple.com/assets/branding/combined-mark-light.png")!,
        markDarkURL: URL(string: "https://weatherkit.apple.com/assets/branding/combined-mark-dark.png")!
    )

    private func conditions(_ date: Date, temperature: Double = 10, chance: Double = 0, gust: Double = 20,
                            kind: RouteWeather.PrecipitationKind = .none, uv: Int = 2) -> RouteWeather.Conditions {
        RouteWeather.Conditions(date: date, temperatureC: temperature, precipitationChance: chance,
                                precipitationMm: chance > 0.5 ? 1 : 0, precipitation: kind,
                                windKmh: 12, gustKmh: gust, uvIndex: uv, symbolName: chance > 0.5 ? "cloud.rain" : "cloud.sun")
    }

    private func hours(from start: Date, count: Int, temperature: Double = 10) -> [RouteWeather.Conditions] {
        (0..<count).map { index -> RouteWeather.Conditions in
            conditions(start.addingTimeInterval(Double(index) * 3600), temperature: temperature + Double(index))
        }
    }

    private func tripHours(_ values: [RouteWeather.Conditions]) -> [RouteWeather.TripHour] {
        values.map { RouteWeather.TripHour(pointFraction: 0, conditions: $0) }
    }

    private func forecast(start: Date, checked: Date, hasAttribution: Bool = true, durationHours: Double = 4) -> RouteWeather {
        let lastHour = Int(durationHours)
        let values = (0...lastHour).map { index -> RouteWeather.Conditions in
            let hour = start.addingTimeInterval(Double(index) * 3600)
            return conditions(hour, temperature: 8 + Double(index), chance: index == 3 ? 0.7 : 0.1,
                              gust: index == lastHour ? 48 : 20, kind: index == 3 ? .rain : .none)
        }
        let points = RouteWeatherPlan.sampleFractions.map { fraction in
            RouteWeather.Point(fraction: fraction, latitude: 50, longitude: 10,
                               arrivalAt: start.addingTimeInterval(fraction * durationHours * 3600),
                               conditions: values[Int(fraction * durationHours)])
        }
        return RouteWeather(
            state: .available, plannedStartAt: start, durationHours: durationHours, checkedAt: checked,
            windowEnd: start.addingTimeInterval(durationHours * 3600), source: hasAttribution ? source : nil,
            hours: values.map { value in
                let fraction = RouteWeatherPlan.pointFraction(forHourStarting: value.date, start: start, durationHours: durationHours)
                return RouteWeather.TripHour(pointFraction: fraction, conditions: value)
            },
            points: points,
            daylight: .init(sunrise: start.addingTimeInterval(-3 * 3600), sunset: start.addingTimeInterval(4.5 * 3600)),
            updatedAt: checked.addingTimeInterval(-1800), expiresAt: checked.addingTimeInterval(3600)
        )
    }

    func testPrecheckRejectsLongPastAndDistantWindows() {
        XCTAssertNil(RouteWeatherPlan.precheck(start: now.addingTimeInterval(3600), durationHours: 4, now: now))
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now, durationHours: 25, now: now), .durationUnsupported)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now.addingTimeInterval(-7200), durationHours: 4, now: now), .outsideHorizon)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now.addingTimeInterval(239 * 3600), durationHours: 4, now: now), .outsideHorizon)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now, durationHours: 0, now: now), .unavailable)
        XCTAssertEqual(RouteWeatherPlan.precheck(start: now, durationHours: .nan, now: now), .unavailable)
    }

    func testHourWindowRunsFromStartHourThroughFinishHour() {
        let start = now.addingTimeInterval(600) // 10 minutes past an hour
        let window = RouteWeatherPlan.hourWindow(start: start, durationHours: 2.5)
        XCTAssertEqual(window.start, now)
        XCTAssertEqual(window.end, now.addingTimeInterval(3 * 3600))
        // A finish exactly on the hour still includes the hour you arrive in.
        XCTAssertEqual(RouteWeatherPlan.hourWindow(start: now, durationHours: 4).end, now.addingTimeInterval(5 * 3600))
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

    func testTimelineTakesEachHourAtThePointYouReachThen() throws {
        let forecasts = Dictionary(uniqueKeysWithValues: RouteWeatherPlan.sampleFractions.map { fraction in
            (fraction, hours(from: now, count: 5, temperature: fraction * 100))
        })
        let timeline = try XCTUnwrap(RouteWeatherPlan.timeline(start: now, durationHours: 4, forecasts: forecasts))
        XCTAssertEqual(timeline.map(\.pointFraction), [0, 0.5, 0.5, 1, 1])
        XCTAssertEqual(timeline.map(\.conditions.temperatureC), [0, 51, 52, 103, 104])

        let finish = try XCTUnwrap(RouteWeatherPlan.point(
            fraction: 1, location: GeoPoint(latitude: 50, longitude: 10), start: now, durationHours: 4,
            conditions: forecasts[1] ?? []))
        XCTAssertEqual(finish.arrivalAt, now.addingTimeInterval(4 * 3600))
        XCTAssertEqual(finish.conditions.date, now.addingTimeInterval(4 * 3600))
    }

    func testIncompleteForecastIsNotPresentedAsCoverage() {
        var forecasts = Dictionary(uniqueKeysWithValues: RouteWeatherPlan.sampleFractions.map {
            ($0, hours(from: now, count: 5))
        })
        forecasts[1] = hours(from: now, count: 4) // finish hour missing
        XCTAssertNil(RouteWeatherPlan.timeline(start: now, durationHours: 4, forecasts: forecasts))
        var broken = hours(from: now, count: 5)
        broken[1] = conditions(broken[1].date, temperature: .nan)
        forecasts[1] = hours(from: now, count: 5)
        forecasts[0.5] = broken
        XCTAssertNil(RouteWeatherPlan.timeline(start: now, durationHours: 4, forecasts: forecasts))
        XCTAssertNil(RouteWeatherPlan.point(fraction: 0, location: GeoPoint(latitude: 50, longitude: 10),
                                            start: now, durationHours: 4, conditions: []))
    }

    func testOutlookSaysWhenRainBecomesLikely() throws {
        let dry = try XCTUnwrap(RouteWeatherOutlook(hours: tripHours(hours(from: now, count: 3))))
        XCTAssertEqual(dry.precipitation, .dry)
        XCTAssertEqual(dry.wind, .moderate)
        XCTAssertEqual(dry.temperatureMinC, 10)
        XCTAssertEqual(dry.temperatureMaxC, 12)

        let showers = try XCTUnwrap(RouteWeatherOutlook(hours: tripHours([conditions(now, chance: 0.34)])))
        XCTAssertEqual(showers.precipitation, .possible(chancePercent: 30))

        let wet = tripHours([conditions(now, chance: 0.2), conditions(now.addingTimeInterval(3600), chance: 0.55, kind: .rain),
                             conditions(now.addingTimeInterval(7200), chance: 0.81, kind: .snow)])
        let likely = try XCTUnwrap(RouteWeatherOutlook(hours: wet))
        XCTAssertEqual(likely.precipitation, .likely(from: now.addingTimeInterval(3600), chancePercent: 80, kind: .snow))
        XCTAssertNil(RouteWeatherOutlook(hours: []))
    }

    func testOutlookFlagsGustsAndHighUVFromForecastNumbers() throws {
        let gusty = try XCTUnwrap(RouteWeatherOutlook(hours: tripHours([conditions(now, gust: 44.6)])))
        XCTAssertEqual(gusty.wind, .gusty(gustKmh: 45))
        XCTAssertEqual(gusty.maxGustKmh, 45)
        XCTAssertEqual(gusty.maxWindKmh, 12)
        let strong = try XCTUnwrap(RouteWeatherOutlook(hours: tripHours([conditions(now, gust: 61)])))
        XCTAssertEqual(strong.wind, .strongGusts(gustKmh: 61))
        XCTAssertEqual(strong.skyTone, .stormy)
        XCTAssertFalse(strong.hasHighUV)
        XCTAssertTrue(try XCTUnwrap(RouteWeatherOutlook(hours: tripHours([conditions(now, uv: 7)]))).hasHighUV)

        let chilly = RouteWeather.Conditions(
            date: now, temperatureC: 4, apparentTemperatureC: -1,
            precipitationChance: 0.1, precipitationMm: 0, precipitation: .none,
            windKmh: 22, gustKmh: 34, uvIndex: 1, symbolName: "cloud"
        )
        let chillyOutlook = try XCTUnwrap(RouteWeatherOutlook(hours: tripHours([chilly])))
        XCTAssertEqual(chillyOutlook.apparentMinC, -1)
        XCTAssertEqual(chillyOutlook.apparentMaxC, -1)
        XCTAssertEqual(chillyOutlook.filledSymbolName, "cloud.fill")
        XCTAssertEqual(chillyOutlook.skyTone, .cloudy)

        let nanApparent = RouteWeather.Conditions(
            date: now, temperatureC: 4, apparentTemperatureC: .nan,
            precipitationChance: 0.1, precipitationMm: 0, precipitation: .none,
            windKmh: 10, gustKmh: 15, uvIndex: 1, symbolName: "cloud"
        )
        XCTAssertFalse(nanApparent.isFinite)
    }

    func testDaylightComparesPlannedFinishWithSunset() {
        let sunrise = now.addingTimeInterval(-3600), sunset = now.addingTimeInterval(8 * 3600)
        func note(start: TimeInterval, hours: TimeInterval) -> RouteDaylightNote? {
            RouteDaylightNote(start: now.addingTimeInterval(start * 3600),
                              end: now.addingTimeInterval((start + hours) * 3600), sunrise: sunrise, sunset: sunset)
        }
        XCTAssertEqual(note(start: 6, hours: 2.5), .finishesAfterSunset(sunset: sunset, minutesAfter: 30))
        XCTAssertEqual(note(start: -2, hours: 3), .startsBeforeSunrise(sunrise: sunrise, minutesBefore: 60))
        XCTAssertEqual(note(start: 4, hours: 3.5), .closeToSunset(sunset: sunset, minutesLeft: 30))
        XCTAssertEqual(note(start: 1, hours: 3), .daylight(sunset: sunset))
        XCTAssertTrue(note(start: 6, hours: 2.5)?.needsAttention == true)
        XCTAssertFalse(note(start: 1, hours: 3)?.needsAttention == true)
        XCTAssertNil(RouteDaylightNote(start: now, end: now, sunrise: nil, sunset: nil))
    }

    func testTripStartOptionsOfferTodayTomorrowAndTheNextWeekendDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
        }
        // Wednesday morning.
        let wednesday = RouteTripStartOptions.options(now: date(4, 10, 10), calendar: calendar)
        XCTAssertEqual(wednesday.map(\.kind), [.today, .tomorrow, .weekend])
        XCTAssertEqual(wednesday.map(\.date), [date(4, 11), date(5, 9), date(7, 9)])
        // Friday evening: too late for today, and tomorrow is already Saturday.
        let friday = RouteTripStartOptions.options(now: date(6, 20), calendar: calendar)
        XCTAssertEqual(friday.map(\.kind), [.tomorrow, .weekend])
        XCTAssertEqual(friday.map(\.date), [date(7, 9), date(8, 9)])
    }

    func testPromptTomorrowMorningUsesTheExistingLocalMorningTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 20)))
        let expected = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))
        for prompt in ["Hike near me tomorrow morning", "Eine Runde bei mir morgen früh."] {
            XCTAssertEqual(RouteTripStartOptions.requestedMorning(in: prompt, now: now, calendar: calendar), expected)
        }
        for prompt in ["Hike near me", "Hike tomorrow morning at 7", "Today, not tomorrow morning"] {
            XCTAssertNil(RouteTripStartOptions.requestedMorning(in: prompt, now: now, calendar: calendar))
        }
    }

    func testDisplayAndPackingNeedFreshWeatherWithAttribution() {
        let start = now.addingTimeInterval(3600)
        let current = forecast(start: start, checked: now)
        let uncredited = forecast(start: start, checked: now, hasAttribution: false)
        let expired = forecast(start: start, checked: now.addingTimeInterval(-3601))
        for unavailable in [uncredited, expired] {
            XCTAssertNil(unavailable.displaySource(at: now))
            let context = PreparationRouteContext.make(forecast: unavailable, dark: nil, timeZone: nil,
                                                       distanceKM: 8, now: now)
            XCTAssertNil(context.weather)
            XCTAssertNil(context.weatherSource)
        }
        XCTAssertEqual(current.displaySource(at: now), source)
        let context = PreparationRouteContext.make(forecast: current, dark: nil, timeZone: nil,
                                                   distanceKM: 8, now: now)
        XCTAssertNotNil(context.weather)
        XCTAssertEqual(context.weatherSource, source)
    }

    func testForecastMustMatchTheSelectedTripBeforeReuse() {
        let start = now.addingTimeInterval(3600)
        let value = forecast(start: start, checked: now, durationHours: 4.2)
        XCTAssertTrue(value.matchesTrip(start: start, durationHours: 4.2))
        XCTAssertFalse(value.matchesTrip(start: start, durationHours: 4))
        XCTAssertFalse(value.matchesTrip(start: start.addingTimeInterval(3600), durationHours: 4.2))
        XCTAssertFalse(value.matchesTrip(start: nil, durationHours: 4.2))
        let outside = RouteWeather.unavailable(.outsideHorizon, start: start, durationHours: 4.2, now: now)
        XCTAssertTrue(outside.matchesTrip(start: start, durationHours: 4.2))
        XCTAssertNil(outside.displaySource(at: now))
    }

    func testFreshnessFollowsExpiryAndModelAge() {
        let value = forecast(start: now.addingTimeInterval(3600), checked: now)
        XCTAssertTrue(value.isFresh(at: now))
        let expiry = now.addingTimeInterval(3600)
        XCTAssertEqual(value.freshUntil, expiry)
        XCTAssertEqual(value.displaySource(at: expiry.addingTimeInterval(-1)), source)
        XCTAssertNil(value.displaySource(at: expiry))
        XCTAssertNil(PreparationRouteContext.make(forecast: value, dark: nil, timeZone: nil,
                                                    distanceKM: 8, now: expiry).weather)
        XCTAssertFalse(value.isFresh(at: now.addingTimeInterval(3601)))
        let empty = RouteWeather.unavailable(.outsideHorizon, start: now, durationHours: 4, now: now)
        XCTAssertNil(empty.freshUntil)
        XCTAssertFalse(empty.isFresh(at: now))
        XCTAssertNil(empty.source)
        XCTAssertEqual(value.daylightNote, .closeToSunset(sunset: now.addingTimeInterval(5.5 * 3600), minutesLeft: 30))
    }

    func testCardStringsHaveGermanTranslations() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "RouteWeather", withExtension: "strings",
                                                subdirectory: nil, localization: "de"))
        let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
        for key in ["Weather for your trip", "Mostly dry", "Rain likely from about %@ (%d %%)",
                    "Sunset at %@ · planned finish around %@.", "Hour by hour along the route", "Other data sources",
                    "When do you want to start?", "Daylight window", "Temperature", "Precipitation",
                    "Gusts up to %d km/h", "UV index", "Feels like %@", "−1 h", "+1 h", "Dry", "%d h"] {
            let value = try XCTUnwrap(table[key], key)
            XCTAssertNotEqual(value, key)
        }
    }

    func testNativeCardSnapshotsInEnglishGermanAndLargeText() throws {
        let snapshotNow = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970 / 3600) * 3600)
        let start = snapshotNow.addingTimeInterval(3600)
        let route = TestRouteFixtures.luneburgLoop
        let forecast = forecast(start: start, checked: Date.now, durationHours: route.durationHours)
        XCTAssertTrue(forecast.matchesTrip(start: start, durationHours: route.durationHours))
        XCTAssertTrue(forecast.isFresh(at: .now))
        for (language, size, available) in [("en", DynamicTypeSize.large, true), ("de", .large, true), ("de", .accessibility3, true), ("de", .large, false)] {
            let root = ScrollView {
                RouteWeatherCard(route: route, start: .constant(available ? start : nil),
                                 initialForecast: available ? forecast : nil).padding()
            }
            .environment(TrailTheme())
            .environment(\.locale, Locale(identifier: language))
            .environment(\.dynamicTypeSize, size)
            let host = UIHostingController(rootView: root)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host; window.makeKeyAndVisible()
            host.view.frame = window.bounds; host.view.setNeedsLayout(); host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date.now.addingTimeInterval(0.5))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                XCTAssertTrue(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
            }
            let pixels = try XCTUnwrap(image.cgImage?.dataProvider?.data) as Data
            XCTAssertGreaterThan(Set(pixels).count, 16)
            let attachment = XCTAttachment(image: image)
            attachment.name = "Weather fixture \(language) \(size) \(available ? "forecast" : "no start")"
            attachment.lifetime = .keepAlways; add(attachment)
            window.isHidden = true
        }
    }

    func testLiveWeatherKitForecastOnSignedDevice() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["WANDERFUL_LIVE_WEATHERKIT_TEST"] == "1",
            "Set TEST_RUNNER_WANDERFUL_LIVE_WEATHERKIT_TEST=1 on a signed WeatherKit device to run live WeatherKit verification."
        )
        #if targetEnvironment(simulator)
        throw XCTSkip("Live WeatherKit signing proof requires a physical iOS device.")
        #else
        let now = Date.now
        let start = try XCTUnwrap(
            RouteTripStartOptions.options(now: now).first(where: { $0.kind == .tomorrow })?.date
                ?? Calendar.current.date(byAdding: .hour, value: 12, to: now)
        )
        let route = TestRouteFixtures.luneburgLoop

        let startedAt = ContinuousClock.now
        let live = try await RouteWeatherClient().forecast(route: route, start: start)
        let elapsed = startedAt.duration(to: .now)

        XCTAssertEqual(live.state, .available, "Expected live WeatherKit forecast to be available.")
        XCTAssertTrue(live.isFresh(at: .now), "Expected live WeatherKit forecast to be fresh.")
        XCTAssertEqual(live.points.map(\.fraction), [0.0, 0.5, 1.0])
        XCTAssertFalse(live.hours.isEmpty)
        XCTAssertTrue(live.hours.allSatisfy(\.conditions.isFinite))
        XCTAssertNotNil(live.outlook)
        XCTAssertNotNil(live.updatedAt)
        XCTAssertNotNil(live.expiresAt)

        let attribution = try XCTUnwrap(live.displaySource(at: .now), "Live forecast must carry Apple Weather attribution.")
        XCTAssertFalse(attribution.serviceName.isEmpty)
        XCTAssertEqual(attribution.legalPageURL.scheme, "https")
        XCTAssertEqual(attribution.markLightURL.scheme, "https")
        XCTAssertEqual(attribution.markDarkURL.scheme, "https")

        // Verify both Apple Weather mark assets actually download and decode on device.
        for (variant, markURL) in [("light", attribution.markLightURL), ("dark", attribution.markDarkURL)] {
            let (data, response) = try await URLSession.shared.data(from: markURL)
            let http = try XCTUnwrap(response as? HTTPURLResponse)
            XCTAssertEqual(http.statusCode, 200, "Apple Weather \(variant) mark HTTP status")
            XCTAssertNotNil(UIImage(data: data), "Apple Weather \(variant) mark must decode as UIImage")
        }

        // Verify Packing List context receives live weather data and attribution.
        let packingContext = PreparationRouteContext.make(
            forecast: live,
            dark: live.daylight?.sunset,
            timeZone: .current,
            distanceKM: route.distanceKilometers,
            now: .now
        )
        XCTAssertNotNil(packingContext.weather)
        XCTAssertEqual(packingContext.weatherSource, attribution)

        // Verify outside-horizon boundary does not leak stale measurements.
        let distantStart = now.addingTimeInterval(15 * 86_400)
        let distant = try await RouteWeatherClient().forecast(route: route, start: distantStart)
        XCTAssertEqual(distant.state, .outsideHorizon)
        XCTAssertNil(distant.displaySource(at: .now))

        // Record structured live metrics as a text attachment (no coordinates or PII).
        let outlook = try XCTUnwrap(live.outlook)
        let summaryLines = [
            "bundleIdentifier=\(Bundle.main.bundleIdentifier ?? "unknown")",
            "elapsed=\(elapsed)",
            "state=\(live.state)",
            "hoursCount=\(live.hours.count)",
            "pointsCount=\(live.points.count)",
            "tempMinC=\(outlook.temperatureMinC)",
            "tempMaxC=\(outlook.temperatureMaxC)",
            "apparentMinC=\(outlook.apparentMinC.map(String.init) ?? "nil")",
            "apparentMaxC=\(outlook.apparentMaxC.map(String.init) ?? "nil")",
            "skyTone=\(outlook.skyTone)",
            "precipitation=\(outlook.precipitation)",
            "wind=\(outlook.wind)",
            "maxWindKmh=\(outlook.maxWindKmh)",
            "maxGustKmh=\(outlook.maxGustKmh)",
            "maxUV=\(outlook.maxUVIndex)",
            "daylightPresent=\(live.daylight?.sunrise != nil && live.daylight?.sunset != nil)",
            "serviceName=\(attribution.serviceName)",
            "legalPageURL=\(attribution.legalPageURL.absoluteString)",
            "markLightURL=\(attribution.markLightURL.absoluteString)",
            "markDarkURL=\(attribution.markDarkURL.absoluteString)",
            "packingWeatherPresent=\(packingContext.weather != nil)"
        ].joined(separator: "\n")
        let summaryAttachment = XCTAttachment(string: summaryLines)
        summaryAttachment.name = "Live WeatherKit Metrics"
        summaryAttachment.lifetime = .keepAlways
        add(summaryAttachment)

        // Capture Light and Dark screenshots of the live card, tile, wet/gusty scenario, and error state.
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        struct FailingWeatherProvider: RouteWeatherProviding {
            struct OfflineError: Error {}
            func forecast(route: TrailRoute, start: Date) async throws -> RouteWeather { throw OfflineError() }
            func day(route: TrailRoute, start: Date) async throws -> RouteDayForecast { throw OfflineError() }
        }
        let copyDE = RouteLocalizedCopy(route: route, language: .german)
        let copyEN = RouteLocalizedCopy(route: route, language: .english)

        // Stress-test wet + gusty + tight-sunset forecast using the real live Apple Weather attribution.
        let stressHours: [RouteWeather.TripHour] = [
            .init(pointFraction: 0.0, conditions: .init(date: start, temperatureC: 9, apparentTemperatureC: 6, precipitationChance: 0.15, precipitationMm: 0.0, precipitation: .none, windKmh: 18, gustKmh: 28, uvIndex: 3, symbolName: "cloud.sun")),
            .init(pointFraction: 0.5, conditions: .init(date: start.addingTimeInterval(3600), temperatureC: 7, apparentTemperatureC: 3, precipitationChance: 0.45, precipitationMm: 0.4, precipitation: .rain, windKmh: 28, gustKmh: 46, uvIndex: 2, symbolName: "cloud.drizzle")),
            .init(pointFraction: 0.5, conditions: .init(date: start.addingTimeInterval(7200), temperatureC: 6, apparentTemperatureC: 1, precipitationChance: 0.80, precipitationMm: 1.8, precipitation: .rain, windKmh: 34, gustKmh: 54, uvIndex: 1, symbolName: "cloud.rain")),
            .init(pointFraction: 1.0, conditions: .init(date: start.addingTimeInterval(10800), temperatureC: 5, apparentTemperatureC: 0, precipitationChance: 0.65, precipitationMm: 0.9, precipitation: .rain, windKmh: 26, gustKmh: 42, uvIndex: 1, symbolName: "cloud.rain"))
        ]
        let stressPoints: [RouteWeather.Point] = [
            .init(fraction: 0.0, latitude: 53.25, longitude: 10.41, arrivalAt: start, conditions: stressHours[0].conditions),
            .init(fraction: 0.5, latitude: 53.26, longitude: 10.43, arrivalAt: start.addingTimeInterval(5400), conditions: stressHours[2].conditions),
            .init(fraction: 1.0, latitude: 53.25, longitude: 10.41, arrivalAt: start.addingTimeInterval(10800), conditions: stressHours[3].conditions)
        ]
        let stressForecast = RouteWeather(
            state: .available,
            plannedStartAt: start,
            durationHours: 3.0,
            checkedAt: .now,
            windowEnd: start.addingTimeInterval(10800),
            source: attribution,
            hours: stressHours,
            points: stressPoints,
            daylight: .init(sunrise: start.addingTimeInterval(-3600), sunset: start.addingTimeInterval(12000)),
            updatedAt: .now,
            expiresAt: .now.addingTimeInterval(3600)
        )

        let surfaces: [(String, UIUserInterfaceStyle, CGFloat, AnyView)] = [
            ("Live WeatherKit Card Light DE", .light, 1140, AnyView(
                ScrollView {
                    RouteWeatherCard(route: route, start: .constant(start), initialForecast: live).padding()
                }
                .background(TrailTheme().field)
                .environment(TrailTheme())
                .environment(\.locale, Locale(identifier: "de"))
                .environment(\.colorScheme, .light)
            )),
            ("Live WeatherKit Card Dark EN", .dark, 1140, AnyView(
                ScrollView {
                    RouteWeatherCard(route: route, start: .constant(start), initialForecast: live).padding()
                }
                .background(TrailTheme().field)
                .environment(TrailTheme())
                .environment(\.locale, Locale(identifier: "en"))
                .environment(\.colorScheme, .dark)
            )),
            ("Live WeatherKit Rain Wind Dusk DE", .light, 1140, AnyView(
                ScrollView {
                    RouteWeatherCard(route: route, start: .constant(start), initialForecast: stressForecast).padding()
                }
                .background(TrailTheme().field)
                .environment(TrailTheme())
                .environment(\.locale, Locale(identifier: "de"))
                .environment(\.colorScheme, .light)
            )),
            ("Live WeatherKit Tile Light DE", .light, 420, AnyView(
                ScrollView {
                    RouteBeforeYouGoSection(
                        route: route, copy: copyDE, showsWeather: true, forecast: live,
                        conditions: nil, showsConditionsCheck: false, daylight: nil,
                        onWeather: {}, onConditions: {}
                    ).padding()
                }
                .background(TrailTheme().valleyBottom)
                .environment(TrailTheme())
                .environment(\.locale, Locale(identifier: "de"))
                .environment(\.colorScheme, .light)
            )),
            ("Live WeatherKit Tile Dark EN", .dark, 420, AnyView(
                ScrollView {
                    RouteBeforeYouGoSection(
                        route: route, copy: copyEN, showsWeather: true, forecast: live,
                        conditions: nil, showsConditionsCheck: false, daylight: nil,
                        onWeather: {}, onConditions: {}
                    ).padding()
                }
                .background(TrailTheme().valleyBottom)
                .environment(TrailTheme())
                .environment(\.locale, Locale(identifier: "en"))
                .environment(\.colorScheme, .dark)
            )),
            ("Live WeatherKit Offline Error", .light, 500, AnyView(
                ScrollView {
                    RouteWeatherCard(route: route, start: .constant(start), client: FailingWeatherProvider()).padding()
                }
                .background(TrailTheme().field)
                .environment(TrailTheme())
                .environment(\.locale, Locale(identifier: "de"))
                .environment(\.colorScheme, .light)
            ))
        ]

        for (name, style, height, view) in surfaces {
            let host = UIHostingController(rootView: view)
            let window = UIWindow(windowScene: scene)
            window.overrideUserInterfaceStyle = style
            window.frame = CGRect(x: 0, y: 0, width: 393, height: height)
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.frame = window.bounds
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            // Allow AsyncImage (Apple Weather mark) or the 600ms error-state fetch to complete.
            try await Task.sleep(for: .seconds(2))
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                XCTAssertTrue(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
            window.isHidden = true
        }
        #endif
    }
}
