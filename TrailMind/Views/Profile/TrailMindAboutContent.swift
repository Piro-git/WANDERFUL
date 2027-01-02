import Foundation

struct TrailMindAboutItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
}

struct TrailMindAboutCredit: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let destination: URL
}

enum TrailMindPermissionCopy {
    static let locationWhenInUse =
        "Wanderful uses your location once when you plan a route near you or from where you are, to start the route there. During active Route Guidance it uses your precise location, including when the screen is locked or you use another app, to show your position and progress. Pause or end guidance to stop location updates."
    static let microphone =
        "Wanderful uses the microphone to turn what you say into text, for a route request or a message to Buddy."
    static let appleSpeechServerDisclosure =
        "Apple Speech can send captured audio to Apple's servers for processing."
    static let speechRecognition =
        appleSpeechServerDisclosure + " Wanderful does not retain raw audio or send it to its own backend."
}

enum TrailMindAboutAccessibilityID {
    static let header = "about.header"
    static let currentCapabilitiesSection = "about.section.currentCapabilities"
    static let dataFlowSection = "about.section.dataFlow"
    static let planningBoundarySection = "about.section.planningBoundary"
    static let creditsSection = "about.section.credits"
    static let privacyAndData = "about.destination.privacyAndData"
    static let helpAndSafety = "about.destination.helpAndSafety"
    static let privacyPolicy = "about.link.privacyPolicy"
    static let supportWebsite = "about.link.supportWebsite"
}

enum TrailMindAboutContent {
    static let releasePromptParsingDetail =
        "Online planning sends your route request, places, coordinates and relevant planning preferences to Wanderful's backend. When AI planning is enabled, Google Gemini helps interpret the request and research route context. GraphHopper, openrouteservice by HeiGIT or Geoapify calculates the route geometry."
    static let currentPromptParsingDetail = releasePromptParsingDetail
    static let onlinePlanningPermissionDetail =
        "Allow Wanderful to send this request, requested places or coordinates, and relevant Trail Profile preferences to its backend. Google Gemini helps plan your route. Research services receive relevant searches. The selected routing service (GraphHopper, openrouteservice by HeiGIT or Geoapify) receives coordinates and routing preferences. This includes follow-up answers and retries for this request. Avoid including private information you do not want these services to receive."

    static let currentCapabilityItems = [
        TrailMindAboutItem(
            id: "about.capability.naturalLanguagePlanning",
            title: "Natural-language planning",
            detail: "Describe a hike, trail run or bike route with a start, destination, distance or time. Planning needs an internet connection and depends on available places, paths and provider data.",
            symbol: "text.bubble.fill"
        ),
        TrailMindAboutItem(
            id: "about.capability.mappedResults",
            title: "Mapped route results",
            detail: "Route geometry, distance, duration and elevation come from the routing response.",
            symbol: "point.bottomleft.forward.to.point.topright.scurvepath"
        ),
        TrailMindAboutItem(
            id: "about.capability.localSavedPlans",
            title: "Local saved plans",
            detail: "New saves accept only verified routed results. Recovered legacy records remain labeled unverified.",
            symbol: "bookmark.fill"
        ),
        TrailMindAboutItem(
            id: "about.capability.routeGuidance",
            title: "Route Guidance",
            detail: "For an intact verified route, show your position, progress and mapped routing instructions. Active guidance can continue during screen lock and app changes; pause or end it to stop location updates.",
            symbol: "location.north.circle.fill"
        )
    ]

    static var dataFlowItems: [TrailMindAboutItem] {
        dataFlowItems(
            weather: TrailMindBackendConfiguration.routeWeatherEnabled(),
            subscriptions: SuperwallConfiguration.publicAPIKey() != nil,
            account: WanderfulAccountAccess.isAvailable,
            sharing: SharedOutingsModel.isAvailable
        )
    }

    static func dataFlowItems(weather: Bool, subscriptions: Bool, account: Bool, sharing: Bool = false) -> [TrailMindAboutItem] {
        allDataFlowItems.filter { item in
            switch item.id {
            case routeWeatherDataFlowID: weather
            case subscriptionDataFlowID: subscriptions
            case accountDataFlowID: account
            default: true
            }
        }.map { item in sharing ? sharingDataFlowItems.first { $0.id == item.id } ?? item : item }
    }

