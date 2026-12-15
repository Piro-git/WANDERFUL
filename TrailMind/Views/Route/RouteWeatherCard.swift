import SwiftUI

/// Strings for the weather card and trip start live in `RouteWeather.xcstrings` and follow the
/// in-app language from the environment locale.
enum RouteWeatherCopy {
    static func text(_ key: String, locale: Locale) -> String {
        let language = locale.language.languageCode?.identifier ?? "en"
        let bundle = Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return bundle.localizedString(forKey: key, value: key, table: "RouteWeather")
    }

    static func time(_ date: Date, locale: Locale) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale))
    }

    static func minutes(_ value: Int, locale: Locale) -> String {
        let value = max(0, value)
        return value < 60
            ? String(format: text("%d min", locale: locale), locale: locale, value)
            : String(format: text("%d h %d min", locale: locale), locale: locale, value / 60, value % 60)
    }
}

/// One planned start shared by the weather card and local reports on the route detail.
struct RouteTripStartPicker: View {
    @Environment(\.locale) private var locale
    @Binding var start: Date?
    let now: Date
    @State private var choosingTime = false
    @State private var draft = Date.now

    var body: some View {
        if let start, start >= now.addingTimeInterval(-3600) {
            DatePicker(
                text("Start"),
                selection: Binding(get: { start }, set: { self.start = $0 }),
                in: min(start, now)...,
                displayedComponents: [.date, .hourAndMinute]
            )
            .font(.subheadline.weight(.medium))
            .accessibilityIdentifier("route.tripStart.date")
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(text(start == nil ? "When do you want to start?" : "Your planned start has passed. When do you want to go?"))
                    .font(.subheadline)
                    .accessibilityIdentifier("route.tripStart.prompt")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(RouteTripStartOptions.options(now: now)) { option in
                            RouteTripStartChip(title: title(option), symbol: symbol(option.kind),
                                               accessibilityID: "route.tripStart.\(option.id)") {
                                self.start = option.date
                            }
                        }
                        RouteTripStartChip(title: text("Other time…"), symbol: "calendar.badge.clock",
                                           accessibilityID: "route.tripStart.other") {
                            draft = RouteTripStartOptions.options(now: now).first?.date ?? now
                            choosingTime = true
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .sheet(isPresented: $choosingTime) { customTime }
        }
    }

    private var customTime: some View {
        NavigationStack {
            ScrollView {
                DatePicker(text("Start"), selection: $draft, in: now..., displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .padding()
                    .accessibilityIdentifier("route.tripStart.custom")
            }
            .navigationTitle(text("Planned start"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text("Cancel")) { choosingTime = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("Done")) { start = draft; choosingTime = false }
                        .accessibilityIdentifier("route.tripStart.done")
                }
            }
        }
        .presentationDetents([.large])
    }

    private func title(_ option: RouteTripStartOptions.Option) -> String {
        let time = RouteWeatherCopy.time(option.date, locale: locale)
        return switch option.kind {
        case .today: String(format: text("Today, %@"), time)
        case .tomorrow: String(format: text("Tomorrow, %@"), time)
        case .weekend: option.date.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(locale))
        }
    }

    private func symbol(_ kind: RouteTripStartOptions.Kind) -> String {
        switch kind {
        case .today: "clock"
        case .tomorrow: "sunrise"
        case .weekend: "calendar"
        }
    }

    private func text(_ key: String) -> String { RouteWeatherCopy.text(key, locale: locale) }
}

/// A start choice in the trip start picker.
private struct RouteTripStartChip: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let symbol: String
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(theme.surface, in: Capsule())
                .overlay { Capsule().stroke(theme.ink.opacity(0.12), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }
}

