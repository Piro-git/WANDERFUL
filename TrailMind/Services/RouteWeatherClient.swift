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
        let points = RouteWeatherPlan.samplePoints(path: route.path)
        guard points.count == RouteWeatherPlan.sampleFractions.count else {
            return .unavailable(.unavailable, start: start, durationHours: duration, now: now)
        }
        let window = RouteWeatherPlan.hourWindow(start: start, durationHours: duration)

        let attribution = try await service.attribution
        var samples: [RouteWeather.Sample] = []
        for (fraction, point) in points {
            try Task.checkCancellation()
            let location = CLLocation(latitude: point.latitude, longitude: point.longitude)
            let hourly = try await service.weather(
                for: location,
                including: .hourly(startDate: window.start, endDate: window.end)
            )
            let hours = hourly.forecast.map { hour in
                RouteWeatherPlan.Hour(
                    date: hour.date,
                    temperatureC: hour.temperature.converted(to: .celsius).value,
                    windKmh: hour.wind.speed.converted(to: .kilometersPerHour).value,
                    precipitationMm: hour.precipitationAmount.converted(to: .millimeters).value
                )
            }
            guard let sample = RouteWeatherPlan.sample(
                fraction: fraction, point: point, hours: hours, window: window,
                updatedAt: hourly.metadata.date, expiresAt: hourly.metadata.expirationDate, retrievedAt: now
            ) else {
                return .unavailable(.outsideHorizon, start: start, durationHours: duration, now: now)
            }
            samples.append(sample)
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
            samples: samples
        )
    }
}
