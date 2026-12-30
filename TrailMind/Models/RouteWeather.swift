import Foundation

nonisolated struct RouteWeather: Sendable {
    enum State: Sendable {
        case available, outsideHorizon, durationUnsupported, unavailable
    }
    /// Apple Weather attribution returned by WeatherKit; it must be shown next to the data.
    struct Source: Sendable, Equatable {
        let serviceName: String
        let legalPageURL: URL
        let markLightURL: URL
        let markDarkURL: URL
    }
    enum PrecipitationKind: String, Sendable, Equatable {
        case none, rain, snow, mixed
    }
    /// Forecast values for one hour at one route point.
    struct Conditions: Sendable, Equatable {
        let date: Date
        let temperatureC: Double
        let apparentTemperatureC: Double?
        /// 0...1, as reported by the forecast.
        let precipitationChance: Double
        let precipitationMm: Double
        let precipitation: PrecipitationKind
        let windKmh: Double
        let gustKmh: Double
        let uvIndex: Int
        let symbolName: String

        init(date: Date, temperatureC: Double, apparentTemperatureC: Double? = nil,
             precipitationChance: Double, precipitationMm: Double, precipitation: PrecipitationKind,
             windKmh: Double, gustKmh: Double, uvIndex: Int, symbolName: String) {
            self.date = date
            self.temperatureC = temperatureC
            self.apparentTemperatureC = apparentTemperatureC
            self.precipitationChance = precipitationChance
            self.precipitationMm = precipitationMm
            self.precipitation = precipitation
            self.windKmh = windKmh
            self.gustKmh = gustKmh
            self.uvIndex = uvIndex
            self.symbolName = symbolName
        }

        var isFinite: Bool {
            temperatureC.isFinite && (apparentTemperatureC?.isFinite ?? true)
                && precipitationChance.isFinite && precipitationMm.isFinite
                && windKmh.isFinite && gustKmh.isFinite
        }
    }
    /// One hour of the trip, taken at the sampled point the mapped pace reaches in that hour.
    struct TripHour: Sendable, Identifiable, Equatable {
        var id: Date { conditions.date }
        let pointFraction: Double
        let conditions: Conditions
    }
    /// A sampled route point with the conditions forecast for the time you reach it.
    struct Point: Sendable, Identifiable, Equatable {
        var id: Double { fraction }
        let fraction: Double
        let latitude: Double
        let longitude: Double
        let arrivalAt: Date
        let conditions: Conditions
    }
    struct Daylight: Sendable, Equatable {
        let sunrise: Date?
        let sunset: Date?
    }

    let state: State
    let plannedStartAt: Date?
    let durationHours: Double
    let checkedAt: Date
    let windowEnd: Date?
    let source: Source?
    let hours: [TripHour]
    let points: [Point]
    let daylight: Daylight?
    let updatedAt: Date?
    let expiresAt: Date?

    static func unavailable(_ state: State, start: Date?, durationHours: Double, now: Date) -> Self {
        Self(state: state, plannedStartAt: start, durationHours: durationHours, checkedAt: now,
             windowEnd: nil, source: nil, hours: [], points: [], daylight: nil, updatedAt: nil, expiresAt: nil)
    }

    var freshUntil: Date? {
        guard state == .available, !hours.isEmpty, let updatedAt, let expiresAt else { return nil }
        return min(expiresAt, updatedAt.addingTimeInterval(24 * 3600))
    }

    func isFresh(at now: Date) -> Bool {
        freshUntil.map { now < $0 } ?? false
    }

    /// The finish shown in the picker, forecast and packing advice must refer to the same trip window.
    func matchesTrip(start: Date?, durationHours: Double) -> Bool {
        guard let start, plannedStartAt == start, self.durationHours == durationHours else { return false }
        return state != .available || windowEnd == start.addingTimeInterval(durationHours * 3600)
    }

    /// Only show measurements when the matching WeatherKit attribution is available.
    func displaySource(at now: Date) -> Source? {
        isFresh(at: now) ? source : nil
    }

    var outlook: RouteWeatherOutlook? { RouteWeatherOutlook(hours: hours) }

    var daylightNote: RouteDaylightNote? {
        guard let plannedStartAt, let windowEnd else { return nil }
        return RouteDaylightNote(start: plannedStartAt, end: windowEnd,
                                 sunrise: daylight?.sunrise, sunset: daylight?.sunset)
    }
}

