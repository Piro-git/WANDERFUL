import Foundation

/// What the route detail already knows about this trip: the planned start, when it
/// gets dark that day and the forecast along the route. Every field is optional;
/// the packing list never guesses a value that is missing.
nonisolated struct PreparationRouteContext: Equatable {
    nonisolated struct Weather: Equatable {
        let minimumC: Double
        let maximumC: Double
        let maximumWindKmh: Double
        let maximumPrecipitationMmPerHour: Double
        /// Distance along the route where rain first appears in the forecast.
        let rainFromKm: Double?
        let checkedAt: Date?
    }

    var plannedStart: Date?
    var dark: Date?
    var timeZone: TimeZone = .current
    var weather: Weather?
    var weatherSource: RouteWeather.Source?

    static let rainMmPerHour = 0.3
    static let coldC = 5.0
    static let windKmh = 30.0
    static let heatC = 25.0

    func arrival(durationHours: Double) -> Date? {
        plannedStart.map { $0.addingTimeInterval(durationHours * 3_600) }
    }

    /// Builds the context from a fresh, available forecast only. An expired or
    /// unavailable forecast contributes nothing.
    static func make(forecast: RouteWeather?, dark: Date?, timeZone: TimeZone?,
                     distanceKM: Double, now: Date = .now) -> PreparationRouteContext {
        var context = PreparationRouteContext()
        if let timeZone { context.timeZone = timeZone }
        guard let forecast, let source = forecast.displaySource(at: now),
              let start = forecast.plannedStartAt else { return context }
        context.weatherSource = source
        context.plannedStart = start
        context.dark = dark
        // Each hour is taken at the sampled point the mapped pace reaches in that hour.
        let hours = forecast.hours.sorted { $0.conditions.date < $1.conditions.date }
        let conditions = hours.map(\.conditions)
        let rain = conditions.first(where: \.isWet)
        let duration = max(forecast.durationHours, 0.01) * 3_600
        context.weather = Weather(
            minimumC: conditions.map(\.temperatureC).min() ?? 0,
            maximumC: conditions.map(\.temperatureC).max() ?? 0,
            maximumWindKmh: conditions.map(\.windKmh).max() ?? 0,
            maximumPrecipitationMmPerHour: conditions.map(\.precipitationMm).max() ?? 0,
            // Where an even pace has taken you when the wet hour begins.
            rainFromKm: rain.map { min(max($0.date.timeIntervalSince(start) / duration, 0), 1) * distanceKM },
            checkedAt: forecast.checkedAt)
        return context
    }
}

/// One of at most three things that make this route different from a generic list.
/// Each names the item it promotes and carries the measured values behind it.
nonisolated enum PreparationHighlight: Equatable, Identifiable {
    case dark(arrival: Date, dark: Date)
    case weather(PreparationRouteContext.Weather)
    case heat(maximumC: Double)
    case water(litres: Double)

    var id: String { itemID + "." + kindKey }
    var kindKey: String {
        switch self {
        case .dark: "dark"
        case .weather: "weather"
        case .heat: "heat"
        case .water: "water"
        }
    }
    var itemID: String {
        switch self {
        case .dark: "light"
        case .weather: "layers"
        case .heat: "sun"
        case .water: "water"
        }
    }

    static let limit = 3

    /// Ordered by consequence: darkness first, then weather, heat and water.
    static func highlights(context: PreparationRouteContext?, input: PreparationInput,
                           available itemIDs: Set<String>, waterLitres: Double) -> [PreparationHighlight] {
        var result: [PreparationHighlight] = []
        if let context {
            if let arrival = context.arrival(durationHours: input.durationHours), let dark = context.dark, arrival > dark {
                result.append(.dark(arrival: arrival, dark: dark))
            }
            if let weather = context.weather {
                if weather.rainFromKm != nil || weather.maximumPrecipitationMmPerHour >= PreparationRouteContext.rainMmPerHour
                    || weather.minimumC < PreparationRouteContext.coldC
                    || weather.maximumWindKmh >= PreparationRouteContext.windKmh {
                    result.append(.weather(weather))
                }
                if weather.maximumC >= PreparationRouteContext.heatC {
                    result.append(.heat(maximumC: weather.maximumC))
                }
            }
        }
        result.append(.water(litres: waterLitres))
        return Array(result.filter { itemIDs.contains($0.itemID) }.prefix(limit))
    }

    /// A planning estimate, never a measured need: about half a litre per hour of
    /// moving, a little more for climbing and more again in heat. Rounded up to
    /// half litres so it reads as an estimate.
    static func estimatedWaterLitres(durationHours: Double, ascentMeters: Double, maximumC: Double?) -> Double {
        guard durationHours.isFinite, durationHours > 0 else { return 0.5 }
        var litres = durationHours * 0.5 + max(0, ascentMeters) / 1_000 * 0.5
        if let maximumC, maximumC >= PreparationRouteContext.heatC { litres *= 1.5 }
        return max(0.5, (litres * 2).rounded(.up) / 2)
    }
}
