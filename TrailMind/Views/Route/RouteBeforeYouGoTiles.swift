import SwiftUI

/// "Bevor du losgehst": four colour worlds you can tell apart without reading —
/// sky, backpack, caution, evening light. Each tile opens the full tool behind it.
struct RouteBeforeYouGoSection: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute
    let copy: RouteLocalizedCopy
    let showsWeather: Bool
    let forecast: RouteWeather?
    let conditions: RouteLocalConditions?
    let showsConditionsCheck: Bool
    let daylight: RouteDaylightSummary?
    let onWeather: () -> Void
    let onConditions: () -> Void

    private enum Tile: Hashable { case weather, pack, notice, daylight }

    private var notices: [RouteLocalConditions.Notice] { conditions?.notices ?? [] }

    /// Weather and daylight for the packing list. Nil when the forecast feature is off,
    /// so the list never asks for a start time it can't use.
    private func preparationContext(at date: Date) -> PreparationRouteContext? {
        guard showsWeather else { return nil }
        return .make(forecast: forecast, dark: daylight?.daylight.dark, timeZone: daylight?.timeZone,
                     distanceKM: route.distanceKilometers, now: date)
    }

    private var tiles: [Tile] {
        var tiles: [Tile] = []
        if showsWeather { tiles.append(.weather) }
        tiles.append(.pack)
        if !notices.isEmpty { tiles.append(.notice) }
        if daylight != nil { tiles.append(.daylight) }
        if tiles.count.isMultiple(of: 2) == false, let index = tiles.firstIndex(of: .pack) {
            // An odd tile count lets the packing list span the full width at the end.
            tiles.remove(at: index)
            tiles.append(.pack)
        }
        return tiles
    }

    var body: some View {
        // Refresh an open detail screen only when a displayed result expires.
        // The tile, credit and packing list must agree on forecast availability.
        let now = Date.now
        let forecastExpiry = showsWeather ? forecast?.freshUntil : nil
        let reportExpiry = conditions.flatMap { PlanningEvidenceDate.parse($0.expiresAt) }
        let changes = [forecastExpiry, reportExpiry].compactMap { $0 }.filter { $0 > now }.sorted()
        TimelineView(.explicit([now] + changes)) { context in
            grid(at: context.date)
        }
    }

    private func grid(at date: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let tiles = tiles
            let weatherSource = showsWeather ? forecast?.displaySource(at: date) : nil
            if dynamicTypeSize.isAccessibilitySize {
                ForEach(tiles, id: \.self) { current in
                    tile(current, wide: true, at: date)
                    if current == .weather, let weatherSource {
                        RouteWeatherAttribution(source: weatherSource)
                    }
                }
            } else {
                ForEach(Array(stride(from: 0, to: tiles.count, by: 2)), id: \.self) { start in
                    let hasSecond = start + 1 < tiles.count
                    let rowHasWeather = tiles[start] == .weather || (hasSecond && tiles[start + 1] == .weather)
                    if hasSecond {
                        HStack(alignment: .top, spacing: 12) {
                            tile(tiles[start], wide: false, at: date)
                            tile(tiles[start + 1], wide: false, at: date)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        tile(tiles[start], wide: true, at: date)
                    }
                    if rowHasWeather, let weatherSource {
                        RouteWeatherAttribution(source: weatherSource)
                    }
                }
            }
            if notices.isEmpty, showsConditionsCheck {
                noReportsRow(at: date)
            }
        }
    }

    @ViewBuilder
    private func tile(_ tile: Tile, wide: Bool, at date: Date) -> some View {
        switch tile {
        case .weather:
            let source = forecast?.displaySource(at: date)
            RouteWeatherTile(available: source == nil ? nil : forecast, copy: copy, action: onWeather)
        case .pack:
            HikePreparationTile(route: route, title: copy.text("Packing list", "Packliste"), wide: wide,
                                context: preparationContext(at: date))
        case .notice:
            RouteNoticeTile(notices: notices, blocking: !(conditions?.blockingNoticeIds.isEmpty ?? true), copy: copy, action: onConditions)
        case .daylight:
            if let daylight { RouteDaylightTile(summary: daylight, copy: copy) }
        }
    }

    private func noReportsRow(at date: Date) -> some View {
        let report = reportSummary(at: date)
        return Button(action: onConditions) {
            HStack(spacing: 12) {
                Image(systemName: report.symbol)
                    .accessibilityHidden(true)
                    .font(.footnote.weight(.black))
                    .foregroundStyle(WanderfulSticker.forest)
                    .frame(width: 28, height: 28)
                    .background(WanderfulSticker.skyLight, in: Circle())
                    .overlay { Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.title)
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    Text(copy.text("Not a confirmation that paths are open", "Keine Bestätigung, dass Wege offen sind"))
                        .font(.caption.weight(.semibold))
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7)
            }
            .foregroundStyle(.white)
            .padding(14)
            .valleyGroup()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("route.conditions.open")
    }

    private func reportSummary(at date: Date) -> (title: String, symbol: String) {
        guard let conditions else {
            return (copy.text("Check local reports", "Lokale Meldungen prüfen"), "magnifyingglass")
        }
        guard conditions.hasCheckedSources else {
            return (copy.text("Local reports unavailable", "Lokale Meldungen nicht verfügbar"), "questionmark")
        }
        if conditions.needsRefresh(at: date) {
            return (copy.text("Check local reports again", "Lokale Meldungen erneut prüfen"), "arrow.clockwise")
        }
        return (copy.text("No reports found for this route", "Keine Meldungen zur Route gefunden"), "doc.text.magnifyingglass")
    }
}