/// The trip forecast condensed into the few facts a hiker acts on. Thresholds only describe
/// forecast numbers; they make no safety judgement.
nonisolated struct RouteWeatherOutlook: Sendable, Equatable {
    enum Precipitation: Sendable, Equatable {
        case dry
        case possible(chancePercent: Int)
        case likely(from: Date, chancePercent: Int, kind: RouteWeather.PrecipitationKind)
    }
    enum Wind: Sendable, Equatable {
        case moderate
        case gusty(gustKmh: Int)
        case strongGusts(gustKmh: Int)
    }
    enum SkyTone: Sendable, Equatable {
        case fair, cloudy, wet, stormy, cold
    }
    static let likelyChance = 0.5
    static let possibleChance = 0.25
    static let gustyKmh = 40.0
    static let strongGustKmh = 60.0
    static let highUV = 6
    static let coldC = 2.0

    let precipitation: Precipitation
    let temperatureMinC: Int
    let temperatureMaxC: Int
    let apparentMinC: Int?
    let apparentMaxC: Int?
    let wind: Wind
    let maxWindKmh: Int
    let maxGustKmh: Int
    let maxPrecipitationChancePercent: Int
    let maxPrecipitationMmPerHour: Double
    let maxUVIndex: Int
    let symbolName: String
    let skyTone: SkyTone

    init?(hours: [RouteWeather.TripHour]) {
        let conditions = hours.map(\.conditions)
        guard !conditions.isEmpty,
              let minimum = conditions.map(\.temperatureC).min(),
              let maximum = conditions.map(\.temperatureC).max(),
              let chance = conditions.map(\.precipitationChance).max(),
              let maxWind = conditions.map(\.windKmh).max(),
              let gust = conditions.map({ max($0.gustKmh, $0.windKmh) }).max(),
              let maxMm = conditions.map(\.precipitationMm).max()
        else { return nil }
        if let first = conditions.first(where: { $0.precipitationChance >= Self.likelyChance }) {
            let wettest = conditions.max { $0.precipitationChance < $1.precipitationChance } ?? first
            precipitation = .likely(from: first.date, chancePercent: Self.percent(wettest.precipitationChance),
                                    kind: wettest.precipitation == .none ? .rain : wettest.precipitation)
            symbolName = wettest.symbolName
        } else if chance >= Self.possibleChance {
            precipitation = .possible(chancePercent: Self.percent(chance))
            symbolName = conditions.max { $0.precipitationChance < $1.precipitationChance }?.symbolName ?? "cloud"
        } else {
            precipitation = .dry
            symbolName = conditions[conditions.count / 2].symbolName
        }
        temperatureMinC = Int(minimum.rounded())
        temperatureMaxC = Int(maximum.rounded())
        let apparentValues = conditions.compactMap(\.apparentTemperatureC)
        if apparentValues.count == conditions.count,
           let apparentMin = apparentValues.min(),
           let apparentMax = apparentValues.max() {
            apparentMinC = Int(apparentMin.rounded())
            apparentMaxC = Int(apparentMax.rounded())
        } else {
            apparentMinC = nil
            apparentMaxC = nil
        }
        maxWindKmh = Int(maxWind.rounded())
        let gustValue = Int(gust.rounded())
        maxGustKmh = gustValue
        wind = gust >= Self.strongGustKmh ? .strongGusts(gustKmh: gustValue)
            : gust >= Self.gustyKmh ? .gusty(gustKmh: gustValue) : .moderate
        maxPrecipitationChancePercent = Self.percent(chance)
        maxPrecipitationMmPerHour = maxMm
        maxUVIndex = conditions.map(\.uvIndex).max() ?? 0
        if gust >= Self.strongGustKmh || symbolName.contains("bolt") {
            skyTone = .stormy
        } else if case let .likely(_, _, kind) = precipitation {
            skyTone = kind == .snow ? .cold : .wet
        } else if case .possible = precipitation {
            skyTone = .wet
        } else if minimum <= Self.coldC || symbolName.contains("snow") {
            skyTone = .cold
        } else if symbolName.hasPrefix("sun") || symbolName.contains("sun") {
            skyTone = .fair
        } else {
            skyTone = .cloudy
        }
    }

    var hasHighUV: Bool { maxUVIndex >= Self.highUV }

    /// Filled variant for high-contrast tiles and hero cards when available.
    var filledSymbolName: String {
        switch symbolName {
        case "sun.max": "sun.max.fill"
        case "cloud": "cloud.fill"
        case "cloud.sun": "cloud.sun.fill"
        case "cloud.moon": "cloud.moon.fill"
        case "cloud.drizzle": "cloud.drizzle.fill"
        case "cloud.rain": "cloud.rain.fill"
        case "cloud.heavyrain": "cloud.heavyrain.fill"
        case "cloud.snow": "cloud.snow.fill"
        case "cloud.sleet": "cloud.sleet.fill"
        case "cloud.hail": "cloud.hail.fill"
        case "cloud.fog": "cloud.fog.fill"
        case "cloud.bolt": "cloud.bolt.fill"
        case "cloud.bolt.rain": "cloud.bolt.rain.fill"
        case "cloud.sun.rain": "cloud.sun.rain.fill"
        case "cloud.sun.bolt": "cloud.sun.bolt.fill"
        default: symbolName
        }
    }

    private static func percent(_ chance: Double) -> Int {
        Int((min(max(chance, 0), 1) * 100 / 10).rounded() * 10)
    }
}