    /// What changes as soon as outings can be planned together.
    static let sharingDataFlowItems = [
        TrailMindAboutItem(
            id: "about.data.outings",
            title: "Trips",
            detail: "Names, dates, meeting points, votes and who brings what are stored as a protected file on this device. Only when you plan a trip together does Wanderful's backend also store it, encrypted: title, dates, names, Buddies, tours with their starting points, meeting points, votes and who brings what. Everybody with the link can join and see this. You can turn the link off, stop sharing or leave at any time. A trip nobody has changed for 400 days is deleted from the server. Packing lists are not shared.",
            symbol: "backpack.fill"
        ),
        TrailMindAboutItem(
            id: accountDataFlowID,
            title: "Your optional account",
            detail: "If you sign in with Apple, Wanderful's backend stores a random account ID, a one-way hash of your Apple user ID and an encrypted Apple token that is used to end the connection when you delete the account. The app does not ask for your email address. Your Trail Profile, packing lists and routes stay on this iPhone, except for the tours in trips you share. Deleting the account takes you out of them; tours you added stay with the group without your name.",
            symbol: "person.crop.circle"
        )
    ]

    static let subscriptionDataFlowID = "about.data.subscriptions"
    static let accountDataFlowID = "about.data.account"

    static let routeWeatherDataFlowID = "about.data.weather"

