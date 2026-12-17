import Foundation

/// Interface wording around the backend's guide story. The story text itself stays in
/// the language of the user's prompt; only titles and labels follow the interface.
extension RouteLocalizedCopy {
    var guideSectionTitle: String { text("Along the way", "Unterwegs") }
    var guideSectionSubtitle: String {
        text("Your route stop by stop, from measurements and map data.", "Deine Route Stopp für Stopp, aus Messwerten und Kartendaten.")
    }

    func guideFootnote(_ story: RouteGuideStory) -> String {
        let names = story.providers.compactMap { provider -> String? in
            switch provider {
            case "graphhopper": "GraphHopper"
            case "openrouteservice": "openrouteservice"
            case "openstreetmap": "OpenStreetMap"
            case "wikidata": "Wikidata"
            case "geoapify": "Geoapify"
            default: nil
            }
        }
        let joiner = text(" and ", " und ")
        let sources = names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + joiner + (names.last ?? "")
        return text("Sources: \(sources). A planning aid — review before you start.",
                    "Quellen: \(sources). Eine Planungshilfe – prüfe sie vor dem Start.")
    }

    /// Spoken prefix that carries what the visual marker shows.
    func guideAccessibilityPrefix(_ section: RouteGuideStory.Section, stopNumber: Int?) -> String {
        switch section.kind {
        case .start: text("Start", "Start")
        case .stop: stopNumber.map { text("Stop \($0)", "Stopp \($0)") } ?? text("Stop", "Stopp")
        case .finish: text("Finish", "Ziel")
        case .food: text("Places to eat", "Einkehr")
        case .open: text("Still open", "Noch offen")
        case .hints: text("Notes", "Hinweise")
        }
    }
}