/// Daylight compared with the planned trip window (mapped moving time, no breaks).
nonisolated enum RouteDaylightNote: Sendable, Equatable {
    case finishesAfterSunset(sunset: Date, minutesAfter: Int)
    case startsBeforeSunrise(sunrise: Date, minutesBefore: Int)
    case closeToSunset(sunset: Date, minutesLeft: Int)
    case daylight(sunset: Date)

    static let closeMinutes = 60

    init?(start: Date, end: Date, sunrise: Date?, sunset: Date?) {
        guard let sunset else { return nil }
        let afterSunset = Int((end.timeIntervalSince(sunset) / 60).rounded())
        if afterSunset > 0 {
            self = .finishesAfterSunset(sunset: sunset, minutesAfter: afterSunset)
        } else if let sunrise, start < sunrise {
            self = .startsBeforeSunrise(sunrise: sunrise,
                                        minutesBefore: Int((sunrise.timeIntervalSince(start) / 60).rounded()))
        } else if -afterSunset < Self.closeMinutes {
            self = .closeToSunset(sunset: sunset, minutesLeft: -afterSunset)
        } else {
            self = .daylight(sunset: sunset)
        }
    }

    var needsAttention: Bool {
        switch self {
        case .finishesAfterSunset, .startsBeforeSunrise, .closeToSunset: true
        case .daylight: false
        }
    }
}