    static let allDataFlowItems = [
        TrailMindAboutItem(
            id: "about.data.promptParsing",
            title: "Your route request",
            detail: currentPromptParsingDetail,
            symbol: "text.bubble.fill"
        ),
        TrailMindAboutItem(
            id: "about.data.talks",
            title: "Talks with Buddy",
            detail: "Buddy’s answers are written by the AI Google Gemini. With every message the app sends the conversation, the plan so far and the lengths and place names of your tours to Wanderful's backend, which passes them on to Gemini. Your location is not added. The backend does not store the conversation. Google keeps it for 55 days to detect abuse. On this iPhone it is a protected file, excluded from backups, until you choose Start over, delete the trip or remove the app.",
            symbol: "bubble.left.and.bubble.right.fill"
        ),
        TrailMindAboutItem(
            id: "about.data.deviceLocation",
            title: "Device location",
            detail: "When you plan a route near you, with From here or as your first route after setup, Wanderful reads your location once and sends it as the route start to the planning and routing services. During active Route Guidance, Wanderful uses your precise location to show position and progress, including during screen lock and app changes. Pause or end guidance to stop updates. No location track is stored or sent by Wanderful. If the app is terminated, reopen it and resume guidance manually.",
            symbol: "location.fill"
        ),
        TrailMindAboutItem(
            id: "about.data.routing",
            title: "Geocoding and routing",
            detail: "Apple geocoding resolves the place names you enter. Wanderful then sends route coordinates and routing constraints to its backend, which selects GraphHopper, openrouteservice by HeiGIT or Geoapify for routing. When you adjust a finished route, the app also sends its path, its stops and what you ask for.",
            symbol: "point.bottomleft.forward.to.point.topright.scurvepath"
        ),
        TrailMindAboutItem(
            id: "about.data.photos",
            title: "Place photos",
            detail: "With online planning on, viewing routes, including saved ones, can send place identifiers, filenames or route points rounded to about 100 m to Wikidata and Wikimedia Commons. These services receive your network address. Photos do not confirm current access or route conditions.",
            symbol: "photo"
        ),
        TrailMindAboutItem(
            id: "about.data.localReports",
            title: "Local reports",
            detail: OnlinePlanningConsentCopy(language: .english).recheckDisclosure,
            symbol: "list.bullet.clipboard"
        ),
        TrailMindAboutItem(
            id: routeWeatherDataFlowID,
            title: "Route weather",
            detail: "When you open the weather or get ready for a route with a planned start, Wanderful asks Apple Weather for an hourly forecast at the start, halfway point and finish of the route for the day of your trip, and for sunrise and sunset at the start. Apple receives those coordinates and times; your request text and profile are not sent. Forecasts can change; check official warnings before setting off.",
            symbol: "cloud.sun.fill"
        ),
        TrailMindAboutItem(
            id: "about.data.savedRoutes",
            title: "Saved routes",
            detail: "New saves accept only verified routed results and are stored as protected files on this device, excluded from device backups. Recovered legacy records remain labeled unverified. Under Trips, open the menu with the three dots to delete all saved routes.",
            symbol: "internaldrive.fill"
        ),
        TrailMindAboutItem(
            id: "about.data.outings",
            title: "Trips",
            detail: "Names, dates, meeting points, votes and who brings what are stored as a protected file on this device, excluded from device backups. Wanderful does not send them anywhere. When you send a plan, the app or person you select in the share sheet receives its text.",
            symbol: "backpack.fill"
        ),
        TrailMindAboutItem(
            id: "about.data.gpx",
            title: "Temporary GPX files",
            detail: "Export creates a protected temporary GPX file containing route coordinates. The app or person you select in the share sheet receives those coordinates. Wanderful runs cleanup after sharing and recovers abandoned export files on a later launch.",
            symbol: "doc.badge.arrow.up.fill"
        ),
        TrailMindAboutItem(
            id: "about.data.voice",
            title: "Optional voice input",
            detail: TrailMindPermissionCopy.appleSpeechServerDisclosure + " Wanderful does not retain raw audio or send it to its own backend; you can review the transcript before planning.",
            symbol: "waveform.and.mic"
        ),
        TrailMindAboutItem(
            id: subscriptionDataFlowID,
            title: "Premium purchases",
            detail: "Apple handles payment. To show offers and check access, Superwall uses a random user ID, a device ID for this developer’s apps (IDFV), your IP address, device details and purchase information. The offer uses route stats and a simplified outline without coordinates or place names. Superwall event analytics are off.",
            symbol: "creditcard"
        ),
        TrailMindAboutItem(
            id: accountDataFlowID,
            title: "Your optional account",
            detail: "If you sign in with Apple, Wanderful's backend stores a random account ID, a one-way hash of your Apple user ID and an encrypted Apple token that is used to end the connection when you delete the account. The app does not ask for your name or email address. Your Trail Profile, routes and packing lists stay on this iPhone.",
            symbol: "person.crop.circle"
        ),
        TrailMindAboutItem(
            id: "about.data.appAttest",
            title: "Request protection",
            detail: "Apple App Attest helps protect backend requests. Its key identifier is stored in the device Keychain. Wanderful's backend keeps an app-scoped installation record and stores a one-way hash of the request connection source for rate limiting. This is not a Wanderful account and is not used for tracking.",
            symbol: "checkmark.shield.fill"
        )
    ]

    static var dataFlowFooter: String { dataFlowFooter(account: WanderfulAccountAccess.isAvailable, sharing: SharedOutingsModel.isAvailable) }

    static func dataFlowFooter(account: Bool, sharing: Bool = false) -> String {
        if sharing { return "An account is optional. Wanderful has no advertising." }
        return account
            ? "An account is optional. Wanderful has no cloud sync or advertising."
            : "Wanderful has no user accounts, cloud sync or advertising."
    }

    static let planningBoundaryItems = [
        TrailMindAboutItem(
            id: "about.boundary.review",
            title: "Review before starting",
            detail: "Route Guidance is a planning aid, not a safety guarantee. Check signs, weather, trail conditions, closures, local rules and water availability. Saved route data does not download the Apple basemap; offline maps are not provided. AI planning and route recalculation are unavailable without an internet connection.",
            symbol: "checklist"
        ),
        TrailMindAboutItem(
            id: "about.boundary.preferences",
            title: "Preferences are requests",
            detail: "Requested features are shown separately unless mapped route data verifies them.",
            symbol: "slider.horizontal.3"
        )
    ]

