import SwiftUI

/// The last stop before a tour: when to go, what the weather does then, and what goes into the pack.
struct ReadyView: View {
    let route: TrailRoute
    @Binding var start: Date?
    /// The days the tour may take place, when its outing has more than this one.
    let days: ClosedRange<Date>?
    private let showsWeather: Bool
    private let offersExtras: Bool
    private let client: any RouteWeatherProviding
    private let onForecast: (RouteWeather?) -> Void

    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(BuddyLookStore.self) private var buddy: BuddyLookStore?
    @Environment(\.routeGuidanceDependencies) private var guidanceDependencies
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @State private var list: PackingList
    @State private var weather = ReadyWeather()
    @State private var attempt = 0
    /// The start while the tour is being moved on the bar.
    @State private var draft: Date?
    @State private var cheer = 0
    @State private var sheet: Sheet?
    @State private var guides = false

    private enum Sheet: String, Identifiable { case date, weather; var id: String { rawValue } }

    init(route: TrailRoute, start: Binding<Date?>, days: ClosedRange<Date>? = nil,
         showsWeather: Bool = TrailMindBackendConfiguration.routeWeatherEnabled(),
         offersExtras: Bool = TrailMindBackendConfiguration.researchGuidedPlanningEnabled(),
         client: any RouteWeatherProviding = RouteWeatherClient(), onForecast: @escaping (RouteWeather?) -> Void = { _ in }) {
        self.route = route
        _start = start
        self.days = days
        self.showsWeather = showsWeather
        self.offersExtras = offersExtras
        self.client = client
        self.onForecast = onForecast
        _list = State(initialValue: PackingList(input: route.preparationInput))
    }

    private var words: ReadyWords { ReadyWords(language: languageController.language) }
    private func text(_ english: String, _ german: String) -> String { words.text(english, german) }

    /// Several days or a very long tour: one bar, one forecast and one arrival would say nothing about it.
    private var isSpread: Bool {
        (route.hikingDayCount ?? 1) > 1 || route.days.count > 1 || !TourTrackScale.fits(durationHours: route.durationHours)
    }

    /// The start being looked at. A start that has passed no longer counts.
    private var shownStart: Date? { (draft ?? start).flatMap { $0 >= Date.now.addingTimeInterval(-3_600) ? $0 : nil } }

    private var dark: Date? {
        guard !isSpread, let shownStart, let first = route.path.first else { return nil }
        return RouteDetailInsights.daylight(on: shownStart, latitude: first.latitude, longitude: first.longitude, timeZone: .current)?.dark
    }

    private var conditions: TourConditions? {
        shownStart.map { TourConditions(start: $0, durationHours: route.durationHours, weather: isSpread ? nil : weather.day, dark: dark) }
    }

    private var forecast: ReadyWords.Forecast {
        guard showsWeather, !isSpread else { return .off }
        return switch weather.phase {
        case .idle: .off
        case .loading: .loading
        case .ready: .ready
        case .unavailable(.outsideHorizon): .tooFar
        case .unavailable, .failed: .failed
        }
    }

    private var request: ReadyWeather.Request? {
        guard showsWeather, !isSpread, let start, start >= Date.now.addingTimeInterval(-3_600) else { return nil }
        return .init(route: route.id, day: OutingDay(start), attempt: attempt)
    }

