import Foundation

/// Dates, people and times of an outing in plain words.
nonisolated struct OutingWords {
    let language: AppLanguage
    var calendar = Calendar.current
    var today = OutingDay(.now)
    var uses24Hours = [.zeroToTwentyThree, .oneToTwentyFour].contains(Locale.current.hourCycle)

    private var german: Bool { language == .german }
    private var locale: Locale { Locale(identifier: german ? "de_DE" : "en_US") }
    private func text(_ english: String, _ german: String) -> String { self.german ? german : english }

    // MARK: Days

    /// "8. bis 9. Mai", or that the date is still open.
    func dates(of outing: Outing) -> String {
        guard let first = outing.firstDay, let last = outing.lastDay else {
            let open = text("Date still open", "Termin noch offen")
            return outing.dayCount > 1 ? text("\(outing.dayCount) days", "\(outing.dayCount) Tage") + ", " + (german ? open : "date still open") : open
        }
        // The year is only news when the date is far away.
        let isNear = (-60...300).contains(today.days(until: last, calendar: calendar))
        let year = isNear || last.year == today.year ? "" : german ? " \(last.year)" : ", \(last.year)"
        if first == last { return format(first, german ? "EEEE, d. MMMM" : "EEEE, MMMM d") + year }
        if german {
            return format(first, first.month == last.month ? "d." : "d. MMMM") + " bis " + format(last, "d. MMMM") + year
        }
        return format(first, "MMMM d") + " to " + format(last, first.month == last.month ? "d" : "MMMM d") + year
    }

    /// "Samstag", or "Tag 1" while the date is open.
    func dayName(_ index: Int, of outing: Outing) -> String {
        if let day = outing.day(index) { return format(day, "EEEE") }
        return outing.dayCount == 1 ? text("Date open", "Termin offen") : text("Day \(index + 1)", "Tag \(index + 1)")
    }

    /// "Tag 2", with the weekday once the date is set.
    func numberedDay(_ index: Int, of outing: Outing) -> String {
        let number = text("Day \(index + 1)", "Tag \(index + 1)")
        return outing.day(index).map { "\(number), \(format($0, "EEEE"))" } ?? number
    }

    func allDays(of outing: Outing) -> String {
        outing.dayCount == 2 ? text("both days", "beide Tage") : text("all \(outing.dayCount) days", "alle \(outing.dayCount) Tage")
    }

    func date(_ day: OutingDay) -> String { format(day, german ? "EEEE, d. MMMM" : "EEEE, MMMM d") }

    /// "Heute", "Morgen", the weekday this week, or the date.
    func soon(_ outing: Outing) -> String {
        guard let first = outing.firstDay, let last = outing.lastDay else { return text("Date still open", "Termin noch offen") }
        let days = today.days(until: first, calendar: calendar)
        switch days {
        case ..<0 where last >= today: return text("On the way", "Unterwegs")
        case ..<0: return dates(of: outing)
        case 0: return text("Today", "Heute")
        case 1: return text("Tomorrow", "Morgen")
        case 2...6: return format(first, "EEEE")
        default: return format(first, german ? "d. MMMM" : "MMMM d")
        }
    }

    /// Buddy's line about the next outing.
    func countdown(to outing: Outing) -> String {
        guard let first = outing.firstDay else { return text("When shall we go?", "Wann wollen wir los?") }
        let days = today.days(until: first, calendar: calendar)
        switch days {
        case ..<0: return text("Have a good trip!", "Viel Spaß unterwegs!")
        case 0: return text("Today’s the day!", "Heute geht’s los!")
        case 1: return text("Off we go tomorrow!", "Morgen geht’s los!")
        case 2...6: return text("Off we go on \(format(first, "EEEE"))!", "Am \(format(first, "EEEE")) geht’s los!")
        default: return text("\(days) more days!", "Noch \(days) Tage!")
        }
    }

    // MARK: People

    /// "mit Anna und Tim". Nil alone.
    func company(_ outing: Outing) -> String? {
        guard outing.isTogether else { return nil }
        return text("with ", "mit ") + outing.members.map(\.name).formatted(.list(type: .and).locale(locale))
    }

    func subtitle(of outing: Outing) -> String {
        let dates = dates(of: outing)
        guard let company = company(outing) else { return dates }
        return outing.firstDay == nil || outing.dayCount == 1 ? "\(dates), \(company)" : "\(dates) \(company)"
    }

    /// The area, unless the title already says it.
    /// "Tag 1 bis 3" or "Sonntag bis Dienstag" for a tour over several days.
    func dayNames(from index: Int, count: Int, of outing: Outing) -> String {
        guard count > 1 else { return dayName(index, of: outing) }
        guard let first = outing.day(index), let last = outing.day(index + count - 1) else {
            return text("Days \(index + 1) to \(index + count)", "Tag \(index + 1) bis \(index + count)")
        }
        return format(first, "EEEE") + text(" to ", " bis ") + format(last, "EEEE")
    }

    func area(of outing: Outing) -> String? {
        guard let area = outing.area else { return nil }
        return outing.title.localizedStandardContains(area) ? nil : area
    }

    // MARK: A tour

    /// "Samstag, 9:45 am Marktplatz", "Samstag, Start 10:00" or "Sonntag, noch offen".
    func line(for tour: OutingTour, of outing: Outing, days: Int = 1) -> String {
        let day = dayNames(from: tour.day, count: days, of: outing)
        guard tour.isFixed || !outing.isTogether else { return day + ", " + text("still open", "noch offen") }
        let place = tour.meetingPlace.map { joinsPlace($0) ? " " + $0 : ", " + $0 } ?? ""
        if let meeting = tour.meetingMinutes { return "\(day), \(time(meeting))\(place)" }
        if let start = tour.startMinutes { return "\(day), " + text("start ", "Start ") + time(start) + place }
        return day + place
    }

    /// "am Marktplatz" follows the time directly, "Marktplatz" after a comma.
    private func joinsPlace(_ place: String) -> Bool {
        let first = place.split(separator: " ").first.map { $0.lowercased() } ?? ""
        return ["am", "an", "auf", "bei", "beim", "hinter", "im", "in", "neben", "unter", "unterm", "vor", "vorm", "zu", "zuhause",
                "at", "behind", "by", "near", "on", "outside", "under"].contains(first)
    }

    func time(_ minutes: Int) -> String {
        let hour = minutes / 60 % 24, minute = String(format: "%02d", minutes % 60)
        guard !uses24Hours else { return "\(hour):\(minute)" }
        return "\((hour + 11) % 12 + 1):\(minute) \(hour < 12 ? "AM" : "PM")"
    }

    func thing(_ thing: OutingThing) -> String {
        guard let kind = thing.kind else { return thing.label ?? "" }
        return name(of: kind)
    }

    func name(of kind: OutingThing.Kind) -> String {
        switch kind {
        case .aid: text("First aid", "Erste Hilfe")
        case .pot: text("Stove", "Kocher")
        case .power: text("Power bank", "Powerbank")
        case .food: text("Food", "Proviant")
        case .bottle: text("Water", "Wasser")
        case .light: text("Headlamp", "Stirnlampe")
        case .sun: text("Sunscreen", "Sonnencreme")
        case .map: text("Map", "Karte")
        case .tent: text("Tent", "Zelt")
        }
    }

    // MARK: Sending

    /// The plan as a message. It leaves the phone only when the person sends it.
    func message(for outing: Outing, tour: (UUID) -> (name: String, facts: String)?) -> String {
        var lines = [outing.title, dates(of: outing)]
        for day in 0..<outing.dayCount {
            for item in outing.tours(on: day) {
                guard let route = tour(item.id) else { continue }
                lines += ["", line(for: item, of: outing), route.name, route.facts]
            }
        }
        let things = outing.things.compactMap { thing -> String? in
            guard let bringer = thing.bringer else { return nil }
            let name = bringer == outing.ownID ? text("me", "ich") : outing.members.first { $0.id == bringer }?.name
            return name.map { "\(self.thing(thing)): \($0)" }
        }
        if outing.isTogether, !things.isEmpty { lines += ["", text("Who brings what", "Wer bringt was mit")] + things }
        return lines.joined(separator: "\n")
    }

    private func format(_ day: OutingDay, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return day.date(minutes: 720, calendar: calendar).map(formatter.string) ?? ""
    }
}
