import Foundation

/// One-time permission for online planning. Granting it once (in onboarding or
/// before the first request) covers later requests until it is turned off in
/// Profile. Ask again when recipients or the permission terms change.
/// Version 2 includes the existing 18+ policy without storing a date of birth.
/// Version 3 names each possible recipient of routing coordinates.
/// Version 4 adds adjusting a finished route: its path, stops and the wish in words.
/// Version 5 adds talking a tour over with Buddy: the whole conversation is sent with each sentence.
nonisolated enum OnlinePlanningConsent {
    static let currentVersion = 5
    static let storageKey = "wanderful.onlinePlanningConsentVersion"

    /// Only private development and staging use place names and source links
    /// for additional searches. A public or unconfigured build omits them.
    static var usesReportPlaceDetails: Bool {
        switch WanderfulAppConfigurationSnapshot.configuration?.environment {
        case .local, .staging: true
        case .production, nil: false
        }
    }

    static func isGranted(storedVersion: Int) -> Bool {
        storedVersion == currentVersion
    }

    static func isGranted(in defaults: UserDefaults = .standard) -> Bool {
        isGranted(storedVersion: defaults.integer(forKey: storageKey))
    }
}

/// Short, plain-language copy for the online planning permission.
struct OnlinePlanningConsentCopy {
    struct Step: Identifiable {
        let id: String
        let service: String
        let detail: String
    }

    let isGerman: Bool

    init(language: AppLanguage) {
        isGerman = language == .german
    }

    var language: AppLanguage { isGerman ? .german : .english }

    private func text(_ english: String, _ german: String) -> String { isGerman ? german : english }

    var steps: [Step] {
        [
            Step(id: "gemini", service: "Google Gemini",
                 detail: text("understands your request, talks it over with you and plans the route.", "versteht deinen Wunsch, bespricht ihn mit dir und plant die Route.")),
            Step(id: "research", service: text("Research services", "Recherche-Dienste"),
                 detail: text("look for matching places such as viewpoints or lakes.", "suchen passende Orte wie Aussichten oder Seen.")),
            Step(id: "routing", service: text("GraphHopper, openrouteservice (HeiGIT) or Geoapify", "GraphHopper, openrouteservice (HeiGIT) oder Geoapify"),
                 detail: text("calculates the real path from coordinates.", "berechnet den echten Weg aus Koordinaten."))
        ]
    }

    /// What is sent, named once in full wherever permission is asked.
    var sharedData: String {
        text(
            "Wanderful sends your request, places or coordinates and relevant Trail Profile preferences to its server. Google Gemini interprets the request, research services receive searches and the selected routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) receives coordinates and routing preferences. This includes follow-ups and retries. When you adjust a finished route, its path, its stops and your words are sent the same way. When you talk a tour over with Buddy, the conversation, the plan so far and the tours’ lengths and places go to Google Gemini with every message. For photos, the app sends place IDs, filenames or rounded route points to Wikimedia, including on saved routes.",
            "Wanderful sendet deine Anfrage, Orte oder Koordinaten und passende Profilangaben an seinen Server. Google Gemini deutet die Anfrage, Recherche-Dienste erhalten Suchanfragen und der gewählte Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) erhält Koordinaten und Routenvorgaben. Das gilt auch bei Rückfragen und neuen Versuchen. Wenn du eine fertige Route anpasst, werden ihr Verlauf, ihre Stopps und deine Worte genauso gesendet. Wenn du eine Tour mit Buddy besprichst, gehen das Gespräch, der bisherige Plan sowie Längen und Orte der Touren mit jeder Nachricht an Google Gemini. Für Fotos sendet die App auch bei gespeicherten Routen Ortskennungen, Dateinamen oder gerundete Routenpunkte an Wikimedia."
        )
    }

