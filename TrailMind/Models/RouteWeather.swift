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
    struct Sample: Sendable, Identifiable, Equatable {
        var id: Double { fraction }
        let fraction: Double
        let latitude: Double
        let longitude: Double
        let temperatureMinC: Double
        let temperatureMaxC: Double
        let windMaxKmh: Double
        let precipitationMaxMmPerHour: Double
        let sourceUpdatedAt: Date
        let retrievedAt: Date
        let expiresAt: Date
    }
    let state: State
    let plannedStartAt: Date?
    let durationHours: Double
    let checkedAt: Date
    let windowEnd: Date?
    let source: Source?
    let samples: [Sample]

    static func unavailable(_ state: State, start: Date?, durationHours: Double, now: Date) -> Self {
        Self(state: state, plannedStartAt: start, durationHours: durationHours, checkedAt: now,
             windowEnd: nil, source: nil, samples: [])
    }

    func isFresh(at now: Date) -> Bool {
        !samples.isEmpty && samples.allSatisfy { sample in
            sample.expiresAt > now && now.timeIntervalSince(sample.sourceUpdatedAt) < 24 * 3600
        }
    }
}

/// Pure planning for a route forecast: where to sample, which hours the trip covers, and how
/// hourly values are summarized. Kept free of WeatherKit so it can be tested without network.
nonisolated enum RouteWeatherPlan {
    static let maximumDurationHours = 24.0
    /// WeatherKit serves hourly forecasts for roughly the next ten days.
    static let forecastHorizon: TimeInterval = 240 * 3600
    static let sampleFractions = [0.0, 0.5, 1.0]

    struct Hour: Sendable, Equatable {
        let date: Date
        let temperatureC: Double
        let windKmh: Double
        let precipitationMm: Double
    }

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

    /// Hour-aligned interval covering the whole trip window.
    static func hourWindow(start: Date, durationHours: Double) -> DateInterval {
        let first = floor(start.timeIntervalSince1970 / 3600) * 3600
        let last = ceil(start.addingTimeInterval(durationHours * 3600).timeIntervalSince1970 / 3600) * 3600
        return DateInterval(start: Date(timeIntervalSince1970: first),
                            end: Date(timeIntervalSince1970: max(last, first + 3600)))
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

    /// Summarizes the hours inside `window`; nil when the forecast does not cover every hour.
    static func sample(fraction: Double, point: GeoPoint, hours: [Hour], window: DateInterval,
                       updatedAt: Date, expiresAt: Date, retrievedAt: Date) -> RouteWeather.Sample? {
        let covered = hours.filter { $0.date >= window.start && $0.date < window.end }
        let expected = Int((window.duration / 3600).rounded())
        guard expected > 0, Set(covered.map(\.date)).count >= expected,
              covered.allSatisfy({ $0.temperatureC.isFinite && $0.windKmh.isFinite && $0.precipitationMm.isFinite }),
              let minimum = covered.map(\.temperatureC).min(),
              let maximum = covered.map(\.temperatureC).max(),
              let wind = covered.map(\.windKmh).max(),
              let precipitation = covered.map(\.precipitationMm).max()
        else { return nil }
        return RouteWeather.Sample(
            fraction: fraction, latitude: point.latitude, longitude: point.longitude,
            temperatureMinC: minimum, temperatureMaxC: maximum,
            windMaxKmh: max(0, wind), precipitationMaxMmPerHour: max(0, precipitation),
            sourceUpdatedAt: updatedAt, retrievedAt: retrievedAt, expiresAt: expiresAt
        )
    }

    private static func distanceMeters(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let radius = 6_371_000.0
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1, dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, sqrt(h)))
    }
}