/// One accessible link for the WeatherKit mark and legal page, including on
/// narrow tiles. Keep the service name when the mark cannot be downloaded.
struct RouteWeatherAttribution: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    let source: RouteWeather.Source

    var body: some View {
        let label = RouteWeatherCopy.text("Other data sources", locale: locale)
        Link(destination: source.legalPageURL) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    mark
                    Text(label).underline().fixedSize()
                }
                VStack(alignment: .leading, spacing: 5) {
                    mark
                    Text(label).underline().fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(.background, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(.rect)
        }
        // Override the packing list's green tint on the system background.
        .tint(Color(uiColor: .label))
        .accessibilityLabel(source.serviceName + ", " + label)
        .accessibilityIdentifier("route.weather.attribution")
    }

    private var mark: some View {
        AsyncImage(url: colorScheme == .dark ? source.markDarkURL : source.markLightURL) { image in
            image.renderingMode(.original).resizable().scaledToFit().frame(height: 15)
        } placeholder: {
            Text(source.serviceName).foregroundStyle(.primary)
        }
    }
}

struct RouteWeatherCard: View {
    @Environment(\.locale) private var locale
    @Environment(TrailTheme.self) private var theme
    let route: TrailRoute
    @Binding var start: Date?
    private let client: any RouteWeatherProviding
    private let onForecast: (RouteWeather?) -> Void
    @State private var forecast: RouteWeather?
    @State private var loading = false
    @State private var failed = false
    @State private var details = false
    @State private var refreshes = 0

    init(route: TrailRoute, start: Binding<Date?>, client: any RouteWeatherProviding = RouteWeatherClient(),
         initialForecast: RouteWeather? = nil, onForecast: @escaping (RouteWeather?) -> Void = { _ in }) {
        self.route = route
        _start = start
        self.client = client
        self.onForecast = onForecast
        _forecast = State(initialValue: initialForecast)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 14) {
                Label(text("Weather for your trip"), systemImage: "cloud.sun")
                    .font(.wanderfulRowTitle)
                RouteTripStartPicker(start: $start, now: context.date)
                if let start, start >= context.date.addingTimeInterval(-3600) {
                    if let forecast, forecast.plannedStartAt == start, forecast.displaySource(at: context.date) != nil,
                       let outlook = forecast.outlook {
                        summary(forecast, outlook: outlook)
                    } else {
                        status(at: context.date)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .wanderfulCard()
        }
        .task(id: FetchKey(start: start, refreshes: refreshes)) { await load() }
    }

    private struct FetchKey: Equatable {
        let start: Date?
        let refreshes: Int
    }

    /// Loads automatically once a start is chosen; a short pause lets the date picker settle.
    private func load() async {
        guard let start else { loading = false; onForecast(nil); return }
        if let forecast, forecast.plannedStartAt == start, forecast.displaySource(at: .now) != nil {
            loading = false; onForecast(forecast); return
        }
        loading = true; failed = false; onForecast(nil)
        do {
            try await Task.sleep(for: .milliseconds(600))
            let value = try await client.forecast(route: route, start: start)
            try Task.checkCancellation()
            guard value.state != .available || value.source != nil else {
                failed = true
                loading = false
                return
            }
            forecast = value; loading = false; onForecast(value)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { failed = true; loading = false }
        }
    }

    @ViewBuilder
    private func status(at now: Date) -> some View {
        let message: String? = if loading { text("Checking the forecast for three points along the route…") }
            else if failed { text("Weather could not be loaded. Check your connection and try again; your route is unchanged.") }
            else if let forecast, forecast.plannedStartAt == start {
                switch forecast.state {
                case .available: text("This forecast is out of date.")
                case .outsideHorizon: text("This start is outside the available forecast. Forecasts reach about ten days ahead; check again closer to departure.")
                case .durationUnsupported: text("Weather previews cover routes up to 24 hours. Check each day separately for a longer trip.")
                case .unavailable: text("Weather is currently unavailable for this route. Please try again later and consult a local forecast.")
                }
            } else { nil }
        if let message {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    if loading { ProgressView() }
                    Text(message).font(.subheadline)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("route.weather.status")
                if !loading && (failed || forecast?.state == .available || forecast?.state == .unavailable) {
                    Button { refreshes += 1; forecast = nil } label: {
                        Text(text(failed ? "Try again" : "Refresh weather")).frame(minHeight: 44)
                    }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("route.weather.check")
                }
            }
        }
    }

