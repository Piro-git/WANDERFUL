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

    static func duration(hours: Double, locale: Locale) -> String {
        let totalMinutes = max(0, Int((hours * 60).rounded()))
        if totalMinutes >= 60 && totalMinutes.isMultiple(of: 60) {
            return String(format: text("%d h", locale: locale), locale: locale, totalMinutes / 60)
        }
        return minutes(totalMinutes, locale: locale)
    }

    static func temperatureRange(_ minC: Int, _ maxC: Int, locale: Locale) -> String {
        minC == maxC
            ? String(format: "%d\u{00A0}°C", locale: locale, minC)
            : String(format: "%d–%d\u{00A0}°C", locale: locale, minC, maxC)
    }

    static func filledSymbol(_ symbolName: String) -> String {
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

    /// Sky gradient calibrated so pure white foreground text stays at or above 5:1 contrast.
    static func skyColors(for tone: RouteWeatherOutlook.SkyTone) -> [Color] {
        switch tone {
        case .fair:
            [Color(red: 0.11, green: 0.33, blue: 0.56), Color(red: 0.15, green: 0.40, blue: 0.64), Color(red: 0.19, green: 0.45, blue: 0.68)]
        case .cloudy:
            [Color(red: 0.22, green: 0.33, blue: 0.45), Color(red: 0.28, green: 0.40, blue: 0.52), Color(red: 0.33, green: 0.45, blue: 0.57)]
        case .wet:
            [Color(red: 0.17, green: 0.26, blue: 0.36), Color(red: 0.23, green: 0.33, blue: 0.44), Color(red: 0.29, green: 0.40, blue: 0.50)]
        case .stormy:
            [Color(red: 0.12, green: 0.16, blue: 0.22), Color(red: 0.17, green: 0.21, blue: 0.28), Color(red: 0.22, green: 0.27, blue: 0.35)]
        case .cold:
            [Color(red: 0.14, green: 0.29, blue: 0.43), Color(red: 0.19, green: 0.38, blue: 0.53), Color(red: 0.24, green: 0.45, blue: 0.60)]
        }
    }
}

/// One planned start shared by the weather card and local reports on the route detail.
struct RouteTripStartPicker: View {
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(TrailTheme.self) private var theme
    @Binding var start: Date?
    let now: Date
    var durationHours: Double? = nil
    @State private var choosingTime = false
    @State private var draft = Date.now

    private var canShiftEarlier: Bool {
        guard let start else { return false }
        return start.addingTimeInterval(-3600) >= now.addingTimeInterval(-1800)
    }

    private var canShiftLater: Bool {
        guard let start else { return false }
        let tripHours = durationHours ?? 0
        let shiftedEnd = start.addingTimeInterval((tripHours + 1) * 3600)
        return shiftedEnd <= now.addingTimeInterval(RouteWeatherPlan.forecastHorizon)
    }