    var askTitle: String { text("Allow online planning?", "Online-Planung erlauben?") }
    var askBody: String {
        text(
            "For planning, Wanderful shares parts of your request, locations and profile preferences with Google Gemini, research services and one routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify). Wikimedia receives rounded route points for photos.",
            "Zur Planung teilt Wanderful Teile deiner Anfrage, Orte und Profilangaben mit Google Gemini, Recherche-Diensten und einem Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify). Für Fotos erhält Wikimedia gerundete Routenpunkte."
        )
    }
    var permissionScope: String {
        text("By allowing, you confirm you’re 18 or older. Permission covers future routes. Turn it off in Profile.",
             "Mit deiner Zustimmung bestätigst du, mindestens 18 zu sein. Sie gilt auch für spätere Routen. Im Profil widerrufbar.")
    }
    var allowOnlinePlanning: String { text("Allow online planning", "Online-Planung erlauben") }
    var allowAndRecheck: String { text("Allow & check reports", "Erlauben & Meldungen prüfen") }
    var allowAndSuggest: String { text("Allow & suggest extras", "Erlauben & Extras vorschlagen") }
    var packingDisclosure: String {
        text(
            "For optional packing suggestions, Wanderful sends your trip style, mapped distance and duration to its server and Google Gemini. Your route path and personal packing items stay on this device.",
            "Für optionale Packtipps sendet Wanderful deine Tourart, die berechnete Strecke und die Dauer an seinen Server und Google Gemini. Dein Routenverlauf und deine persönlichen Packeinträge bleiben bei dieser Anfrage auf deinem Gerät."
        )
    }
    var recheckDisclosure: String {
        recheckDisclosure(includesPlaceDetails: OnlinePlanningConsent.usesReportPlaceDetails)
    }
    func recheckDisclosure(includesPlaceDetails: Bool) -> String {
        if !includesPlaceDetails {
            return text(
                "To check local reports, Wanderful sends the route path and planned start time to its server. The server checks regional sources where available. Some areas have no coverage.",
                "Um lokale Meldungen zu prüfen, sendet Wanderful den Routenverlauf und die geplante Startzeit an seinen Server. Der Server prüft verfügbare regionale Quellen. Für manche Gebiete gibt es keine Abdeckung."
            )
        }
        return text(
            "To check local reports, Wanderful sends the route path, place and stop names, stop coordinates, source links and planned start time to its server. Google Gemini and research services may receive the route area, start location, stop details, links and planned time.",
            "Um lokale Meldungen zu prüfen, sendet Wanderful den Routenverlauf, Orts- und Stoppnamen, Stoppkoordinaten, Quellenlinks und die geplante Startzeit an seinen Server. Google Gemini und Recherche-Dienste können das Gebiet, den Startort, Angaben zu Stopps, Links und die geplante Uhrzeit erhalten."
        )
    }
    var notNow: String { text("Not now", "Später") }
    var howItWorks: String { text("How it works", "So funktioniert's") }
    var statusTitle: String { text("Online planning is on", "Online-Planung ist an") }
    var statusSubtitle: String { text("How your request is used", "So wird deine Anfrage verwendet") }
    var privacyPolicy: String { text("Privacy policy", "Datenschutz") }
    var turnOff: String { text("Turn off", "Ausschalten") }
    var turnOffHint: String {
        text("Wanderful will ask again before your next route request.", "Wanderful fragt vor deiner nächsten Routenanfrage erneut.")
    }
    var build: String { text("Plan route", "Route planen") }
    var allowAndBuild: String { text("Allow & plan route", "Erlauben & Route planen") }
    var allowAndBuildHint: String {
        text("Confirms you’re 18 or older, allows online planning for this and later requests, then plans the route.",
             "Bestätigt, dass du mindestens 18 bist, erlaubt die Online-Planung für diese und spätere Anfragen und plant dann die Route.")
    }
    // Profile
    var settingTitle: String { text("Online planning", "Online-Planung") }
    var settingFooter: String {
        text(
            "Uses Google Gemini, research services and one routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) for planning, and Wikimedia for photos. Turn off to stop photo lookups. Wanderful will ask again before planning, checking reports or suggesting packing extras. Saved routes stay available.",
            "Verwendet Google Gemini, Recherche-Dienste und einen Routendienst (GraphHopper, openrouteservice von HeiGIT oder Geoapify) für die Planung und Wikimedia für Fotos. Wenn du ausschaltest, stoppt die Fotosuche. Vor der Planung, dem Prüfen von Meldungen oder neuen KI-Packtipps fragt Wanderful erneut. Gespeicherte Routen bleiben verfügbar."
        )
    }
}
