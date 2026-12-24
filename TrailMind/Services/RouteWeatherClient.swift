import CoreLocation
import Foundation
import WeatherKit

protocol RouteWeatherProviding {
    func forecast(route: TrailRoute, start: Date) async throws -> RouteWeather
}

/// Route forecast from Apple WeatherKit on the device. Only the three sampled route
/// coordinates and the trip window reach Apple; no prompt, profile or backend is involved.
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
        let samples = RouteWeatherPlan.samplePoints(path: route.path)
        guard samples.count == RouteWeatherPlan.sampleFractions.count else {
            return .unavailable(.unavailable, start: start, durationHours: duration, now: now)
        }
        let window = RouteWeatherPlan.hourWindow(start: start, durationHours: duration)

        async let attributionTask = service.attribution
        async let startHourlyTask = service.weather(
            for: CLLocation(latitude: samples[0].point.latitude, longitude: samples[0].point.longitude),
            including: .hourly(startDate: window.start, endDate: window.end)
        )
        async let halfwayHourlyTask = service.weather(
            for: CLLocation(latitude: samples[1].point.latitude, longitude: samples[1].point.longitude),
            including: .hourly(startDate: window.start, endDate: window.end)
        )
        async let finishHourlyTask = service.weather(
            for: CLLocation(latitude: samples[2].point.latitude, longitude: samples[2].point.longitude),
            including: .hourly(startDate: window.start, endDate: window.end)
        )
        async let daylightTask = daylight(at: samples[0].point, start: start)

        let (attribution, startHourly, halfwayHourly, finishHourly) = try await (
            attributionTask, startHourlyTask, halfwayHourlyTask, finishHourlyTask
        )
        let resolvedDaylight = await daylightTask
        try Task.checkCancellation()

        let hourlyBySample = [startHourly, halfwayHourly, finishHourly]
        var forecasts: [Double: [RouteWeather.Conditions]] = [:]
        var points: [RouteWeather.Point] = []
        var updated: [Date] = [], expires: [Date] = []
        for ((fraction, point), hourly) in zip(samples, hourlyBySample) {
            let conditions = hourly.forecast.map(Self.conditions)
            guard let value = RouteWeatherPlan.point(fraction: fraction, location: point, start: start,
                                                     durationHours: duration, conditions: conditions) else {
                return .unavailable(.outsideHorizon, start: start, durationHours: duration, now: now)
            }
            forecasts[fraction] = conditions
            points.append(value)
            updated.append(hourly.metadata.date)
            expires.append(hourly.metadata.expirationDate)
        }
        guard let hours = RouteWeatherPlan.timeline(start: start, durationHours: duration, forecasts: forecasts) else {
            return .unavailable(.outsideHorizon, start: start, durationHours: duration, now: now)
        }
        return RouteWeather(
            state: .available,
            plannedStartAt: start,
            durationHours: duration,
            checkedAt: now,
            windowEnd: start.addingTimeInterval(duration * 3600),
            source: RouteWeather.Source(
                serviceName: attribution.serviceName,
                legalPageURL: attribution.legalPageURL,
                markLightURL: attribution.combinedMarkLightURL,
                markDarkURL: attribution.combinedMarkDarkURL
            ),
            hours: hours,
            points: points,
            daylight: resolvedDaylight,
            updatedAt: updated.min(),
            expiresAt: expires.min()
        )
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
