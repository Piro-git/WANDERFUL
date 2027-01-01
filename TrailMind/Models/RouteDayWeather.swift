import Foundation

/// The hourly forecast of one day at the start, halfway and the finish. Every start
/// on that day is read from it, so moving the tour asks Apple Weather only once.
nonisolated struct RouteDayWeather: Sendable {
    struct Sample: Sendable {
        let fraction: Double
        let point: GeoPoint
    }

    let samples: [Sample]
    /// Hourly values by sampled point.
    let forecasts: [Double: [RouteWeather.Conditions]]
    let source: RouteWeather.Source
    let daylight: RouteWeather.Daylight?
    let checkedAt: Date
    let updatedAt: Date?
    let expiresAt: Date?

    /// The forecast for a tour starting at this time, as the weather card shows it.
    func weather(start: Date, durationHours: Double) -> RouteWeather {
        var points: [RouteWeather.Point] = []
        for sample in samples {
            guard let point = RouteWeatherPlan.point(fraction: sample.fraction, location: sample.point, start: start, durationHours: durationHours,
                                                     conditions: forecasts[sample.fraction] ?? []) else { break }
            points.append(point)
        }
        guard points.count == samples.count, !points.isEmpty,
              let hours = RouteWeatherPlan.timeline(start: start, durationHours: durationHours, forecasts: forecasts) else {
            return .unavailable(.outsideHorizon, start: start, durationHours: durationHours, now: checkedAt)
        }
        return RouteWeather(state: .available, plannedStartAt: start, durationHours: durationHours, checkedAt: checkedAt,
                            windowEnd: start.addingTimeInterval(durationHours * 3_600), source: source, hours: hours, points: points,
                            daylight: daylight, updatedAt: updatedAt, expiresAt: expiresAt)
    }

    /// The hours of the day that are wet where the tour is at that time. Before the start
    /// and after the finish that is the start and the finish themselves.
    func wetHours(start: Date, durationHours: Double) -> [RouteWeather.Conditions] {
        guard durationHours > 0 else { return [] }
        let hours = Set(forecasts.values.flatMap { $0.map(\.date) }).sorted()
        return hours.compactMap { hour in
            let fraction = RouteWeatherPlan.pointFraction(forHourStarting: hour, start: start, durationHours: durationHours)
            return forecasts[fraction]?.first { $0.date == hour && $0.isWet }
        }
    }
}

extension RouteWeather.Conditions {
    /// One meaning of a wet hour for the whole trip: likely, or a measurable amount.
    nonisolated var isWet: Bool {
        precipitationChance >= RouteWeatherOutlook.likelyChance || precipitationMm >= PreparationRouteContext.rainMmPerHour
    }
}

/// What the weather and the evening mean for one tour on one day.
nonisolated struct TourConditions: Equatable, Sendable {
    enum Sky: Equatable, Sendable {
        case dry
        case showers(chancePercent: Int)
        /// `until` is nil when it stays wet until the finish.
        case wet(from: Date, until: Date?, kind: RouteWeather.PrecipitationKind)
    }

    let start: Date
    let end: Date
    /// Nil without a usable forecast.
    var sky: Sky?
    var lowC: Int?
    var highC: Int?
    var gustKmh: Int?
    /// When it is dark at the start point.
    var dark: Date?
    /// Rain later that day, after the finish.
    var rainAfterwards = false

    init(start: Date, durationHours: Double, weather: RouteDayWeather?, dark: Date?, now: Date = .now) {
        self.start = start
        end = start.addingTimeInterval(durationHours * 3_600)
        self.dark = dark
        guard let weather else { return }
        let forecast = weather.weather(start: start, durationHours: durationHours)
        guard forecast.displaySource(at: now) != nil, let outlook = forecast.outlook else { return }
        lowC = outlook.temperatureMinC
        highC = outlook.temperatureMaxC
        gustKmh = outlook.maxGustKmh
        let wet = forecast.hours.map(\.conditions).filter(\.isWet)
        if let first = wet.first, let last = wet.last {
            let kind = wet.contains { $0.precipitation == .snow } ? (wet.allSatisfy { $0.precipitation == .snow } ? .snow : .mixed)
                : wet.contains { $0.precipitation == .mixed } ? RouteWeather.PrecipitationKind.mixed : .rain
            let until = last.date.addingTimeInterval(3_600)
            sky = .wet(from: max(start, first.date), until: until < end ? until : nil, kind: kind)
        } else if outlook.maxPrecipitationChancePercent >= Int(RouteWeatherOutlook.possibleChance * 100) {
            sky = .showers(chancePercent: outlook.maxPrecipitationChancePercent)
        } else {
            sky = .dry
        }
        if case .wet = sky {} else {
            rainAfterwards = weather.wetHours(start: start, durationHours: durationHours)
                .contains { $0.date >= end && $0.date < end.addingTimeInterval(6 * 3_600) }
        }
    }

    /// Orders the days of a tour by what they ask of the pack. Rain counts most.
    var demands: Int {
        var demands = switch sky { case .wet: 8; case .showers: 2; case .dry, nil: 0 }
        if arrivesInTheDark { demands += 4 }
        switch buddyWeather { case .cold: demands += 3; case .hot: demands += 1; case .rain, .fair: break }
        return demands
    }

    var arrivesInTheDark: Bool { dark.map { end > $0 } ?? false }

    /// How far along the tour the rain starts at an even pace. Zero when it rains from the beginning.
    func rainFromKilometer(distanceKM: Double) -> Double? {
        guard case let .wet(from, _, _) = sky, end > start else { return nil }
        return distanceKM * from.timeIntervalSince(start) / end.timeIntervalSince(start)
    }

    /// Buddy's clothes. Warm and cold follow the same limits as the packing list.
    var buddyWeather: BuddyWeather {
        if case let .wet(_, _, kind) = sky { return kind == .snow ? .cold : .rain }
        if let lowC, Double(lowC) < PreparationRouteContext.coldC { return .cold }
        if let highC, Double(highC) >= PreparationRouteContext.heatC { return .hot }
        return .fair
    }
}