    var body: some View {
        GeometryReader { viewport in
            page(conditions: conditions, viewport: viewport)
        }
        .background { theme.panel.ignoresSafeArea() }
        .safeAreaInset(edge: .bottom, spacing: 0) { mainAction }
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { sheet = .date } label: {
                    Text(shownStart.map(words.day) ?? text("Choose a day", "Tag wählen"))
                        .font(.system(.callout, design: .rounded, weight: .semibold))
                        .foregroundStyle(theme.ink)
                        .padding(.horizontal, 6)
                        .frame(minHeight: 30)
                }
                .buttonStyle(.glass)
                .accessibilityHint(text("Choose day and time", "Tag und Uhrzeit wählen"))
                .accessibilityIdentifier("ready.date")
            }
        }
        .onChange(of: appModel.packingInput(for: route), initial: true) { _, input in list.load(input) }
        .onChange(of: list.isComplete) { _, isComplete in if isComplete { cheer += 1 } }
        .onChange(of: conditions?.buddyWeather) { old, new in if old != nil, new != nil { cheer += 1 } }
        .task(id: request) { await weather.follow(route: route, start: request == nil ? nil : start, client: client) }
        .onChange(of: settledForecast?.checkedAt) { _, _ in onForecast(settledForecast) }
        .onChange(of: start) { _, _ in onForecast(settledForecast) }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .date: ReadyDateSheet(words: words, start: shownStart, days: days, isSpread: isSpread) { start = $0 }
            case .weather: weatherDetails
            }
        }
        .fullScreenCover(isPresented: $guides) { RouteGuidanceView(route: route, dependencies: guidanceDependencies) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ready.page")
    }

    /// The forecast of the settled start, for the tiles on the route page.
    private var settledForecast: RouteWeather? {
        guard draft == nil, let start, let day = weather.day else { return nil }
        let forecast = day.weather(start: start, durationHours: route.durationHours)
        return forecast.state == .available ? forecast : nil
    }

    // MARK: Page

    private func page(conditions: TourConditions?, viewport: GeometryProxy) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let isPacked = list.isComplete
        let clothes = conditions?.buddyWeather ?? .fair
        return ScrollView {
            VStack(spacing: 0) {
                ReadyHero(line: words.line(isPacked: isPacked, conditions: conditions, forecast: forecast),
                          landscape: landscape(conditions), snows: snows(conditions),
                          look: (buddy?.look ?? .classic).dressed(for: clothes), pose: isPacked ? .jump : .wave, cheer: cheer,
                          buddyHeight: isLarge ? 120 : min(222, max(132, viewport.size.height * 0.275)),
                          top: viewport.safeAreaInsets.top + 12, overlap: 36)
                VStack(alignment: .leading, spacing: 0) {
                    ReadyTime(conditions: conditions, words: words, isSpread: isSpread, dayCount: max(route.hikingDayCount ?? 1, route.days.count))
                    if let conditions, !isSpread, let start, let track = TourTrackSource(start: start, route: route) {
                        TourTrack(scale: track.scale, start: conditions.start,
                                  wet: weather.day?.wetHours(start: conditions.start, durationHours: route.durationHours).map(\.date) ?? [],
                                  dark: dark, look: (buddy?.look ?? .classic).dressed(for: clothes),
                                  label: text("Start time", "Startzeit"),
                                  value: [words.span(conditions.start, conditions.end), words.status(conditions)].compactMap(\.self).joined(separator: ", "),
                                  onMove: { draft = $0 }, onSettle: { self.start = $0; draft = nil })
                            .padding(.top, 14)
                    }
                    if conditions == nil {
                        RouteTripStartPicker(start: $start, now: .now, durationHours: route.durationHours).padding(.top, 4)
                    }
                    if forecast != .off { weatherRow(conditions) }
                    ReadyPacking(list: list, words: packingWords(conditions), essentials: essentials(conditions),
                                 suggestsOvernight: (route.hikingDayCount ?? 1) > 1 || route.days.count > 1,
                                 offersExtras: offersExtras && route.activity == .hiking && route.isVerifiedRoutedResult)
                        .padding(.top, 20)
                    ReadyChecks(list: list, words: words, conditions: conditions, forecastCheckedAt: settledForecast?.checkedAt).padding(.top, 26)
                    ReadyFinePrint(words: words, explainsLocation: RouteGuidanceEligibility(route: route).isEligible).padding(.top, 22)
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, minHeight: viewport.size.height * 0.5, alignment: .topLeading)
                .background(theme.panel, in: UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous))
                .padding(.top, -36)
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .clearsHeroEdge()
        .ignoresSafeArea(.container, edges: .top)
    }

    private func landscape(_ conditions: TourConditions?) -> Landscape {
        guard let conditions else { return .morning }
        if case .wet = conditions.sky { return .rain }
        // An evening tour walks into the evening light.
        if let dark = conditions.dark, conditions.end > dark.addingTimeInterval(-5_400) { return .gold }
        return .morning
    }

    private func snows(_ conditions: TourConditions?) -> Bool {
        if case .wet(_, _, .snow) = conditions?.sky { true } else { false }
    }

    // MARK: Weather

    @ViewBuilder
    private func weatherRow(_ conditions: TourConditions?) -> some View {
        switch weather.phase {
        case .idle: EmptyView()
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text(text("Checking the weather", "Wetter wird geladen")).font(.subheadline).foregroundStyle(theme.inkSecondary)
            }
            .frame(minHeight: 44)
            .padding(.top, 6)
        case let .ready(day):
            if let conditions, let facts = words.facts(conditions) {
                VStack(alignment: .leading, spacing: 0) {
                    Button { sheet = .weather } label: {
                        HStack(spacing: 10) {
                            Image(systemName: symbol(day, conditions)).symbolRenderingMode(.multicolor).font(.title3).accessibilityHidden(true)
                            Text(facts).font(.subheadline.weight(.semibold)).foregroundStyle(theme.ink).multilineTextAlignment(.leading)
                                .contentTransition(.numericText())
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(theme.inkSecondary)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 46)
                        .background(theme.inset, in: .rect(cornerRadius: 20, style: .continuous))
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressableStyle(scale: 0.985))
                    .accessibilityHint(text("Opens the forecast hour by hour", "Öffnet die Vorhersage Stunde für Stunde"))
                    .accessibilityIdentifier("ready.weather")
                    RouteWeatherAttribution(source: day.source, isBare: true)
                }
                .padding(.top, 12)
                .padding(.bottom, -14)
            }
        case .unavailable(.outsideHorizon):
            Text(text("Forecasts reach about ten days ahead.", "Vorhersagen reichen etwa zehn Tage voraus."))
                .font(.subheadline).foregroundStyle(theme.inkSecondary).frame(minHeight: 44).padding(.top, 6)
        case .unavailable, .failed:
            Button { attempt += 1 } label: { Label(text("Load the weather again", "Wetter neu laden"), systemImage: "arrow.clockwise") }
                .buttonStyle(OutingPillStyle())
                .padding(.top, 8)
                .accessibilityIdentifier("ready.weather.retry")
        }
    }

    private func symbol(_ day: RouteDayWeather, _ conditions: TourConditions) -> String {
        day.weather(start: conditions.start, durationHours: route.durationHours).outlook?.filledSymbolName ?? "cloud.sun.fill"
    }

    private var weatherDetails: some View {
        NavigationStack {
            ScrollView {
                RouteWeatherCard(route: route, start: $start, client: client, initialForecast: settledForecast).padding(TrailSpacing.page)
            }
            .background(theme.field.ignoresSafeArea())
            .navigationTitle(text("Weather", "Wetter"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(text("Done", "Fertig")) { sheet = nil } } }
        }
        .environment(\.dynamicTypeSize, dynamicTypeSize)
    }

    // MARK: Packing

    private func waterLitres(_ conditions: TourConditions?) -> Double {
        list.state.waterLitres ?? PreparationHighlight.estimatedWaterLitres(durationHours: route.durationHours, ascentMeters: Double(route.elevationGainMeters),
                                                                            maximumC: conditions?.highC.map(Double.init))
    }

    private func packingWords(_ conditions: TourConditions?) -> PackingWords {
        PackingWords(words: words, activity: list.input.preparationActivity ?? .hiking, distanceKM: route.distanceKilometers,
                     durationHours: route.durationHours, climbMeters: route.elevationGainMeters, conditions: conditions,
                     waterLitres: waterLitres(conditions), ownWater: list.state.waterLitres != nil)
    }

    /// Darkness, weather, heat and water come first; shoes or helmet belong to every tour.
    private func essentials(_ conditions: TourConditions?) -> [String] {
        let day = isSpread ? nil : weather.day
        var context = PreparationRouteContext.make(forecast: conditions.flatMap { day?.weather(start: $0.start, durationHours: route.durationHours) },
                                                   dark: nil, timeZone: nil, distanceKM: route.distanceKilometers)
        context.plannedStart = conditions?.start
        context.dark = conditions?.dark
        let highlights = PreparationHighlight.highlights(context: context, input: route.preparationInput, available: Set(list.active.map(\.id)),
                                                         waterLitres: waterLitres(conditions))
        return highlights.map(\.itemID) + [list.input.preparationActivity == .biking ? "helmet" : "footwear"]
    }

    // MARK: Going

    @ViewBuilder private var mainAction: some View {
        let isBlocked = route.localConditions?.blockingNoticeIds.isEmpty == false
        VStack(spacing: 8) {
            if isBlocked {
                Text(text("A closure is reported on this route. Check the local reports first.", "Für diese Route ist eine Sperrung gemeldet. Prüf zuerst die lokalen Meldungen."))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(theme.changeText).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if RouteGuidanceEligibility(route: route).isEligible {
                Button(text("Start route", "Route starten")) { guides = true }
                    .buttonStyle(.sun)
                    .disabled(isBlocked)
                    .accessibilityHint(RouteDetailPage.guidanceLocationNotice)
                    .accessibilityIdentifier("ready.start")
            } else {
                Button(text("Done", "Fertig")) { dismiss() }.buttonStyle(.sun).accessibilityIdentifier("ready.done")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .background {
            LinearGradient(colors: [theme.panel.opacity(0), theme.panel], startPoint: .top, endPoint: .init(x: 0.5, y: 0.3)).ignoresSafeArea()
        }
    }
}

/// The bar keeps the scale of the settled start while the tour is moved.
private struct TourTrackSource {
    let scale: TourTrackScale
    init?(start: Date, route: TrailRoute) {
        guard start >= Date.now.addingTimeInterval(-3_600) else { return nil }
        scale = TourTrackScale(start: start, durationHours: route.durationHours)
    }
}

/// "10:00 bis 14:49" and the few words that matter about it.
private struct ReadyTime: View {
    let conditions: TourConditions?
    let words: ReadyWords
    let isSpread: Bool
    let dayCount: Int
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        if let conditions {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    time(conditions)
                    Spacer(minLength: 0)
                    status(conditions)
                }
                VStack(alignment: .leading, spacing: 4) {
                    time(conditions)
                    status(conditions)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("ready.time")
        }
    }

    private func time(_ conditions: TourConditions) -> some View {
        Text(isSpread ? words.text("Start ", "Start ") + words.time(conditions.start) : words.span(conditions.start, conditions.end))
            .font(.system(.title, design: .rounded, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(theme.ink)
            .contentTransition(.numericText())
            .animation(.snappy(duration: 0.2), value: conditions.start)
    }

    @ViewBuilder private func status(_ conditions: TourConditions) -> some View {
        if isSpread {
            if dayCount > 1 { Text(words.text("\(dayCount) days", "\(dayCount) Tage")).font(.subheadline.weight(.semibold)).foregroundStyle(theme.inkSecondary) }
        } else if let status = words.status(conditions) {
            Text(status).font(.subheadline.weight(.semibold)).foregroundStyle(color(conditions)).contentTransition(.opacity)
        }
    }

    private func color(_ conditions: TourConditions) -> Color {
        switch conditions.sky {
        case .wet, .showers: theme.rainText
        case .dry: theme.meadowText
        case nil: conditions.arrivesInTheDark ? theme.changeText : theme.inkSecondary
        }
    }
}

/// Day and time with the system's own picker.
private struct ReadyDateSheet: View {
    let words: ReadyWords
    let days: ClosedRange<Date>?
    let isSpread: Bool
    let onChoose: (Date) -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date

    init(words: ReadyWords, start: Date?, days: ClosedRange<Date>?, isSpread: Bool, onChoose: @escaping (Date) -> Void) {
        self.words = words
        self.days = days
        self.isSpread = isSpread
        self.onChoose = onChoose
        _date = State(initialValue: start ?? RouteTripStartOptions.options(now: .now).first { $0.kind == .tomorrow }?.date ?? .now)
    }

    private var range: ClosedRange<Date> {
        let now = Date.now, far = now.addingTimeInterval(3 * 365 * 86_400)
        guard let days else { return min(now, date)...far }
        return min(max(days.lowerBound, now), days.upperBound)...days.upperBound
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    DatePicker(words.text("Day", "Tag"), selection: $date, in: range, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .accessibilityIdentifier("ready.date.day")
                    ControlRow(title: words.text("Start", "Start"), minHeight: 48) {
                        DatePicker(words.text("Start", "Start"), selection: $date, in: range, displayedComponents: .hourAndMinute)
                            .accessibilityIdentifier("ready.date.time")
                    }
                    .font(.body.weight(.semibold))
                }
                .padding(.horizontal, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(theme.panel.ignoresSafeArea())
            .navigationTitle(words.text("When shall we go?", "Wann geht’s los?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { onChoose(date); dismiss() }.accessibilityIdentifier("ready.date.done")
                }
            }
        }
        .tint(theme.meadowText)
        .environment(\.locale, words.language.locale)
        .roomyDetents([.height(560), .large])
    }
}
