import Foundation

/// Facts the route detail derives from measured route data only. Nothing here
/// estimates scenery or conditions; a value is omitted when the data can't back it.
enum RouteDetailInsights {
    // MARK: Elevation

    struct ElevationLandmarks: Equatable, Sendable {
        /// Highest point, measured on the routed path.
        let summitMeters: Double
        let summitKilometers: Double
        /// Start of the steepest sustained climb (about one kilometre), if it is a real climb.
        let steepestClimbStartKilometers: Double?
    }

    /// Landmarks need elevations on the path itself; the downsampled chart profile
    /// has no distance axis, so it is never used to place a kilometre label.
    static func elevationLandmarks(path: [GeoPoint], minimumClimbMeters: Double = 40) -> ElevationLandmarks? {
        var measured: [(vertex: Int, distance: Double, elevation: Double)] = []
        var distance = 0.0
        for (index, point) in path.enumerated() {
            guard (-90...90).contains(point.latitude), (-180...180).contains(point.longitude) else { return nil }
            if index > 0 { distance += distanceMeters(path[index - 1], point) }
            if let elevation = point.elevationMeters, elevation.isFinite {
                measured.append((index, distance, elevation))
            }
        }
        guard measured.count >= 2, distance > 0,
              let summit = measured.max(by: { $0.elevation < $1.elevation }) else { return nil }

        var steepest: (distance: Double, gain: Double)?
        var end = 0
        for start in measured.indices {
            end = max(end, start)
            while end < measured.count - 1, measured[end].distance - measured[start].distance < 1_000 { end += 1 }
            guard measured[end].distance - measured[start].distance >= 500 else { break }
            // A gap in height data cannot establish a sustained climb.
            guard measured[end].vertex - measured[start].vertex == end - start else { continue }
            let gain = measured[end].elevation - measured[start].elevation
            if gain > (steepest?.gain ?? 0) { steepest = (measured[start].distance, gain) }
        }
        let climbStart = steepest.flatMap { $0.gain >= minimumClimbMeters ? $0.distance / 1_000 : nil }
        return ElevationLandmarks(summitMeters: summit.elevation, summitKilometers: summit.distance / 1_000,
                                  steepestClimbStartKilometers: climbStart)
    }

    // MARK: Stops along the route

    struct TrailStop: Identifiable, Equatable, Sendable {
        let id: String
        /// The map's stop number. Waypoint-only routes have no numbered map stops.
        let number: Int?
        let name: String
        let category: String?
        let alongRouteKilometers: Double?
        /// Only stops with a valid, sourced coordinate can open a focused map.
        let opensMap: Bool
    }

    /// Researched stops keep the backend's visit order and their map numbers.
    /// Routes without them fall back to their named waypoints.
    static func trailStops(on route: TrailRoute) -> [TrailStop] {
        let mapStopIDs = Set(RouteMapStop.stops(on: route).map(\.id))
        let researched = route.dynamicResearchStops.enumerated().compactMap { index, stop -> TrailStop? in
            guard stop.access?.state != .excluded else { return nil }
            let opensMap = mapStopIDs.contains(stop.id)
            return TrailStop(id: stop.id, number: index + 1, name: stop.name, category: stop.category,
                             alongRouteKilometers: opensMap ? alongRouteKilometers(of: stop.routeCoordinate, on: route.path) : nil,
                             opensMap: opensMap)
        }
        if !researched.isEmpty { return researched }
        return route.waypoints
            .filter { $0.kind != .start && $0.kind != .finish }
            .sorted { $0.distanceKilometers < $1.distanceKilometers }
            .map { waypoint in
                TrailStop(id: waypoint.id.uuidString, number: nil, name: waypoint.name, category: waypoint.kind.rawValue,
                          alongRouteKilometers: waypoint.distanceKilometers.isFinite && waypoint.distanceKilometers >= 0
                            ? waypoint.distanceKilometers : nil,
                          opensMap: false)
            }
    }

    /// Distance along the path to the closest path vertex, or nil when the stop
    /// lies too far from the line for a kilometre mark to be meaningful.
    static func alongRouteKilometers(of coordinate: DynamicResearchCoordinate, on path: [GeoPoint],
                                     maximumOffsetMeters: Double = 300) -> Double? {
        guard coordinate.isValid, path.count >= 2 else { return nil }
        let target = GeoPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
        var along = 0.0
        var best: (offset: Double, along: Double)?
        for index in path.indices {
            if index > 0 { along += distanceMeters(path[index - 1], path[index]) }
            let offset = distanceMeters(path[index], target)
            if offset < (best?.offset ?? .infinity) { best = (offset, along) }
        }
        guard let best, best.offset <= maximumOffsetMeters, best.along.isFinite else { return nil }
        return best.along / 1_000
    }

