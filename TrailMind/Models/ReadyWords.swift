import Foundation

/// Times, amounts and Buddy's lines on the screen before the start. Forecasts are always named as such.
nonisolated struct ReadyWords {
    let language: AppLanguage
    var calendar = Calendar.current
    var now = Date.now
    var uses24Hours = [.zeroToTwentyThree, .oneToTwentyFour].contains(Locale.current.hourCycle)

    /// Why there is no forecast for this start, if there is none.
    enum Forecast: Equatable { case off, loading, ready, tooFar, failed }

    var german: Bool { language == .german }
    private var locale: Locale { Locale(identifier: german ? "de_DE" : "en_US") }
    func text(_ english: String, _ german: String) -> String { self.german ? german : english }

    // MARK: Times

    /// "10:00" or "2:49 PM".
    func time(_ date: Date) -> String {
        let hour = calendar.component(.hour, from: date), minute = calendar.component(.minute, from: date)
        let minutes = String(format: "%02d", minute)
        return uses24Hours ? "\(hour):\(minutes)" : "\((hour + 11) % 12 + 1):\(minutes) \(hour < 12 ? "AM" : "PM")"
    }

    /// "13 Uhr", "1 PM", or the exact time between two hours.
    func hour(_ date: Date) -> String {
        guard calendar.component(.minute, from: date) == 0 else { return time(date) + (german && uses24Hours ? " Uhr" : "") }
        let hour = calendar.component(.hour, from: date)
        if uses24Hours { return german ? "\(hour) Uhr" : "\(hour):00" }
        return "\((hour + 11) % 12 + 1) \(hour < 12 ? "AM" : "PM")"
    }

    func span(_ start: Date, _ end: Date) -> String { time(start) + text(" to ", " bis ") + time(end) }

    /// "Heute", "Morgen" or "Samstag, 8. Mai".
    func day(_ date: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return text("Today", "Heute") }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) { return text("Tomorrow", "Morgen") }
        return formatted(date, german ? "EEEE, d. MMMM" : "EEEE, MMMM d")
    }

    /// "Mo, 4." or "Mon 4", for a narrow chip.
    func shortDay(_ date: Date) -> String { formatted(date, german ? "EEEEEE, d." : "EEE d") }

    private func formatted(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    // MARK: Amounts

    func number(_ value: Double, digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
    }

    func litres(_ value: Double) -> String {
        number(value) + (value == 1 ? text(" litre", " Liter") : text(" litres", " Liter"))
    }

    /// "knapp 5 Stunden", "gut 3 Stunden", "rund 4,5 Stunden". An estimate should not read like a measurement.
    func roughly(hours: Double) -> String {
        guard hours.isFinite, hours > 0 else { return text("the tour", "die Tour") }
        if hours < 0.9 { return text("about ", "rund ") + "\(max(10, Int((hours * 6).rounded()) * 10)) " + text("minutes", "Minuten") }
        let whole = hours.rounded(), rest = hours - whole
        func count(_ value: Double) -> String { number(value) + (value == 1 ? text(" hour", " Stunde") : text(" hours", " Stunden")) }
        if abs(rest) < 0.09 { return count(whole) }
        if abs(rest) > 0.4 { return text("about ", "rund ") + count((hours * 2).rounded() / 2) }
        return (rest < 0 ? text("just under ", "knapp ") : text("a good ", "gut ")) + count(whole)
    }

    func temperatures(_ low: Int, _ high: Int) -> String {
        low == high ? "\(low) °C" : text("\(low) to \(high) °C", "\(low) bis \(high) °C")
    }

    // MARK: The tour in this weather

    /// The few words beside the time.
    func status(_ conditions: TourConditions) -> String? {
        switch conditions.sky {
        case let .wet(from, until, kind):
            let name = precipitation(kind)
            if from > conditions.start { return name + text(" from ", " ab ") + hour(from) }
            return until.map { name + text(" until ", " bis ") + hour($0) } ?? name
        case .showers: return text("Showers possible", "Schauer möglich")
        case .dry: return text("Dry", "Trocken")
        case nil:
            guard let dark = conditions.dark else { return nil }
            return conditions.arrivesInTheDark ? text("Dark from ", "Dunkel ab ") + time(dark) : text("Light until ", "Hell bis ") + time(dark)
        }
    }

    func precipitation(_ kind: RouteWeather.PrecipitationKind) -> String {
        switch kind {
        case .snow: text("Snow", "Schnee")
        case .mixed: text("Sleet", "Schneeregen")
        case .rain, .none: text("Rain", "Regen")
        }
    }

    /// The numbers behind it: "8 bis 14 °C, Böen 34 km/h".
    func facts(_ conditions: TourConditions) -> String? {
        guard let low = conditions.lowC, let high = conditions.highC else { return nil }
        var parts = [temperatures(low, high)]
        if let gust = conditions.gustKmh { parts.append(text("gusts \(gust) km/h", "Böen \(gust) km/h")) }
        if case let .showers(chance) = conditions.sky { parts.append(text("rain \(chance) %", "Regen \(chance) %")) }
        return parts.joined(separator: ", ")
    }

    /// Buddy's advice. The most important thing comes first, and there is only one.
    /// One of several days ends somewhere new, so nobody is back from it.
    func line(isPacked: Bool, conditions: TourConditions?, forecast: Forecast, isOneOfSeveral: Bool = false) -> String {
        if isPacked { return text("All packed. Off we go!", "Alles drin. Los geht’s!") }
        guard let conditions else { return text("When shall we go?", "Wann wollen wir los?") }
        if conditions.arrivesInTheDark { return text("We’ll arrive in the dark. Bring a headlamp!", "Wir kommen im Dunkeln an. Stirnlampe mit!") }
        if case let .wet(from, _, kind) = conditions.sky {
            if kind == .snow { return text("Snow is forecast. Let’s wrap up warm!", "Es soll schneien. Zieh dich warm an!") }
            return from > conditions.start
                ? text("Rain is forecast from \(hour(from)). Bring a rain jacket!", "Ab \(hour(from)) soll es regnen. Regenjacke mit!")
                : text("Rain is forecast. Put on a rain jacket!", "Es soll regnen. Regenjacke an!")
        }
        if let low = conditions.lowC, conditions.buddyWeather == .cold {
            return text("Only \(low) °C. Bring a hat!", "Nur \(low) Grad. Mütze mit!")
        }
        if let high = conditions.highC, conditions.buddyWeather == .hot {
            return text("Up to \(high) °C. Bring plenty of water!", "Bis zu \(high) Grad. Nimm viel Wasser mit!")
        }
        if case .showers = conditions.sky { return text("A shower is possible. Pack a jacket!", "Ein Schauer ist möglich. Jacke einpacken!") }
        if conditions.sky == .dry {
            return conditions.rainAfterwards
                ? isOneOfSeveral ? text("The forecast has us there before the rain!", "Laut Vorhersage sind wir vor dem Regen da!")
                    : text("The forecast has us back before the rain!", "Laut Vorhersage sind wir vor dem Regen zurück!")
                : text("The forecast says it stays dry!", "Laut Vorhersage bleibt es trocken!")
        }
        switch forecast {
        case .loading: return text("Let me check the weather …", "Ich schaue nach dem Wetter …")
        case .tooFar: return text("No forecast yet. We can pack already!", "Noch keine Vorhersage. Packen geht schon!")
        case .failed: return text("No weather right now. Let’s pack anyway!", "Das Wetter lädt gerade nicht. Packen geht trotzdem!")
        case .off, .ready:
            return conditions.dark == nil ? text("What shall we bring?", "Was nehmen wir mit?")
                : isOneOfSeveral ? text("We’ll be there before dark!", "Wir sind vor der Dunkelheit da!")
                : text("We’ll be back before dark!", "Wir sind vor der Dunkelheit zurück!")
        }
    }
}
