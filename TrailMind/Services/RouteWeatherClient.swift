import CoreLocation
import Foundation
import WeatherKit

protocol RouteWeatherProviding {
    func forecast(route: TrailRoute, start: Date) async throws -> RouteWeather
    /// The day of this start, for trying other times without asking again.
    func day(route: TrailRoute, start: Date) async throws -> RouteDayForecast
}

nonisolated enum RouteDayForecast: Sendable {
    case available(RouteDayWeather)
    case unavailable(RouteWeather.State)
}

/// Route forecast from Apple WeatherKit on the device. Only the three sampled route
/// coordinates and the hours of the trip or its day reach Apple; no prompt, profile or
/// backend is involved.
struct RouteWeatherClient: RouteWeatherProviding {
    private let service: WeatherService

    init(service: WeatherService = .shared) {
        self.service = service
    }

    func forecast(route: TrailRoute, start: Date) async throws -> RouteWeather {
        let now = Date.now
        let duration = route.durationHours
        if let state = RouteWeatherPlan.precheck(start: start, durationHours: duration, now: now) {
            return .unavailable(state, start: start, durationHours: duration, now: now)
        }
        let window = RouteWeatherPlan.hourWindow(start: start, durationHours: duration)
        guard let weather = try await weather(along: route, in: window, start: start, now: now) else {
            return .unavailable(.unavailable, start: start, durationHours: duration, now: now)
        }
        return weather.weather(start: start, durationHours: duration)
    }

    func day(route: TrailRoute, start: Date) async throws -> RouteDayForecast {
        let now = Date.now
        if let state = RouteWeatherPlan.precheck(start: start, durationHours: route.durationHours, now: now) { return .unavailable(state) }
        let window = RouteWeatherPlan.dayWindow(of: start, durationHours: route.durationHours, now: now)
        guard let weather = try await weather(along: route, in: window, start: start, now: now) else { return .unavailable(.unavailable) }
        return .available(weather)
    }

    private func weather(along route: TrailRoute, in window: DateInterval, start: Date, now: Date) async throws -> RouteDayWeather? {
        let samples = RouteWeatherPlan.samplePoints(path: route.path).map { RouteDayWeather.Sample(fraction: $0.fraction, point: $0.point) }
        guard samples.count == RouteWeatherPlan.sampleFractions.count else { return nil }

        async let attributionTask = service.attribution
        async let startHourlyTask = hourly(at: samples[0].point, in: window)
        async let halfwayHourlyTask = hourly(at: samples[1].point, in: window)
        async let finishHourlyTask = hourly(at: samples[2].point, in: window)
        async let daylightTask = daylight(at: samples[0].point, start: start)

        let (attribution, startHourly, halfwayHourly, finishHourly) = try await (
            attributionTask, startHourlyTask, halfwayHourlyTask, finishHourlyTask
        )
        let resolvedDaylight = await daylightTask
        try Task.checkCancellation()

        let hourly = [startHourly, halfwayHourly, finishHourly]
        return RouteDayWeather(
            samples: samples,
            forecasts: Dictionary(uniqueKeysWithValues: zip(samples, hourly).map { ($0.fraction, $1.forecast.map(Self.conditions)) }),
            source: RouteWeather.Source(
                serviceName: attribution.serviceName,
                legalPageURL: attribution.legalPageURL,
                markLightURL: attribution.combinedMarkLightURL,
                markDarkURL: attribution.combinedMarkDarkURL
            ),
            daylight: resolvedDaylight,
            checkedAt: now,
            updatedAt: hourly.map(\.metadata.date).min(),
            expiresAt: hourly.map(\.metadata.expirationDate).min()
        )
    }

    private func hourly(at point: GeoPoint, in window: DateInterval) async throws -> Forecast<HourWeather> {
        try await service.weather(for: CLLocation(latitude: point.latitude, longitude: point.longitude),
                                  including: .hourly(startDate: window.start, endDate: window.end))
    }

    /// Sunrise and sunset for the start day at the start point. Optional: the trip forecast
    /// stays usable when the daily forecast cannot be loaded.
    private func daylight(at point: GeoPoint, start: Date) async -> RouteWeather.Daylight? {
        guard let daily = try? await service.weather(
            for: CLLocation(latitude: point.latitude, longitude: point.longitude),
            including: .daily(startDate: start.addingTimeInterval(-86_400), endDate: start.addingTimeInterval(86_400))
        ), let day = daily.forecast.last(where: { $0.date <= start }) else { return nil }
        return .init(sunrise: day.sun.sunrise, sunset: day.sun.sunset)
    }

    private static func conditions(_ hour: HourWeather) -> RouteWeather.Conditions {
        let kind: RouteWeather.PrecipitationKind = switch hour.precipitation {
        case .none: .none
        case .rain: .rain
        case .snow: .snow
        default: .mixed
        }
        let wind = hour.wind.speed.converted(to: .kilometersPerHour).value
        return .init(
            date: hour.date,
            temperatureC: hour.temperature.converted(to: .celsius).value,
            apparentTemperatureC: hour.apparentTemperature.converted(to: .celsius).value,
            precipitationChance: hour.precipitationChance,
            precipitationMm: hour.precipitationAmount.converted(to: .millimeters).value,
            precipitation: kind,
            windKmh: wind,
            gustKmh: hour.wind.gust?.converted(to: .kilometersPerHour).value ?? wind,
            uvIndex: hour.uvIndex.value,
            symbolName: hour.symbolName
        )
    }
}
