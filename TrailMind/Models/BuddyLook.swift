import Foundation

/// How a person's Trail Buddy looks. The raw values are the names used by the
/// artwork in `docs/design/mascot`, and they are what gets stored and shared.
nonisolated struct BuddyLook: Codable, Hashable, Sendable {
    var color: BuddyColor
    var headwear: BuddyHeadwear?
    var outfit: BuddyOutfit?
    var companion: BuddyCompanion?

    /// Trail Buddy as everybody knows it from the app icon.
    static let classic = BuddyLook(color: .meadow, headwear: nil, outfit: .neckerchief, companion: .bird)

    init(color: BuddyColor, headwear: BuddyHeadwear? = nil, outfit: BuddyOutfit? = nil, companion: BuddyCompanion? = nil) {
        self.color = color
        self.headwear = headwear
        self.outfit = outfit
        self.companion = companion
    }

    /// Unknown parts from a newer app fall back instead of failing the whole look.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        color = (try? values.decode(BuddyColor.self, forKey: .color)) ?? .meadow
        headwear = try? values.decodeIfPresent(BuddyHeadwear.self, forKey: .headwear)
        outfit = try? values.decodeIfPresent(BuddyOutfit.self, forKey: .outfit)
        companion = try? values.decodeIfPresent(BuddyCompanion.self, forKey: .companion)
    }

    /// The same Buddy dressed for the weather. Only clothes change, never the person's colour or companion.
    func dressed(for weather: BuddyWeather) -> BuddyLook {
        var look = self
        switch weather {
        case .fair: break
        case .rain: look.headwear = .rainHat; look.outfit = .raincoat
        case .cold: look.headwear = .beanie; look.outfit = .knitScarf
        case .hot: look.headwear = .scoutHat
        }
        return look
    }
}

nonisolated enum BuddyWeather: Equatable, Sendable { case fair, rain, cold, hot }

nonisolated enum BuddyColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case meadow, fir, glacier, sunset, heather, gorse, granite, blossom
    var id: String { rawValue }
    func title(_ language: AppLanguage) -> String {
        let names: (String, String) = switch self {
        case .meadow: ("Meadow", "Wiese")
        case .fir: ("Fir", "Tanne")
        case .glacier: ("Glacier", "Gletscher")
        case .sunset: ("Sunset", "Abendrot")
        case .heather: ("Heather", "Heide")
        case .gorse: ("Gorse", "Ginster")
        case .granite: ("Granite", "Granit")
        case .blossom: ("Blossom", "Blüte")
        }
        return language == .german ? names.1 : names.0
    }
}

nonisolated enum BuddyHeadwear: String, Codable, CaseIterable, Identifiable, Sendable {
    case scoutHat = "scout-hat", beanie, cap
    case climbingHelmet = "climbing-helmet", bikeHelmet = "bike-helmet"
    case headband, rainHat = "rain-hat", flowerCrown = "flower-crown"
    var id: String { rawValue }
    func title(_ language: AppLanguage) -> String {
        let names: (String, String) = switch self {
        case .scoutHat: ("Hiking hat", "Wanderhut")
        case .beanie: ("Beanie", "Mütze")
        case .cap: ("Cap", "Kappe")
        case .climbingHelmet: ("Climbing helmet", "Kletterhelm")
        case .bikeHelmet: ("Bike helmet", "Radhelm")
        case .headband: ("Headband", "Stirnband")
        case .rainHat: ("Rain hat", "Regenhut")
        case .flowerCrown: ("Flower crown", "Blumenkranz")
        }
        return language == .german ? names.1 : names.0
    }
}

nonisolated enum BuddyOutfit: String, Codable, CaseIterable, Identifiable, Sendable {
    case neckerchief, bandana, knitScarf = "knit-scarf", raincoat
    case plaidShirt = "plaid-shirt", binoculars, rope, raceBib = "race-bib"
    var id: String { rawValue }
    func title(_ language: AppLanguage) -> String {
        let names: (String, String) = switch self {
        case .neckerchief: ("Neckerchief", "Halstuch")
        case .bandana: ("Bandana", "Bandana")
        case .knitScarf: ("Knit scarf", "Strickschal")
        case .raincoat: ("Rain jacket", "Regenjacke")
        case .plaidShirt: ("Plaid shirt", "Karohemd")
        case .binoculars: ("Binoculars", "Fernglas")
        case .rope: ("Climbing rope", "Kletterseil")
        case .raceBib: ("Race bib", "Startnummer")
        }
        return language == .german ? names.1 : names.0
    }
}

nonisolated enum BuddyCompanion: String, Codable, CaseIterable, Identifiable, Sendable {
    case bird, butterfly, dog, marmot, hedgehog
    var id: String { rawValue }
    func title(_ language: AppLanguage) -> String {
        let names: (String, String) = switch self {
        case .bird: ("Bird", "Vogel")
        case .butterfly: ("Butterfly", "Schmetterling")
        case .dog: ("Dog", "Hund")
        case .marmot: ("Marmot", "Murmeltier")
        case .hedgehog: ("Hedgehog", "Igel")
        }
        return language == .german ? names.1 : names.0
    }
}

/// Complete looks to start from.
nonisolated enum BuddyPreset: String, CaseIterable, Identifiable, Sendable {
    case scout, summit, trailRun = "trail-run", bike, winter, rain, bloom, explorer
    var id: String { rawValue }

    var look: BuddyLook {
        switch self {
        case .scout: BuddyLook(color: .meadow, headwear: .scoutHat, outfit: .neckerchief, companion: .bird)
        case .summit: BuddyLook(color: .granite, headwear: .climbingHelmet, outfit: .rope, companion: .marmot)
        case .trailRun: BuddyLook(color: .sunset, headwear: .headband, outfit: .raceBib, companion: .butterfly)
        case .bike: BuddyLook(color: .gorse, headwear: .bikeHelmet, outfit: .bandana, companion: .dog)
        case .winter: BuddyLook(color: .glacier, headwear: .beanie, outfit: .knitScarf, companion: .bird)
        case .rain: BuddyLook(color: .fir, headwear: .rainHat, outfit: .raincoat, companion: .hedgehog)
        case .bloom: BuddyLook(color: .heather, headwear: .flowerCrown, outfit: nil, companion: .butterfly)
        case .explorer: BuddyLook(color: .meadow, headwear: .cap, outfit: .binoculars, companion: .hedgehog)
        }
    }

    func title(_ language: AppLanguage) -> String {
        let names: (String, String) = switch self {
        case .scout: ("Scout", "Pfadfinder")
        case .summit: ("Summit", "Gipfel")
        case .trailRun: ("Trail run", "Trailrun")
        case .bike: ("Bike tour", "Radtour")
        case .winter: ("Winter", "Winter")
        case .rain: ("Rain", "Regen")
        case .bloom: ("Summer", "Sommer")
        case .explorer: ("Explorer", "Entdecker")
        }
        return language == .german ? names.1 : names.0
    }

    /// The look offered first, matching what the person said they like to do.
    static func suggested(activities: Set<ActivityType>, hikesWithDog: Bool) -> BuddyLook {
        var look: BuddyLook = if activities.contains(.hiking) || activities.isEmpty { BuddyPreset.scout.look }
            else if activities.contains(.trailRunning) { BuddyPreset.trailRun.look }
            else { BuddyPreset.bike.look }
        if hikesWithDog { look.companion = .dog }
        return look
    }
}