/// Pure planning for a route forecast: where to sample, which hours the trip covers, and which
/// point each hour belongs to. Kept free of WeatherKit so it can be tested without network.
nonisolated enum RouteWeatherPlan {
    static let maximumDurationHours = 24.0
    /// WeatherKit serves hourly forecasts for roughly the next ten days.
    static let forecastHorizon: TimeInterval = 240 * 3600
    static let sampleFractions = [0.0, 0.5, 1.0]

    /// Returns a non-available state when no forecast should be requested for this window.
    static func precheck(start: Date, durationHours: Double, now: Date) -> RouteWeather.State? {
        guard durationHours.isFinite, durationHours > 0 else { return .unavailable }
        guard durationHours <= maximumDurationHours else { return .durationUnsupported }
        let end = start.addingTimeInterval(durationHours * 3600)
        guard start >= now.addingTimeInterval(-3600), end <= now.addingTimeInterval(forecastHorizon) else {
            return .outsideHorizon
        }
        return nil
    }

    /// Hour-aligned interval from the hour containing the start to the hour containing the finish.
    static func hourWindow(start: Date, durationHours: Double) -> DateInterval {
        let first = floor(start.timeIntervalSince1970 / 3600) * 3600
        let last = floor(start.addingTimeInterval(durationHours * 3600).timeIntervalSince1970 / 3600) * 3600 + 3600
        return DateInterval(start: Date(timeIntervalSince1970: first),
                            end: Date(timeIntervalSince1970: max(last, first + 3600)))
    }

    /// The rest of the start's day, and as far into the night as a late start would reach.
    static func dayWindow(of start: Date, durationHours: Double, now: Date, calendar: Calendar = .current) -> DateInterval {
        let trip = hourWindow(start: start, durationHours: durationHours)
        let midnight = calendar.startOfDay(for: start)
        let next = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight.addingTimeInterval(86_400)
        let first = min(trip.start, max(midnight, hourWindow(start: now, durationHours: 1).start))
        let last = max(trip.end, min(hourWindow(start: next, durationHours: durationHours).end, now.addingTimeInterval(forecastHorizon)))
        return DateInterval(start: first, end: last)
    }

    /// Points at the start, halfway by distance and the finish of the route line.
    static func samplePoints(path: [GeoPoint]) -> [(fraction: Double, point: GeoPoint)] {
        guard path.count >= 2, path.allSatisfy({ $0.latitude.isFinite && $0.longitude.isFinite }) else { return [] }
        var cumulative = [0.0]
        for index in 1..<path.count {
            cumulative.append(cumulative[index - 1] + distanceMeters(path[index - 1], path[index]))
        }
        guard let total = cumulative.last, total > 0 else { return [] }
        return sampleFractions.map { fraction in
            let target = total * fraction
            let index = cumulative.firstIndex { $0 >= target } ?? path.count - 1
            return (fraction, path[index])
        }
    }

    /// When the mapped pace reaches `fraction` of the route.
    static func arrival(fraction: Double, start: Date, durationHours: Double) -> Date {
        start.addingTimeInterval(fraction * durationHours * 3600)
    }

    /// The sampled point closest to where the mapped pace is in the middle of `hour`.
    static func pointFraction(forHourStarting hour: Date, start: Date, durationHours: Double) -> Double {
        let progress = hour.addingTimeInterval(1800).timeIntervalSince(start) / (durationHours * 3600)
        let clamped = min(max(progress, 0), 1)
        return sampleFractions.min { abs($0 - clamped) < abs($1 - clamped) } ?? 0
    }

    /// The trip hour by hour, or nil when any hour is missing or not finite at its point.
    static func timeline(start: Date, durationHours: Double,
                         forecasts: [Double: [RouteWeather.Conditions]]) -> [RouteWeather.TripHour]? {
        let window = hourWindow(start: start, durationHours: durationHours)
        var result: [RouteWeather.TripHour] = []
        var hour = window.start
        while hour < window.end {
            let fraction = pointFraction(forHourStarting: hour, start: start, durationHours: durationHours)
            guard let conditions = forecasts[fraction]?.first(where: { $0.date == hour }), conditions.isFinite else {
                return nil
            }
            result.append(.init(pointFraction: fraction, conditions: conditions))
            hour = hour.addingTimeInterval(3600)
        }
        return result.isEmpty ? nil : result
    }

    /// Conditions at a point for the hour the mapped pace reaches it.
    static func point(fraction: Double, location: GeoPoint, start: Date, durationHours: Double,
                      conditions: [RouteWeather.Conditions]) -> RouteWeather.Point? {
        let arrival = arrival(fraction: fraction, start: start, durationHours: durationHours)
        let hour = Date(timeIntervalSince1970: floor(arrival.timeIntervalSince1970 / 3600) * 3600)
        guard let value = conditions.first(where: { $0.date == hour }), value.isFinite else { return nil }
        return .init(fraction: fraction, latitude: location.latitude, longitude: location.longitude,
                     arrivalAt: arrival, conditions: value)
    }

    private static func distanceMeters(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let radius = 6_371_000.0
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1, dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, sqrt(h)))
    }
}

/// Quick start times offered before the person picks one; all in the device calendar.
nonisolated enum RouteTripStartOptions {
    enum Kind: String, Sendable { case today, tomorrow, weekend }
    struct Option: Sendable, Identifiable, Equatable {
        var id: String { kind.rawValue }
        let kind: Kind
        let date: Date
    }
    static let morningHour = 9
    static let latestTodayHour = 18

    static func requestedMorning(in prompt: String, now: Date = .now, calendar: Calendar = .current) -> Date? {
        let phrase = #"\b(?:tomorrow\s+morning|morgen\s+(?:früh|vormittag))\b[.!?]?\s*$"#
        guard let match = prompt.range(of: phrase, options: [.regularExpression, .caseInsensitive]),
              prompt[..<match.lowerBound].range(of: #"\b(?:not|nicht|except|außer)\s*$"#,
                                                options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        return options(now: now, calendar: calendar).first(where: { $0.kind == .tomorrow })?.date
    }

    static func options(now: Date, calendar: Calendar = .current) -> [Option] {
        var result: [Option] = []
        let nextHour = calendar.nextDate(after: now.addingTimeInterval(30 * 60), matching: DateComponents(minute: 0),
                                         matchingPolicy: .nextTime) ?? now
        if calendar.isDate(nextHour, inSameDayAs: now), calendar.component(.hour, from: nextHour) <= latestTodayHour {
            result.append(.init(kind: .today, date: nextHour))
        }
        let today = calendar.startOfDay(for: now)
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
           let morning = calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: tomorrow) {
            result.append(.init(kind: .tomorrow, date: morning))
        }
        for offset in 2...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today), calendar.isDateInWeekend(day),
                  let morning = calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: day) else { continue }
            result.append(.init(kind: .weekend, date: morning))
            break
        }
        return result
    }
}
