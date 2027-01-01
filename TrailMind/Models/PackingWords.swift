import Foundation

/// Short names and reasons for the packing list. The saved catalogue keeps its ids and labels;
/// this is only how one tour talks about them.
nonisolated struct PackingWords {
    let words: ReadyWords
    let activity: PreparationActivity
    let distanceKM: Double
    let durationHours: Double
    let climbMeters: Int
    var conditions: TourConditions?
    let waterLitres: Double
    /// The traveller set the amount.
    var ownWater = false
    /// On a tour of several days: which day the conditions belong to, and how long it is.
    var day: Day?

    struct Day: Equatable {
        let number: Int
        let distanceKM: Double
    }

    private func text(_ english: String, _ german: String) -> String { words.text(english, german) }
    /// "Tag 2: Regen ab Kilometer 9"
    private func onDay(_ reason: String) -> String {
        guard let day else { return reason }
        return text("day \(day.number): ", "Tag \(day.number): ") + reason
    }

    func name(_ item: PreparationItem, locale: Locale) -> String {
        switch item.id {
        case "footwear": activity == .trailRunning ? text("Trail shoes", "Trailschuhe") : text("Hiking boots", "Wanderschuhe")
        case "layers":
            switch activity {
            case .hiking: text("Rain jacket and sweater", "Regenjacke und Pulli")
            case .trailRunning: text("Light rain jacket", "Leichte Regenjacke")
            case .biking: text("Rain jacket", "Regenjacke")
            }
        case "sun":
            switch activity {
            case .hiking: text("Hat and sunscreen", "Hut und Sonnencreme")
            case .trailRunning: text("Cap and sunscreen", "Kappe und Sonnencreme")
            case .biking: text("Sunglasses and sunscreen", "Sonnenbrille und Sonnencreme")
            }
        case "water": words.litres(waterLitres) + text(" of water", " Wasser")
        case "treatment": text("Water filter or tablets", "Wasserfilter oder Tabletten")
        case "food": activity == .trailRunning ? text("Gels or bars", "Gels oder Riegel") : text("Snacks", "Snacks")
        case "meal": text("Lunch", "Mittagessen")
        case "navigation": text("Backup map", "Karte als Reserve")
        case "power": text("Phone and power bank", "Handy und Powerbank")
        case "light": activity == .biking ? text("Front and rear lights", "Licht vorn und hinten") : text("Headlamp", "Stirnlampe")
        case "aid": text("First aid", "Erste Hilfe")
        case "shelter": text("Emergency blanket", "Rettungsdecke")
        case "repair": activity == .biking ? text("Spare tube and pump", "Schlauch und Pumpe") : text("Small repair kit", "Kleines Flickzeug")
        case "fire": text("Lighter", "Feuerzeug")
        case "vest": text("Running vest", "Laufrucksack")
        case "helmet": text("Helmet", "Helm")
        case "change": text("Dry clothes", "Trockene Kleidung")
        case "overnightFood": text("Dinner and breakfast", "Abendessen und Frühstück")
        case "tent": text("Tent", "Zelt")
        case "sleep": text("Sleeping bag and mat", "Schlafsack und Matte")
        case "hutKit": text("Hut sleeping bag", "Hüttenschlafsack")
        default: item.localizedLabel(locale: locale)
        }
    }

    /// Why it is on the list for this tour. Measured values first, a plain hint otherwise.
    func reason(_ item: PreparationItem) -> String {
        switch item.id {
        case "footwear": return climbMeters >= 100 ? text("\(climbMeters) m of climbing", "\(climbMeters) m Anstieg") : text("\(words.number(distanceKM)) km to walk", "\(words.number(distanceKM)) km Weg")
        case "layers": return jacketReason
        case "sun":
            if let high = conditions?.highC, conditions?.buddyWeather == .hot { return onDay(text("up to \(high) °C", "bis zu \(high) °C")) }
            return text("even when it is cloudy", "auch wenn es bewölkt ist")
        case "water": return ownWater ? text("your own amount", "deine Menge") : text("estimate for ", "Richtwert für ") + words.roughly(hours: durationHours)
        case "treatment": return text("if you refill on the way", "falls du unterwegs nachfüllst")
        case "food": return text("with some to spare", "mit etwas Reserve")
        case "meal": return text("for ", "für ") + words.roughly(hours: durationHours)
        case "navigation": return text("in case the phone fails", "falls das Handy ausfällt")
        case "power": return text("charged the night before", "am Abend vorher laden")
        case "light":
            guard let conditions, let dark = conditions.dark else { return text("in case it gets late", "falls es später wird") }
            return conditions.arrivesInTheDark
                ? day == nil ? text("back at \(words.time(conditions.end)), dark from \(words.time(dark))", "zurück um \(words.time(conditions.end)), dunkel ab \(words.time(dark))")
                    : onDay(text("there at \(words.time(conditions.end)), dark from \(words.time(dark))", "da um \(words.time(conditions.end)), dunkel ab \(words.time(dark))"))
                : text("in case it gets late, dark from \(words.time(dark))", "falls es später wird, dunkel ab \(words.time(dark))")
        case "aid": return text("with your own medication", "mit deinen Medikamenten")
        case "shelter": return text("keeps you warm in an emergency", "hält im Notfall warm")
        case "repair": return activity == .biking ? text("with tyre levers", "mit Reifenhebern") : text("tape, cord, spare laces", "Tape, Schnur, Schnürsenkel")
        case "fire": return text("for emergencies only", "nur für den Notfall")
        case "vest": return text("for water and small things", "für Wasser und Kleinkram")
        case "helmet": return text("fastened before you ride", "vor dem Losfahren festziehen")
        case "change": return text("for the night, with spare socks", "für die Nacht, mit Ersatzsocken")
        case "overnightFood": return text("and your toiletries", "und dein Waschzeug")
        case "tent": return text("with pegs and guy lines", "mit Heringen und Leinen")
        case "sleep": return text("to suit the night temperature", "passend zur Nachttemperatur")
        case "hutKit": return text("ask the hut about blankets", "frag die Hütte nach Decken")
        default: return item.id.hasPrefix("ai.") ? text("suggested by AI", "Vorschlag der KI") : text("added by you", "von dir")
        }
    }

    private var jacketReason: String {
        guard let conditions else { return text("for breaks and changing weather", "für Pausen und Wetterwechsel") }
        if case let .wet(_, _, kind) = conditions.sky, let kilometer = conditions.rainFromKilometer(distanceKM: day?.distanceKM ?? distanceKM) {
            return onDay(rain(from: kilometer, kind: kind))
        }
        if let low = conditions.lowC, conditions.buddyWeather == .cold { return onDay(text("only \(low) °C", "nur \(low) °C")) }
        if let gust = conditions.gustKmh, Double(gust) >= RouteWeatherOutlook.gustyKmh { return onDay(text("gusts up to \(gust) km/h", "Böen bis \(gust) km/h")) }
        if case .showers = conditions.sky { return onDay(text("a shower is possible", "ein Schauer ist möglich")) }
        return text("for breaks and changing weather", "für Pausen und Wetterwechsel")
    }

    /// "Regen ab Kilometer 9", never beyond the finish.
    func rain(from kilometer: Double, kind: RouteWeather.PrecipitationKind = .rain) -> String {
        let name = words.precipitation(kind)
        guard kilometer.isFinite, kilometer >= 0.5 else { return name + text(" from the start", " schon am Start") }
        return name + text(" from kilometre ", " ab Kilometer ") + "\(max(1, Int(kilometer)))"
    }

    static func picture(_ item: PreparationItem) -> WanderfulItemImage.Item {
        switch item.id {
        case "footwear": .boot
        case "layers": .coat
        case "sun": .sun
        case "water": .bottle
        case "treatment": .water
        case "food", "ai.snackPouch": .food
        case "meal", "overnightFood": .pot
        case "navigation": .map
        case "power": .power
        case "light": .light
        case "aid": .aid
        case "shelter": .foil
        case "repair", "ai.tentRepair": .repair
        case "fire": .fire
        case "vest": .pack
        case "helmet": .helmet
        case "change": .shirt
        case "tent": .tent
        case "sleep", "hutKit": .sleep
        case "ai.spareSocks": .sock
        case "ai.sitMat": .mat
        case "ai.dryBags": .bag
        case "ai.hutEarplugs": .hut
        default: .star
        }
    }
}