    var body: some View {
        if let start, start >= now.addingTimeInterval(-3600) {
            VStack(alignment: .leading, spacing: 10) {
                let picker = DatePicker(
                    text("Start"),
                    selection: Binding(get: { start }, set: { self.start = $0 }),
                    in: min(start, now)...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("route.tripStart.date")
                if dynamicTypeSize.isAccessibilitySize {
                    // The native date can fill the row. Keep the visual title together
                    // and let the picker retain its own accessibility label.
                    Text(text("Start"))
                        .font(.subheadline.weight(.semibold))
                        .accessibilityHidden(true)
                    picker.labelsHidden()
                } else {
                    picker
                }

                if let durationHours, durationHours > 0 {
                    let finish = start.addingTimeInterval(durationHours * 3600)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            shiftControls(start)
                            Spacer(minLength: 4)
                            finishLabel(finish)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            shiftControls(start)
                            finishLabel(finish)
                        }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text(text(start == nil ? "When do you want to start?" : "Your planned start has passed. When do you want to go?"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(theme.ink)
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

    private func shiftControls(_ start: Date) -> some View {
        HStack(spacing: 8) {
            shiftButton(title: text("−1 h"), enabled: canShiftEarlier,
                        accessibilityID: "route.tripStart.earlier") {
                self.start = start.addingTimeInterval(-3600)
            }
            .accessibilityLabel(text("Start one hour earlier"))
            shiftButton(title: text("+1 h"), enabled: canShiftLater,
                        accessibilityID: "route.tripStart.later") {
                self.start = start.addingTimeInterval(3600)
            }
            .accessibilityLabel(text("Start one hour later"))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func finishLabel(_ finish: Date) -> some View {
        Label(
            String(format: text("Finish ~%@"), RouteWeatherCopy.time(finish, locale: locale)),
            systemImage: "flag.checkered"
        )
        .font(.caption.weight(.semibold))
        .foregroundStyle(theme.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("route.tripStart.finish")
    }

    private func shiftButton(title: String, enabled: Bool, accessibilityID: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(enabled ? theme.ink : theme.inkSecondary.opacity(0.45))
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(theme.field, in: Capsule())
                .overlay { Capsule().stroke(theme.ink.opacity(enabled ? 0.14 : 0.06), lineWidth: 1) }
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier(accessibilityID)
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
                .background(theme.field, in: Capsule())
                .overlay { Capsule().stroke(theme.ink.opacity(0.14), lineWidth: 1) }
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
    /// Without a plate of its own, on a page that already is a plain surface.
    var isBare = false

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
            .padding(.horizontal, isBare ? 4 : 12)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background { if !isBare { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.background) } }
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                startPickerCard(at: context.date)
                if let start, start >= context.date.addingTimeInterval(-3600) {
                    if let forecast, forecast.matchesTrip(start: start, durationHours: route.durationHours),
                       forecast.displaySource(at: context.date) != nil,
                       let outlook = forecast.outlook {
                        summary(forecast, outlook: outlook)
                    } else {
                        statusCard(at: context.date)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: FetchKey(start: start, durationHours: route.durationHours, refreshes: refreshes)) { await load() }
    }

    private struct FetchKey: Equatable {
        let start: Date?
        let durationHours: Double
        let refreshes: Int
    }

    private func startPickerCard(at now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "cloud.sun.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(theme.forest, Color(red: 0.92, green: 0.62, blue: 0.14))
                    .font(.headline)
                    .accessibilityHidden(true)
                Text(text("Weather for your trip"))
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(theme.ink)
            }
            RouteTripStartPicker(start: $start, now: now, durationHours: route.durationHours)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wanderfulCard()
    }

    /// Loads automatically once a start is chosen; a short pause lets the date picker settle.
    private func load() async {
        guard let start else { loading = false; onForecast(nil); return }
        if let forecast, forecast.matchesTrip(start: start, durationHours: route.durationHours),
           forecast.displaySource(at: .now) != nil {
            loading = false; onForecast(forecast); return
        }
        loading = true; failed = false; onForecast(nil)
        do {
            try await Task.sleep(for: .milliseconds(600))
            let value = try await client.forecast(route: route, start: start)
            try Task.checkCancellation()
            guard value.state != .available ||
                    (value.source != nil && value.matchesTrip(start: start, durationHours: route.durationHours)) else {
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
    private func statusCard(at now: Date) -> some View {
        let message: String? = if loading { text("Checking the forecast for three points along the route…") }
            else if failed { text("Weather could not be loaded. Check your connection and try again; your route is unchanged.") }
            else if let forecast, forecast.matchesTrip(start: start, durationHours: route.durationHours) {
                switch forecast.state {
                case .available: text("This forecast is out of date.")
                case .outsideHorizon: text("This start is outside the available forecast. Forecasts reach about ten days ahead; check again closer to departure.")
                case .durationUnsupported: text("Weather previews cover routes up to 24 hours. Check each day separately for a longer trip.")
                case .unavailable: text("Weather is currently unavailable for this route. Please try again later and consult a local forecast.")
                }
            } else { nil }
        if let message {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    if loading {
                        ProgressView()
                            .padding(.top, 2)
                    } else {
                        Image(systemName: failed ? "wifi.slash" : "calendar.badge.exclamationmark")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(failed ? theme.warning : theme.inkSecondary)
                            .accessibilityHidden(true)
                    }
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("route.weather.status")
                if !loading && (failed || forecast?.state == .available || forecast?.state == .unavailable) {
                    Button { refreshes += 1; forecast = nil } label: {
                        Label(text(failed ? "Try again" : "Refresh weather"), systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.forest)
                    .accessibilityIdentifier("route.weather.check")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .wanderfulCard()
        }
    }

    private func summary(_ value: RouteWeather, outlook: RouteWeatherOutlook) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            heroBanner(value, outlook: outlook)
            metricsGrid(outlook)
            if let note = value.daylightNote, let tripStart = value.plannedStartAt, let end = value.windowEnd {
                daylightCard(note, daylight: value.daylight, start: tripStart, end: end)
            }
            hourlyCard(value)
            stagesCard(value)
            if let source = value.source {
                RouteWeatherAttribution(source: source)
            }
        }
    }

    // MARK: 1. Atmospheric Sky Hero

    private func heroBanner(_ value: RouteWeather, outlook: RouteWeatherOutlook) -> some View {
        let colors = RouteWeatherCopy.skyColors(for: outlook.skyTone)
        return VStack(alignment: .leading, spacing: 12) {
            if let tripStart = value.plannedStartAt, let end = value.windowEnd {
                HStack(spacing: 8) {
                    Text(tripWindowHeader(start: tripStart, end: end))
                        .font(.caption.weight(.heavy))
                        .tracking(0.5)
                        .textCase(.uppercase)
                        .opacity(0.92)
                    Spacer(minLength: 4)
                    Text(RouteWeatherCopy.duration(hours: value.durationHours, locale: locale))
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.18), in: Capsule())
                }
            }

            HStack(alignment: .center, spacing: 14) {
                Image(systemName: outlook.filledSymbolName)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 46))
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
                    .frame(minWidth: 54)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(RouteWeatherCopy.temperatureRange(outlook.temperatureMinC, outlook.temperatureMaxC, locale: locale))
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text(headline(outlook, start: value.hours.first?.conditions.date))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            let badges = heroBadges(outlook)
            if !badges.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(badges, id: \.title) { badge in
                            Label(badge.title, systemImage: badge.symbol)
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.white.opacity(badge.emphasized ? 0.24 : 0.16), in: Capsule())
                        }
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .wanderfulSticker(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), cornerRadius: 22, lift: 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route.weather.summary")
    }

    private struct HeroBadge {
        let title: String
        let symbol: String
        let emphasized: Bool
    }

    private func heroBadges(_ outlook: RouteWeatherOutlook) -> [HeroBadge] {
        var result: [HeroBadge] = []
        if let appMin = outlook.apparentMinC, let appMax = outlook.apparentMaxC {
            result.append(.init(
                title: String(format: text("Feels like %@"),
                              RouteWeatherCopy.temperatureRange(appMin, appMax, locale: locale)),
                symbol: "thermometer.medium",
                emphasized: false
            ))
        }
        switch outlook.wind {
        case .moderate: break
        case let .gusty(gust):
            result.append(.init(title: String(format: text("gusts up to %d km/h"), locale: locale, gust),
                                symbol: "wind", emphasized: true))
        case let .strongGusts(gust):
            result.append(.init(title: String(format: text("strong gusts up to %d km/h"), locale: locale, gust),
                                symbol: "wind", emphasized: true))
        }
        if outlook.hasHighUV {
            result.append(.init(title: String(format: text("UV index up to %d"), locale: locale, outlook.maxUVIndex),
                                symbol: "sun.max.fill", emphasized: true))
        }
        return result
    }

    // MARK: 2. Four Outdoor Metric Tiles

    private func metricsGrid(_ outlook: RouteWeatherOutlook) -> some View {
        let tempTile = OutdoorMetricTile(
            icon: "thermometer.medium",
            tint: outlook.temperatureMinC <= 2 ? Color(red: 0.17, green: 0.45, blue: 0.72) : theme.forest,
            label: text("Temperature"),
            value: RouteWeatherCopy.temperatureRange(outlook.temperatureMinC, outlook.temperatureMaxC, locale: locale),
            detail: outlook.apparentMinC.flatMap { minC in
                outlook.apparentMaxC.map { maxC in
                    String(format: text("Feels like %@"), RouteWeatherCopy.temperatureRange(minC, maxC, locale: locale))
                }
            } ?? text("Along your route")
        )

        let precipActive: Bool = switch outlook.precipitation {
        case .dry: false
        case .possible, .likely: true
        }
        let precipIcon: String = switch outlook.precipitation {
        case .likely(_, _, .snow): "snowflake"
        default: "drop.fill"
        }
        let precipValue: String = switch outlook.precipitation {
        case .dry: text("Dry")
        case let .possible(chance), let .likely(_, chance, _):
            String(format: text("Up to %d %%"), locale: locale, chance)
        }
        let precipDetail: String = if outlook.maxPrecipitationMmPerHour >= 0.1 {
            String(format: text("Up to %@ mm/h"),
                   outlook.maxPrecipitationMmPerHour.formatted(.number.precision(.fractionLength(1)).locale(locale)))
        } else if outlook.maxPrecipitationChancePercent >= 10 {
            String(format: text("Max %d %% chance"), locale: locale, outlook.maxPrecipitationChancePercent)
        } else {
            text("Under 10 % chance")
        }
        let precipTile = OutdoorMetricTile(
            icon: precipIcon,
            tint: precipActive ? Color(red: 0.14, green: 0.45, blue: 0.78) : theme.forest,
            label: text("Precipitation"),
            value: precipValue,
            detail: precipDetail,
            highlighted: precipActive
        )

        let windHighlighted = outlook.wind != .moderate
        let windTile = OutdoorMetricTile(
            icon: "wind",
            tint: windHighlighted ? theme.warning : theme.forest,
            label: text("Wind"),
            value: String(format: text("%d km/h"), locale: locale, outlook.maxWindKmh),
            detail: String(format: text("Gusts up to %d km/h"), locale: locale, outlook.maxGustKmh),
            highlighted: windHighlighted
        )

        let uvTile = OutdoorMetricTile(
            icon: "sun.max.fill",
            tint: outlook.hasHighUV ? theme.warning : theme.forest,
            label: text("UV index"),
            value: String(format: text("UV %d"), locale: locale, outlook.maxUVIndex),
            detail: uvScaleLabel(outlook.maxUVIndex),
            highlighted: outlook.hasHighUV
        )

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) { tempTile; precipTile; windTile; uvTile }
            } else {
                VStack(spacing: 10) {
                    HStack(spacing: 10) { tempTile; precipTile }.fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) { windTile; uvTile }.fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: 3. Visual Daylight Timeline

    private func daylightCard(_ note: RouteDaylightNote, daylight: RouteWeather.Daylight?, start: Date, end: Date) -> some View {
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

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(note.needsAttention ? theme.warning : theme.forest)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(text("Daylight window"))
                        .font(.caption.weight(.heavy))
                        .textCase(.uppercase)
                        .tracking(0.5)
                        .foregroundStyle(note.needsAttention ? theme.warning : theme.inkSecondary)
                    Text(message)
                        .font(.subheadline.weight(note.needsAttention ? .semibold : .medium))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let sunrise = daylight?.sunrise, let sunset = daylight?.sunset, sunset > sunrise {
                DaylightTimelineBar(
                    sunrise: sunrise,
                    sunset: sunset,
                    tripStart: start,
                    tripEnd: end,
                    needsAttention: note.needsAttention
                )
                HStack(spacing: 8) {
                    Label(RouteWeatherCopy.time(sunrise, locale: locale), systemImage: "sunrise.fill")
                        .foregroundStyle(theme.inkSecondary)
                    Spacer(minLength: 4)
                    Text(String(format: text("Trip %@–%@"),
                                RouteWeatherCopy.time(start, locale: locale),
                                RouteWeatherCopy.time(end, locale: locale)))
                        .fontWeight(.semibold)
                        .foregroundStyle(note.needsAttention ? theme.warning : theme.forest)
                    Spacer(minLength: 4)
                    Label(RouteWeatherCopy.time(sunset, locale: locale), systemImage: "sunset.fill")
                        .foregroundStyle(theme.inkSecondary)
                }
                .font(.caption.monospacedDigit())
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wanderfulCard()
        .overlay {
            if note.needsAttention {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(theme.warning.opacity(0.45), lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route.weather.daylight")
    }

    // MARK: 4. Visual Hourly Route Strip

    private func hourlyCard(_ value: RouteWeather) -> some View {
        let temps = value.hours.map(\.conditions.temperatureC)
        let minTemp = temps.min() ?? 0
        let maxTemp = temps.max() ?? minTemp

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(text("Hour by hour along the route"))
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(theme.ink)
                Spacer(minLength: 8)
                Text(text("Rain · Wind"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(theme.inkSecondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(value.hours.enumerated()), id: \.element.id) { index, hour in
                        let marker = index == 0 || value.hours[index - 1].pointFraction != hour.pointFraction
                            ? place(hour.pointFraction) : nil
                        hourCell(hour, marker: marker, minTemp: minTemp, maxTemp: maxTemp)
                    }
                }
                .padding(.vertical, 2)
            }
            .accessibilityIdentifier("route.weather.hourly")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wanderfulCard()
    }

    private func hourCell(_ hour: RouteWeather.TripHour, marker: String?, minTemp: Double, maxTemp: Double) -> some View {
        let value = hour.conditions
        let chance = Int((value.precipitationChance * 10).rounded()) * 10
        let span = max(maxTemp - minTemp, 0)
        let relative = span >= 0.5 ? (value.temperatureC - minTemp) / span : 0.5
        let isWet = value.precipitationChance >= RouteWeatherOutlook.possibleChance
        let isGusty = max(value.gustKmh, value.windKmh) >= RouteWeatherOutlook.gustyKmh

        return VStack(spacing: 7) {
            if let marker {
                Text(marker)
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(theme.brandFill, in: Capsule())
                    .lineLimit(1)
            } else {
                Text(" ")
                    .font(.caption2.weight(.heavy))
                    .padding(.vertical, 3)
            }

            Text(RouteWeatherCopy.time(value.date, locale: locale))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(theme.inkSecondary)

            weatherSymbolBadge(value.symbolName, size: 32, iconFont: .body)

            // Relative vertical temperature bar so warming/cooling along the route is visible at a glance.
            VStack(spacing: 3) {
                Text(String(format: "%d°", locale: locale, Int(value.temperatureC.rounded())))
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(theme.ink)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(theme.ink.opacity(0.08))
                        .frame(width: 6, height: 22)
                    Circle()
                        .fill(theme.forest)
                        .frame(width: 8, height: 8)
                        .offset(y: -CGFloat(relative) * 14)
                }
                .frame(height: 22)
            }

            // Rain probability bar + percentage.
            VStack(spacing: 3) {
                Capsule()
                    .fill(theme.ink.opacity(0.08))
                    .frame(width: 44, height: 5)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(isWet ? Color(red: 0.16, green: 0.52, blue: 0.88) : Color(red: 0.45, green: 0.68, blue: 0.88))
                            .frame(width: 44 * CGFloat(min(max(value.precipitationChance, 0), 1)))
                    }
                Text(chance >= 10 ? String(format: text("%d %%"), locale: locale, chance) : "–")
                    .font(.caption2.weight(isWet ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(isWet ? Color(red: 0.14, green: 0.46, blue: 0.80) : theme.inkSecondary)
            }

            // Wind speed.
            HStack(spacing: 2) {
                Image(systemName: "wind")
                    .font(.system(size: 9, weight: .bold))
                Text("\(Int(value.windKmh.rounded()))")
                    .font(.caption2.weight(isGusty ? .bold : .medium))
                    .monospacedDigit()
            }
            .foregroundStyle(isGusty ? theme.warning : theme.inkSecondary)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(minWidth: 68)
        .background(theme.field, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            if isWet {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(red: 0.16, green: 0.52, blue: 0.88).opacity(0.35), lineWidth: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [RouteWeatherCopy.time(value.date, locale: locale), marker, conditions(value)]
                .compactMap { $0 }.joined(separator: ", ")
        )
    }

    // MARK: 5. Route Stages Timeline & Transparency Notes

    private func stagesCard(_ value: RouteWeather) -> some View {
        DisclosureGroup(isExpanded: $details) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(value.points.enumerated()), id: \.element.id) { index, point in
                        routeStageRow(point, isLast: index == value.points.count - 1)
                    }
                }
                .padding(.top, 8)

                Divider()

                VStack(alignment: .leading, spacing: 5) {
                    Text(text("Times follow the mapped moving time without breaks, so they are estimates. Three points cannot describe every trail section. Forecasts can change, especially in mountains; check official warnings before setting off."))
                    Text(String(format: text("Times shown in %@ (device time zone)."), TimeZone.current.identifier))
                    if let updated = value.updatedAt {
                        Text(String(format: text("Data updated %@"), formatted(updated)))
                    }
                }
                .font(.caption)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                    .foregroundStyle(theme.forest)
                    .accessibilityHidden(true)
                Text(text("Along the route"))
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(theme.ink)
            }
            .frame(minHeight: 44, alignment: .leading)
        }
        .tint(theme.forest)
        .accessibilityIdentifier("route.weather.details")
        .wanderfulCard()
    }

    private func routeStageRow(_ point: RouteWeather.Point, isLast: Bool) -> some View {
        let km = (route.distanceKilometers * point.fraction).formatted(.number.precision(.fractionLength(1)).locale(locale))
        let chance = Int((point.conditions.precipitationChance * 10).rounded()) * 10
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(theme.forest)
                    .frame(width: 12, height: 12)
                    .overlay { Circle().stroke(theme.surface, lineWidth: 2) }
                    .padding(.top, 4)
                if !isLast {
                    Rectangle()
                        .fill(theme.forest.opacity(0.28))
                        .frame(width: 2)
                        .frame(minHeight: 42)
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(String(format: text("%@ · around %@"), place(point.fraction),
                                RouteWeatherCopy.time(point.arrivalAt, locale: locale)))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.ink)
                    Spacer(minLength: 4)
                    Text(String(format: text("km %@"), km))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.inkSecondary)
                }

                HStack(spacing: 8) {
                    weatherSymbolBadge(point.conditions.symbolName, size: 26, iconFont: .caption)
                    Text(stageSummary(point.conditions, chancePercent: chance))
                        .font(.caption)
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, isLast ? 4 : 14)
        }
        .accessibilityElement(children: .combine)
    }

    private func stageSummary(_ value: RouteWeather.Conditions, chancePercent: Int) -> String {
        var parts = [String(format: "%d\u{00A0}°C", locale: locale, Int(value.temperatureC.rounded()))]
        if let apparent = value.apparentTemperatureC, Int(apparent.rounded()) != Int(value.temperatureC.rounded()) {
            parts.append(String(format: text("feels %d °C"), locale: locale, Int(apparent.rounded())))
        }
        parts.append(String(format: text("precip %d %%"), locale: locale, chancePercent))
        parts.append(String(format: text("wind %d / gusts %d km/h"), locale: locale,
                            Int(value.windKmh.rounded()), Int(max(value.gustKmh, value.windKmh).rounded())))
        return parts.joined(separator: " · ")
    }

    /// Sky-tinted disc behind multicolor SF Symbols so white clouds stay crisp in Light Mode.
    private func weatherSymbolBadge(_ symbolName: String, size: CGFloat, iconFont: Font) -> some View {
        let backdrop = colorScheme == .dark
            ? Color(red: 0.18, green: 0.27, blue: 0.36)
            : Color(red: 0.30, green: 0.48, blue: 0.66)
        return Image(systemName: RouteWeatherCopy.filledSymbol(symbolName))
            .symbolRenderingMode(.multicolor)
            .font(iconFont)
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            .frame(width: size, height: size)
            .background(backdrop, in: Circle())
            .accessibilityHidden(true)
    }

    // MARK: Formatting helpers

    private func tripWindowHeader(start: Date, end: Date) -> String {
        let day = start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
        return "\(day) · \(RouteWeatherCopy.time(start, locale: locale))–\(RouteWeatherCopy.time(end, locale: locale))"
    }

    private func uvScaleLabel(_ uv: Int) -> String {
        switch uv {
        case ..<3: text("Low")
        case 3..<6: text("Moderate")
        case 6..<8: text("High")
        default: text("Very high")
        }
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

// MARK: Supporting Visual Components

private struct OutdoorMetricTile: View {
    @Environment(TrailTheme.self) private var theme
    let icon: String
    let tint: Color
    let label: String
    let value: String
    let detail: String
    var highlighted: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.inkSecondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(highlighted ? tint : theme.ink)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
            Text(detail)
                .font(.caption)
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(highlighted ? tint.opacity(0.4) : theme.separator, lineWidth: highlighted ? 1.5 : 1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Visual timeline placing the planned trip window against sunrise and sunset.
private struct DaylightTimelineBar: View {
    @Environment(TrailTheme.self) private var theme
    let sunrise: Date
    let sunset: Date
    let tripStart: Date
    let tripEnd: Date
    let needsAttention: Bool

    var body: some View {
        let paddingSeconds: TimeInterval = 5400 // 1.5 h of night context on each side
        let windowStart = min(sunrise, tripStart).addingTimeInterval(-paddingSeconds)
        let windowEnd = max(sunset, tripEnd).addingTimeInterval(paddingSeconds)
        let total = max(windowEnd.timeIntervalSince(windowStart), 1)

        func ratio(_ date: Date) -> CGFloat {
            CGFloat(min(max(date.timeIntervalSince(windowStart) / total, 0), 1))
        }

        let risePos = ratio(sunrise)
        let setPos = ratio(sunset)
        let startPos = ratio(tripStart)
        let endPos = max(ratio(tripEnd), startPos + 0.04)

        return GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack(alignment: .leading) {
                // Night base
                Capsule()
                    .fill(Color(red: 0.14, green: 0.18, blue: 0.30))

                // Daylight sky band between sunrise and sunset
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(LinearGradient(
                        colors: [
                            Color(red: 0.96, green: 0.72, blue: 0.38),
                            Color(red: 0.48, green: 0.76, blue: 0.94),
                            Color(red: 0.48, green: 0.76, blue: 0.94),
                            Color(red: 0.95, green: 0.56, blue: 0.36)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .frame(width: max(0, (setPos - risePos) * w), height: h)
                    .offset(x: risePos * w)

                // Planned trip window highlight pill
                Capsule()
                    .fill(needsAttention ? theme.warning : WanderfulSticker.forest)
                    .overlay { Capsule().stroke(.white, lineWidth: 2) }
                    .frame(width: max(18, (endPos - startPos) * w), height: h - 6)
                    .offset(x: startPos * w)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            }
            .clipShape(Capsule())
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }
}