/// Sunset for the planned (or current) day at the route start.
struct RouteDaylightSummary: Equatable {
    let daylight: RouteDetailInsights.Daylight
    let dayLabel: String
    /// Times are shown in the route's own time zone, never the phone's.
    let timeZone: TimeZone
}

// MARK: Tiles

private struct TileLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.heavy))
            .tracking(0.6)
            .lineLimit(2)
    }
}

private struct RouteWeatherTile: View {
    let available: RouteWeather?
    let copy: RouteLocalizedCopy
    let action: () -> Void

    private var outlook: RouteWeatherOutlook? { available?.outlook }

    private var colors: [Color] {
        guard let outlook else {
            return RouteWeatherCopy.skyColors(for: .fair)
        }
        return RouteWeatherCopy.skyColors(for: outlook.skyTone)
    }

    private var symbol: String {
        outlook?.filledSymbolName ?? "cloud.sun.fill"
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                TileLabel(text: title)
                if let available, let outlook {
                    Text(outlook.temperatureMinC == outlook.temperatureMaxC
                         ? "\(outlook.temperatureMinC)°"
                         : "\(outlook.temperatureMinC)–\(outlook.temperatureMaxC)°")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(detail(available, outlook: outlook))
                        .font(.caption.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Spacer(minLength: 6)
                    Text(copy.text("Check the forecast", "Vorhersage prüfen"))
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(copy.text("for your start time", "für deine Startzeit"))
                        .font(.caption.weight(.bold))
                        .opacity(0.88)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .padding(13)
            .background(alignment: .topTrailing) {
                Image(systemName: symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 32))
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
                    .padding(10)
                    .accessibilityHidden(true)
            }
            .wanderfulSticker(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(copy.text("Opens the route forecast", "Öffnet die Wettervorhersage für die Route"))
        .accessibilityIdentifier("route.weather.tile")
    }

    private var title: String {
        guard let available, let start = available.plannedStartAt else {
            return copy.text("Weather", "Wetter")
        }
        let day = start.formatted(.dateTime.weekday(.abbreviated).locale(copy.language.locale))
        return copy.text("Weather", "Wetter") + " · " + day
    }

    private func detail(_ forecast: RouteWeather, outlook: RouteWeatherOutlook) -> String {
        switch outlook.precipitation {
        case let .likely(from, chance, kind):
            let kindWord: String = switch kind {
            case .snow: copy.text("Snow", "Schnee")
            case .mixed: copy.text("Rain/snow", "Regen/Schnee")
            case .rain, .none: copy.text("Rain", "Regen")
            }
            if let first = forecast.hours.first?.conditions.date, from <= first {
                return "\(kindWord) · \(chance) %"
            }
            return "\(kindWord) " + copy.text("from ", "ab ") + RouteWeatherCopy.time(from, locale: copy.language.locale)
        case let .possible(chance):
            return copy.text("Showers ", "Schauer ") + "\(chance) % · \(outlook.maxWindKmh) km/h"
        case .dry:
            switch outlook.wind {
            case let .strongGusts(gust), let .gusty(gust):
                return copy.text("Dry · gusts ", "Trocken · Böen ") + "\(gust) km/h"
            case .moderate:
                return copy.text("Dry · wind up to ", "Trocken · Wind bis ") + "\(outlook.maxWindKmh) km/h"
            }
        }
    }
}

struct RouteNoticeTile: View {
    let notices: [RouteLocalConditions.Notice]
    let blocking: Bool
    let copy: RouteLocalizedCopy
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                TileLabel(text: blocking ? copy.text("Restriction", "Sperrung") : copy.text("Notice", "Hinweis"))
                    .foregroundStyle(Color(red: 0.48, green: 0.29, blue: 0))
                Text(notices.first?.title ?? "")
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text(notices.count > 1
                     ? copy.text("\(notices.count) reports · details", "\(notices.count) Meldungen · Details")
                     : copy.text("Details", "Details"))
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(Color(red: 0.24, green: 0.16, blue: 0.02))
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .padding(13)
            .background(alignment: .topTrailing) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Color(red: 0.24, green: 0.16, blue: 0.02))
                    .padding(11)
                    .accessibilityHidden(true)
            }
            .wanderfulSticker(LinearGradient(colors: [Color(red: 1, green: 0.9, blue: 0.54), Color(red: 1, green: 0.81, blue: 0.36)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route.conditions.tile")
    }
}

struct RouteDaylightTile: View {
    let summary: RouteDaylightSummary
    let copy: RouteLocalizedCopy

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TileLabel(text: copy.text("Daylight", "Tageslicht") + " · " + summary.dayLabel)
            Text(time(summary.daylight.sunset))
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .shadow(color: Color(red: 0.24, green: 0.12, blue: 0.31).opacity(0.35), radius: 4, y: 1)
            Text(copy.text("Sunset", "Sonnenuntergang"))
                .font(.caption.weight(.bold))
            Text(copy.text("dark from ", "dunkel ab ") + time(summary.daylight.dark))
                .font(.caption.weight(.bold))
                .opacity(0.9)
            Spacer(minLength: 30)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .padding(13)
        .background(alignment: .bottom) { SunsetSilhouette().frame(height: 40) }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .wanderfulSticker(LinearGradient(colors: [
            Color(red: 0.24, green: 0.23, blue: 0.55), Color(red: 0.54, green: 0.30, blue: 0.62),
            Color(red: 0.88, green: 0.41, blue: 0.48), Color(red: 0.97, green: 0.65, blue: 0.35),
            Color(red: 1, green: 0.82, blue: 0.48)
        ], startPoint: .top, endPoint: .bottom))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.text("Daylight", "Tageslicht") + ", " + summary.dayLabel)
        .accessibilityValue(copy.text("Sunset ", "Sonnenuntergang ") + time(summary.daylight.sunset) + ", "
                            + copy.text("dark from ", "dunkel ab ") + time(summary.daylight.dark))
        .accessibilityIdentifier("route.daylight")
    }

    private func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: copy.language.locale)
        style.timeZone = summary.timeZone
        return date.formatted(style)
    }
}

private struct SunsetSilhouette: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                Circle()
                    .fill(Color(red: 1, green: 0.91, blue: 0.64))
                    .frame(width: 26, height: 26)
                    .position(x: w * 0.72, y: h * 0.62)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.72))
                    for (x, y) in [(0.15, 0.48), (0.27, 0.66), (0.44, 0.36), (0.59, 0.6), (0.72, 0.46), (1.0, 0.8)] {
                        path.addLine(to: CGPoint(x: w * x, y: h * y))
                    }
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.addLine(to: CGPoint(x: 0, y: h))
                    path.closeSubpath()
                }
                .fill(Color(red: 0.35, green: 0.18, blue: 0.37).opacity(0.7))
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.86))
                    path.addQuadCurve(to: CGPoint(x: w, y: h * 0.8), control: CGPoint(x: w * 0.5, y: h * 0.62))
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.addLine(to: CGPoint(x: 0, y: h))
                    path.closeSubpath()
                }
                .fill(Color(red: 0.24, green: 0.13, blue: 0.31).opacity(0.85))
            }
        }
        .accessibilityHidden(true)
    }
}
