import Foundation

/// One-time permission for online planning. Granting it once (in onboarding or
/// before the first request) covers later requests until it is turned off in
/// Profile. Bump `currentVersion` whenever the recipients named in the
/// disclosure change, so everyone is asked again.
enum OnlinePlanningConsent {
    static let currentVersion = 1
    static let storageKey = "wanderful.onlinePlanningConsentVersion"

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
                 detail: text("understands your request and plans the route.", "versteht deinen Wunsch und plant die Route.")),
            Step(id: "research", service: text("Research services", "Recherche-Dienste"),
                 detail: text("look for matching places such as viewpoints or lakes.", "suchen passende Orte wie Aussichten oder Seen.")),
            Step(id: "graphhopper", service: "GraphHopper",
                 detail: text("calculates the real path from coordinates.", "berechnet den echten Weg aus Koordinaten."))
        ]
    }

    /// What is sent, named once in full wherever permission is asked.
    var sharedData: String {
        text(
            "Wanderful sends your request, places or coordinates and relevant Trail Profile preferences to its backend. Gemini interprets the request, research services receive relevant searches, and GraphHopper receives routing coordinates and constraints. This also applies to follow-up answers and retries.",
            "Wanderful sendet deine Anfrage, Orte oder Koordinaten und relevante Einstellungen deines Wanderprofils an sein Backend. Gemini versteht die Anfrage, Recherche-Dienste erhalten passende Suchanfragen und GraphHopper erhält Koordinaten und Routing-Vorgaben. Das gilt auch bei Rückfragen und erneuten Versuchen."
        )
    }

    var askTitle: String { text("One quick yes first", "Einmal kurz Ja sagen") }
    var askBody: String {
        text(
            "To plan routes, Wanderful shares parts of your request, locations and relevant profile preferences with Google Gemini, research services and GraphHopper.",
            "Zur Routenplanung teilt Wanderful Teile deiner Anfrage, Ortsdaten und passende Profilpräferenzen mit Google Gemini, Recherche-Diensten und GraphHopper."
        )
    }
    var permissionScope: String {
        text("Also applies to future routes. Turn it off anytime in Profile.",
             "Gilt auch für spätere Routen. Im Profil jederzeit widerrufbar.")
    }
    var allowOnlinePlanning: String { text("Allow online planning", "Online-Planung erlauben") }
    var notNow: String { text("Not now", "Später") }
    var howItWorks: String { text("How it works", "So funktioniert's") }
    var statusTitle: String { text("Online planning is on", "Online-Planung ist an") }
    var statusSubtitle: String { text("How your request is used", "So wird deine Anfrage verwendet") }
    var privacyPolicy: String { text("Privacy policy", "Datenschutz") }
    var turnOff: String { text("Turn off", "Ausschalten") }
    var turnOffHint: String {
        text("Wanderful will ask again before your next route request.", "Wanderful fragt vor deiner nächsten Routenanfrage erneut.")
    }
    var build: String { text("Build route", "Route bauen") }
    var allowAndBuild: String { text("Allow & build route", "Erlauben & Route bauen") }
    var allowAndBuildHint: String {
        text("Allows online planning for this and later requests, then builds the route.",
             "Erlaubt die Online-Planung für diese und spätere Anfragen und baut dann die Route.")
    }
    // Profile
    var settingTitle: String { text("Online planning", "Online-Planung") }
    var settingFooter: String {
        text(
            "Sends route requests to Google Gemini, research services and GraphHopper. When off, Wanderful asks before your next request. Saved routes stay available.",
            "Sendet Routenanfragen an Google Gemini, Recherche-Dienste und GraphHopper. Wenn aus, fragt Wanderful vor deiner nächsten Anfrage. Gespeicherte Routen bleiben verfügbar."
        )
    }
}