    private func summary(_ value: RouteWeather, outlook: RouteWeatherOutlook) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: outlook.symbolName)
                    .symbolRenderingMode(.multicolor)
                    .font(.title)
                    .frame(minWidth: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(headline(outlook, start: value.hours.first?.conditions.date))
                        .font(.wanderfulSection)
                    Text(detailLine(outlook))
                        .font(.subheadline).foregroundStyle(theme.inkSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("route.weather.summary")
            if let note = value.daylightNote, let end = value.windowEnd {
                daylight(note, end: end)
            }
            hourly(value)
            DisclosureGroup(isExpanded: $details) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(value.points) { point in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(format: text("%@ · around %@"), place(point.fraction),
                                        RouteWeatherCopy.time(point.arrivalAt, locale: locale)))
                                .font(.subheadline.weight(.medium))
                            Text(conditions(point.conditions)).font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text(text("Times follow the mapped moving time without breaks, so they are estimates. Three points cannot describe every trail section. Forecasts can change, especially in mountains; check official warnings before setting off."))
                        .font(.caption).foregroundStyle(theme.inkSecondary)
                    Text(String(format: text("Times shown in %@ (device time zone)."), TimeZone.current.identifier))
                        .font(.caption).foregroundStyle(theme.inkSecondary)
                    if let updated = value.updatedAt {
                        Text(String(format: text("Data updated %@"), formatted(updated)))
                            .font(.caption).foregroundStyle(theme.inkSecondary)
                    }
                }
                .padding(.top, 10)
            } label: {
                Text(text("Along the route")).frame(minHeight: 44, alignment: .leading)
            }
            .font(.subheadline)
            .accessibilityIdentifier("route.weather.details")
            if let source = value.source {
                RouteWeatherAttribution(source: source)
            }
        }
    }

    private func daylight(_ note: RouteDaylightNote, end: Date) -> some View {
        let (symbol, message): (String, String) = switch note {
        case let .finishesAfterSunset(sunset, minutes):
            ("sunset.fill", String(format: text("You'd finish about %@ after sunset (%@). Start earlier or pack a headlamp."),
                                   RouteWeatherCopy.minutes(minutes, locale: locale), RouteWeatherCopy.time(sunset, locale: locale)))
        case let .startsBeforeSunrise(sunrise, minutes):
            ("sunrise.fill", String(format: text("You'd start about %@ before sunrise (%@). Pack a headlamp."),
                                    RouteWeatherCopy.minutes(minutes, locale: locale), RouteWeatherCopy.time(sunrise, locale: locale)))
        case let .closeToSunset(sunset, minutes):
            ("sunset.fill", String(format: text("Sunset at %@ – about %@ of daylight left when you finish."),
                                   RouteWeatherCopy.time(sunset, locale: locale), RouteWeatherCopy.minutes(minutes, locale: locale)))
        case let .daylight(sunset):
            ("sunset", String(format: text("Sunset at %@ · planned finish around %@."),
                              RouteWeatherCopy.time(sunset, locale: locale), RouteWeatherCopy.time(end, locale: locale)))
        }
        return Label {
            Text(message).font(.subheadline.weight(note.needsAttention ? .semibold : .regular))
        } icon: {
            Image(systemName: symbol).foregroundStyle(note.needsAttention ? theme.warning : theme.forest)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route.weather.daylight")
    }

    private func hourly(_ value: RouteWeather) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text("Hour by hour along the route")).font(.caption).foregroundStyle(theme.inkSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(value.hours.enumerated()), id: \.element.id) { index, hour in
                        let marker = index == 0 || value.hours[index - 1].pointFraction != hour.pointFraction
                            ? place(hour.pointFraction) : nil
                        hourCell(hour, marker: marker)
                    }
                }
            }
            .accessibilityIdentifier("route.weather.hourly")
        }
    }

    private func hourCell(_ hour: RouteWeather.TripHour, marker: String?) -> some View {
        let value = hour.conditions
        let chance = Int((value.precipitationChance * 10).rounded()) * 10
        return VStack(spacing: 6) {
            Text(RouteWeatherCopy.time(value.date, locale: locale))
                .font(.caption.weight(.medium)).foregroundStyle(theme.inkSecondary)
            Image(systemName: value.symbolName)
                .symbolRenderingMode(.multicolor)
                .font(.title3)
                .frame(minHeight: 28)
            Text(String(format: "%d°", locale: locale, Int(value.temperatureC.rounded())))
                .font(.subheadline.weight(.semibold))
            Text(chance >= 10 ? String(format: text("%d %%"), locale: locale, chance) : " ")
                .font(.caption.weight(value.precipitationChance >= RouteWeatherOutlook.likelyChance ? .semibold : .regular))
                .foregroundStyle(value.precipitationChance >= RouteWeatherOutlook.likelyChance ? AnyShapeStyle(theme.ink) : AnyShapeStyle(theme.inkSecondary))
            Text(marker ?? " ").font(.caption2.weight(.semibold)).foregroundStyle(theme.forest)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(minWidth: 56)
        .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [RouteWeatherCopy.time(value.date, locale: locale), marker, conditions(value)]
                .compactMap { $0 }.joined(separator: ", ")
        )
    }

    private func headline(_ outlook: RouteWeatherOutlook, start: Date?) -> String {
        switch outlook.precipitation {
        case .dry:
            return text("Mostly dry")
        case let .possible(chance):
            return String(format: text("Showers possible (%d %%)"), locale: locale, chance)
        case let .likely(from, chance, kind):
            let key: (atStart: String, later: String) = switch kind {
            case .snow: ("Snow likely from the start (%d %%)", "Snow likely from about %@ (%d %%)")
            case .mixed: ("Rain or snow likely from the start (%d %%)", "Rain or snow likely from about %@ (%d %%)")
            case .rain, .none: ("Rain likely from the start (%d %%)", "Rain likely from about %@ (%d %%)")
            }
            if let start, from <= start {
                return String(format: text(key.atStart), locale: locale, chance)
            }
            return String(format: text(key.later), locale: locale, RouteWeatherCopy.time(from, locale: locale), chance)
        }
    }

    private func detailLine(_ outlook: RouteWeatherOutlook) -> String {
        var parts = [outlook.temperatureMinC == outlook.temperatureMaxC
            ? String(format: "%d\u{00A0}°C", locale: locale, outlook.temperatureMinC)
            : String(format: "%d–%d\u{00A0}°C", locale: locale, outlook.temperatureMinC, outlook.temperatureMaxC)]
        switch outlook.wind {
        case .moderate: break
        case let .gusty(gust): parts.append(String(format: text("gusts up to %d km/h"), locale: locale, gust))
        case let .strongGusts(gust): parts.append(String(format: text("strong gusts up to %d km/h"), locale: locale, gust))
        }
        if outlook.hasHighUV {
            parts.append(String(format: text("UV index up to %d"), locale: locale, outlook.maxUVIndex))
        }
        return parts.joined(separator: " · ")
    }

    private func conditions(_ value: RouteWeather.Conditions) -> String {
        String(format: text("%d °C · precipitation %d %% · wind %d km/h · gusts %d km/h"), locale: locale,
               Int(value.temperatureC.rounded()), Int((value.precipitationChance * 10).rounded()) * 10,
               Int(value.windKmh.rounded()), Int(max(value.gustKmh, value.windKmh).rounded()))
    }

    private func place(_ fraction: Double) -> String {
        text(fraction == 0 ? "Start" : fraction == 1 ? "Finish" : "Halfway")
    }

    private func text(_ key: String) -> String { RouteWeatherCopy.text(key, locale: locale) }

    private func formatted(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(locale))
    }
}