    // MARK: Daylight

    struct Daylight: Equatable, Sendable {
        let sunset: Date
        /// End of civil twilight: after this, it is dark enough to need a light.
        let dark: Date
    }

    /// NOAA solar position for the given local calendar day. Nil during polar day or night.
    static func daylight(on date: Date, latitude: Double, longitude: Double, timeZone: TimeZone) -> Daylight? {
        guard latitude.isFinite, longitude.isFinite, abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = calendar.startOfDay(for: date)
        guard let localNoon = calendar.date(byAdding: .hour, value: 12, to: day) else { return nil }
        guard let sunset = solarEvent(zenith: 90.833, approximateNoon: localNoon, latitude: latitude, longitude: longitude),
              let dark = solarEvent(zenith: 96, approximateNoon: localNoon, latitude: latitude, longitude: longitude)
        else { return nil }
        return Daylight(sunset: sunset, dark: dark)
    }

    private static func solarEvent(zenith: Double, approximateNoon: Date,
                                   latitude: Double, longitude: Double) -> Date? {
        let rad = Double.pi / 180
        let julianDay = approximateNoon.timeIntervalSince1970 / 86_400 + 2_440_587.5
        let century = (julianDay - 2_451_545) / 36_525
        let meanLongitude = (280.46646 + century * (36_000.76983 + century * 0.0003032)).truncatingRemainder(dividingBy: 360)
        let meanAnomaly = 357.52911 + century * (35_999.05029 - 0.0001537 * century)
        let eccentricity = 0.016708634 - century * (0.000042037 + 0.0000001267 * century)
        let center = sin(meanAnomaly * rad) * (1.914602 - century * (0.004817 + 0.000014 * century))
            + sin(2 * meanAnomaly * rad) * (0.019993 - 0.000101 * century)
            + sin(3 * meanAnomaly * rad) * 0.000289
        let apparentLongitude = meanLongitude + center - 0.00569 - 0.00478 * sin((125.04 - 1934.136 * century) * rad)
        let obliquity = 23 + (26 + (21.448 - century * (46.815 + century * (0.00059 - century * 0.001813))) / 60) / 60
            + 0.00256 * cos((125.04 - 1934.136 * century) * rad)
        let declination = asin(sin(obliquity * rad) * sin(apparentLongitude * rad))
        let y = pow(tan(obliquity * rad / 2), 2)
        let equationOfTime = 4 / rad * (y * sin(2 * meanLongitude * rad)
            - 2 * eccentricity * sin(meanAnomaly * rad)
            + 4 * eccentricity * y * sin(meanAnomaly * rad) * cos(2 * meanLongitude * rad)
            - 0.5 * y * y * sin(4 * meanLongitude * rad)
            - 1.25 * eccentricity * eccentricity * sin(2 * meanAnomaly * rad))
        let cosHourAngle = (cos(zenith * rad) - sin(latitude * rad) * sin(declination))
            / (cos(latitude * rad) * cos(declination))
        guard (-1...1).contains(cosHourAngle) else { return nil }
        let hourAngle = acos(cosHourAngle) / rad
        // Select the solar day containing local noon. Near the date line,
        // local noon and Greenwich noon can fall on different UTC dates.
        let secondsPerDay = 86_400.0
        let longitudeOffset = longitude * 240
        let solarDay = floor((approximateNoon.timeIntervalSince1970 + longitudeOffset) / secondsPerDay)
        let solarMidnight = Date(timeIntervalSince1970: solarDay * secondsPerDay - longitudeOffset)
        return solarMidnight.addingTimeInterval((720 - equationOfTime + 4 * hourAngle) * 60)
    }

    // MARK: Weather tone

    enum WeatherTone: Equatable, Sendable { case fair, wet, stormy }

    /// The tile's colour follows the forecast; the text always states the values.
    static func weatherTone(maximumPrecipitationMmPerHour: Double, maximumWindKmh: Double) -> WeatherTone {
        if maximumWindKmh >= 50 { return .stormy }
        if maximumPrecipitationMmPerHour >= 0.3 { return .wet }
        return .fair
    }

    // MARK: Geometry

    static func distanceMeters(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let rad = Double.pi / 180
        let x = pow(sin((b.latitude - a.latitude) * rad / 2), 2)
            + cos(a.latitude * rad) * cos(b.latitude * rad) * pow(sin((b.longitude - a.longitude) * rad / 2), 2)
        return 6_371_000 * 2 * atan2(sqrt(max(0, x)), sqrt(max(0, 1 - x)))
    }
}
