import Foundation

/// Interface wording for the backend's wish check, built only from its typed fields
/// (mapped names, closed states, measured kilometres) in the current interface language.
extension RouteLocalizedCopy {
    func wishKind(_ kind: WishKind) -> String {
        switch kind {
        case .viewpoint: text("Viewpoint", "Aussichtspunkt")
        case .peak: text("Summit", "Gipfel")
        case .waterfall: text("Waterfall", "Wasserfall")
        case .lake: text("Lake", "See")
        case .hut: text("Hut", "Hütte")
        case .landmark: text("Monument", "Denkmal")
        case .castle: text("Castle or ruin", "Burg oder Ruine")
        case .cave: text("Cave", "Höhle")
        case .gorge: text("Gorge", "Schlucht")
        case .rock: text("Rock formation", "Felsen")
        case .food: text("Place to eat", "Einkehr")
        case .swimming: text("Swimming spot", "Badestelle")
        case .spring: text("Spring", "Quelle")
        }
    }

    func wishTitle(_ item: RouteWishCoverage.Item) -> String {
        item.kind.map(wishKind) ?? item.wish
    }

    func wishDetail(_ item: RouteWishCoverage.Item) -> String {
        switch item.status {
        case .onRoute:
            guard let place = item.place else { return text("On the route", "Auf der Route") }
            var parts: [String] = []
            // A kind is met by a named place; a named wish is that place already.
            if item.type == .kind { parts.append(place.name) }
            if let along = place.alongRouteMeters {
                let km = (along / 1_000).formatted(.number.precision(.fractionLength(1)).locale(language.locale))
                // Non-breaking spaces keep a measurement and its unit on one line.
                parts.append(text("at km\u{00A0}\(km)", "bei km\u{00A0}\(km)"))
            } else {
                parts.append(text("on the route", "auf der Route"))
            }
            if place.role == .passed, let offset = place.distanceFromRouteMeters, offset > 25 {
                let meters = Int(offset.rounded()).formatted(.number.locale(language.locale))
                parts.append(text("\(meters)\u{00A0}m off the path", "\(meters)\u{00A0}m abseits"))
            }
            return parts.joined(separator: " · ")
        case .notOnRoute:
            let reason = wishReason(item.reason)
            guard item.type == .kind, let name = item.place?.name else { return text("Found, ", "Gefunden, ") + reason }
            return text("\(name) found, ", "\(name) gefunden, ") + reason
        case .notFound, .notChecked:
            return wishReason(item.reason).prefix(1).uppercased() + wishReason(item.reason).dropFirst()
        }
    }

    private func wishReason(_ reason: RouteWishCoverage.Reason?) -> String {
        switch reason {
        case .outsideDistance: text("but too far for the length of this route", "aber zu weit für die Länge dieser Tour")
        case .routingFailed: text("but not reached on mapped paths", "aber auf kartierten Wegen nicht erreicht")
        case .accessExcluded: text("but access is excluded in the map data", "aber Zugang laut Kartendaten ausgeschlossen")
        case .notIncluded: text("but not part of this route", "aber nicht in dieser Route enthalten")
        case .notMappedInSearchArea: text("not found in the map search", "bei der Kartensuche nicht gefunden")
        case .ambiguousMatch: text("no unique match in the map data", "in den Kartendaten nicht eindeutig gefunden")
        case .noMatch: text("not found in the map data", "in den Kartendaten nicht gefunden")
        case .sourceUnavailable: text("map data could not be reached", "Kartendaten waren nicht erreichbar")
        case .trailNotChecked: text("following this trail is not checked", "ob die Route diesem Weg folgt, wird nicht geprüft")
        case .notSearched, nil: text("not checked", "nicht geprüft")
        }
    }

    func wishAccessibilityLabel(_ item: RouteWishCoverage.Item) -> String {
        [item.isMet ? text("Met", "Erfüllt") : text("Open", "Offen"), wishTitle(item), wishDetail(item)].joined(separator: ". ")
    }

    var wishSectionTitle: String { text("Your wishes", "Deine Wünsche") }
    var wishSectionSubtitle: String {
        text("Checked against the calculated route and mapped places.", "Abgeglichen mit der berechneten Route und kartierten Orten.")
    }
    var wishSectionFootnote: String {
        text("Mapped places are not a guarantee of views, access or opening hours.",
             "Kartierte Orte sind keine Garantie für Aussicht, Zugang oder Öffnungszeiten.")
    }
}