    static let privacyControlItems = [
        TrailMindAboutItem(
            id: "about.privacyControl.routes",
            title: "Delete saved routes",
            detail: "Open Trips and use the menu with the three dots to delete all routes stored by Wanderful on this iPhone. A trip is deleted from the menu on its own page.",
            symbol: "trash.fill"
        ),
        TrailMindAboutItem(
            id: "about.privacyControl.talks",
            title: "Delete a conversation",
            detail: "Open the talk with Buddy and choose Start over in the menu with the three dots. A talk about a trip is also deleted with the trip.",
            symbol: "bubble.left.and.bubble.right.fill"
        ),
        TrailMindAboutItem(
            id: "about.privacyControl.profile",
            title: "Manage your Trail Profile",
            detail: "Return to Profile to edit, reset or delete the planning preferences stored on this iPhone.",
            symbol: "person.crop.circle.badge.checkmark"
        )
    ]

    static let helpItems = [
        TrailMindAboutItem(
            id: "about.help.ai",
            title: "AI-assisted planning",
            detail: "AI helps understand and research your request. It can be mistaken or incomplete. A routing service calculates the mapped path; review each result and any source dates before choosing it.",
            symbol: "sparkles"
        ),
        TrailMindAboutItem(
            id: "about.help.support",
            title: "Reporting a problem",
            detail: "Include the app version, iOS version, what you tried and the error shown. Remove private places and personal details from screenshots. Never send passwords or API keys. The support website below provides contact details when available.",
            symbol: "lifepreserver.fill"
        ),
        TrailMindAboutItem(
            id: "about.help.location",
            title: "Name a specific start",
            detail: "Use a town, trailhead or landmark. Wanderful asks you to clarify broad or ambiguous regions before routing.",
            symbol: "mappin.and.ellipse"
        ),
        TrailMindAboutItem(
            id: "about.help.retry",
            title: "If a route cannot finish",
            detail: "Check your connection and retry once. If planning still fails, edit the place or constraints. No result means no usable plan was returned; it does not prove that no path exists.",
            symbol: "arrow.clockwise"
        ),
        TrailMindAboutItem(
            id: "about.help.verify",
            title: "Understand your results",
            detail: "Compare route shape, distance, estimated time and elevation. Closest Match refers to the requested distance, not safety. Requested preferences and research findings are separate from routed facts; read their sources and limitations.",
            symbol: "checkmark.circle.fill"
        )
    ]

    static let mapDisplayItem = TrailMindAboutItem(
        id: "about.credit.appleMapKit",
        title: "Map display",
        detail: "Interactive route maps are displayed with Apple MapKit.",
        symbol: "map.fill"
    )

    static let credits = [
        TrailMindAboutCredit(
            id: "about.credit.graphHopper",
            title: "Powered by GraphHopper API",
            detail: "GraphHopper calculates route geometry and route statistics. Its official attribution page also lists routing and elevation data sources.",
            symbol: "point.bottomleft.forward.to.point.topright.scurvepath",
            destination: URL(string: "https://www.graphhopper.com/attribution/")!
        ),
        TrailMindAboutCredit(
            id: "about.credit.openRouteService",
            title: "Routing with openrouteservice",
            detail: "© openrouteservice by HeiGIT. Results are licensed under CC BY-SA 4.0.",
            symbol: "point.bottomleft.forward.to.point.topright.scurvepath",
            destination: URL(string: "https://account.heigit.org/info/tos")!
        ),
        TrailMindAboutCredit(
            id: "about.credit.geoapify",
            title: "Powered by Geoapify",
            detail: "Geoapify provides place search and hiking routes.",
            symbol: "point.bottomleft.forward.to.point.topright.scurvepath",
            destination: URL(string: "https://www.geoapify.com/")!
        ),
        TrailMindAboutCredit(
            id: "about.credit.openStreetMap",
            title: "Map data © OpenStreetMap contributors",
            detail: "OpenStreetMap data is available under the Open Data Commons Open Database License (ODbL).",
            symbol: "globe.europe.africa.fill",
            destination: URL(string: "https://www.openstreetmap.org/copyright")!
        ),
        TrailMindAboutCredit(
            id: "about.credit.mapterhorn",
            title: "Elevation data by Mapterhorn",
            detail: "GraphHopper's official data-source page provides the elevation attribution details.",
            symbol: "mountain.2.fill",
            destination: URL(string: "https://www.graphhopper.com/attribution/")!
        )
    ]
}
