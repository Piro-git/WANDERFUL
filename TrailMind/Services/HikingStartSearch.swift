import CoreLocation
import MapKit

extension LocationQueryContext {
    var isHikingLoopStart: Bool {
        activityType == .hiking && routeType == .loop && requestedField == .startLocationQuery
            && preferredCoordinate == nil && !explicitlyRequestsNearby
    }
}

enum HikingArrival {
    case walkingOnly, parking, either

    init(normalizedPrompt prompt: String) {
        if ["ohne auto", "ohne parkplatz", "kein parkplatz", "without a car",
            "without car", "no car", "no parking", "car free"].contains(where: prompt.contains) {
            self = .walkingOnly
        } else if ["parkplatz", "parking", "mit dem auto", "mit auto", "by car"].contains(where: prompt.contains) {
            self = .parking
        } else {
            self = .either
        }
    }

    func accepts(_ kind: LocationSemanticKind) -> Bool {
        switch kind {
        case .trailhead: self != .parking
        case .landmark: self != .walkingOnly
        default: false
        }
    }
}

@MainActor
protocol HikingStartProviding {
    func entrances(near area: LocationCandidate, arrival: HikingArrival) async throws -> [LocationCandidate]
    func walkingLink(from entry: LocationCandidate, to area: LocationCandidate) async throws -> HikingWalkingLink?
}

/// A separate proximity check. This line is never appended to the planned route.
struct HikingWalkingLink {
    let meters: Double
    let start: Coordinate
    let end: Coordinate
}

@MainActor
enum HikingStartSearch {
    static let radius = 2_400.0

    static func isArea(name: String, locality: String?, category: MKPointOfInterestCategory?) -> Bool {
        if category == .park || category == .nationalPark { return true }
        let words = LocationLanguageContext.normalizedWords(name)
        guard category == nil, !words.isEmpty,
              words != LocationLanguageContext.normalizedWords(locality ?? ""),
              !["am ", "im ", "zum ", "an der ", "auf dem "].contains(where: words.hasPrefix)
        else { return false }
        // Some wooded areas have only an address label in the place index.
        return ["wald", "forst", "forest", "nature reserve", "woodland", "gardens", "tiergarten", "stadtpark"].contains {
            words == $0 || words.hasSuffix(" " + $0)
        } || words.hasSuffix("stadtwald")
    }

    static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    static func isNamedEntrance(_ name: String) -> Bool {
        let label = LocationLanguageContext.normalizedWords(name)
        guard !["privat", "customers only", "kundenparkplatz", "gesperrt", "geschlossen", "closed"]
            .contains(where: label.contains) else { return false }
        let padded = " " + label + " "
        return ["trailhead", "trail head", "wandereinstieg", "wanderparkplatz",
                "waldparkplatz", "trail parking", "hiking parking"].contains { padded.contains(" " + $0 + " ") }
    }

    static func resolve(
        _ context: LocationQueryContext,
        candidates: [LocationCandidate],
        using provider: any HikingStartProviding
    ) async throws -> LocationResolution? {
        guard context.isHikingLoopStart, candidates.contains(where: { $0.semanticKind == .park }) else { return nil }
        let ranked = LocationResolutionPolicy.rank(candidates: candidates, for: context)
        guard let area = ranked.first?.candidate, area.semanticKind == .park else { return nil }
        let normalize = LocationLanguageContext.normalizedWords
        let name = normalize(area.name)
        let query = normalize(context.originalQuery)
        let prompt = " " + normalize(context.originalPrompt) + " "
        let tokens = LocationLanguageContext.meaningfulTokens
        let qualifiers = tokens(context.originalQuery).subtracting(tokens(area.name))
        let country = context.explicitCountryCode

        // No directions to an ambiguous area or a geocoder's loose substitute.
        guard !name.isEmpty, (" " + query + " ").contains(" " + name + " "),
              country == nil || country == area.countryCode,
              !ranked.dropFirst().contains(where: {
                  normalize($0.candidate.name) == name &&
                  (country == nil || $0.candidate.countryCode == country) &&
                  distance(area.coordinate, $0.candidate.coordinate) > 60 &&
                  qualifiers.isSubset(of: tokens($0.candidate.displayName))
              }),
              !context.requiresAccessibleStart,
              !["bahnhof", "haltestelle", "bus", "train", "station", "transit", "rollstuhl",
                "kinderwagen", "stroller", "wheelchair", "barrierefrei", "opnv"].contains(where: {
                  prompt.contains(" " + $0 + " ")
              })
        else { return clarify(context, []) }

        let arrival = HikingArrival(normalizedPrompt: prompt)
        let places: [LocationCandidate]
        do {
            places = try await provider.entrances(near: area, arrival: arrival)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return clarify(context, [])
        }
        try Task.checkCancellation()

        // Only a named entrance tied to this area can be chosen automatically.
        // Nearby forest parking with a different name always needs confirmation.
        let choices = rankedEntrances(
            places, area: area, qualifiers: qualifiers, arrival: arrival
        )
        var linked: [LocationCandidate] = []
        for choice in choices.prefix(2) {
            do {
                try Task.checkCancellation()
                let link = try await provider.walkingLink(from: choice.place, to: area)
                try Task.checkCancellation()
                guard let link, link.meters > 0, link.meters >= choice.meters - 150,
                      link.meters <= min(3_000, choice.meters * 2 + 100),
                      distance(link.start, choice.place.coordinate) <= 75,
                      distance(link.end, area.coordinate) <= 75 else { continue }
                if choice.named, choices.filter(\.named).count == 1,
                   qualifiers.isSubset(of: tokens(area.displayName)) {
                    return .resolved(choice.place)
                }
                linked.append(choice.place)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
            }
        }
        return clarify(context, linked)
    }

    private struct Choice {
        let place: LocationCandidate
        let named: Bool
        let meters: Double
    }

    private static func rankedEntrances(
        _ places: [LocationCandidate], area: LocationCandidate, qualifiers: Set<String>,
        arrival: HikingArrival
    ) -> [Choice] {
        let tokens = LocationLanguageContext.meaningfulTokens
        let name = LocationLanguageContext.normalizedWords(area.name)
        var choices: [Choice] = []
        for place in places {
            guard arrival.accepts(place.semanticKind),
                  area.countryCode == nil || area.countryCode == place.countryCode,
                  qualifiers.isSubset(of: tokens(place.displayName).union(tokens(area.displayName))),
                  !choices.contains(where: { distance($0.place.coordinate, place.coordinate) < 30 })
            else { continue }
            let label = LocationLanguageContext.normalizedWords(place.name)
            let named = (" " + label + " ").contains(" " + name + " ")
            let meters = distance(place.coordinate, area.coordinate)
            guard isNamedEntrance(label), meters > 25, meters <= radius else { continue }
            choices.append(Choice(place: place, named: named, meters: meters))
        }
        choices.sort {
            if $0.named != $1.named { return $0.named }
            if $0.place.semanticKind != $1.place.semanticKind { return $0.place.semanticKind == .trailhead }
            return $0.meters < $1.meters
        }

        return choices
    }

    private static func clarify(_ context: LocationQueryContext, _ choices: [LocationCandidate]) -> LocationResolution {
        .needsClarification(LocationClarification(
            query: context.originalQuery,
            question: "Where should your hike start?",
            supportingText: choices.isEmpty
                ? "Enter a specific entrance or trailhead for “\(context.originalQuery)”."
                : "Choose a nearby start for “\(context.originalQuery)” or enter another one. Check access before you go.",
            candidates: choices, allowsFreeText: true,
            germanQuestion: "Wo möchtest du loswandern?",
            germanSupportingText: choices.isEmpty
                ? "Gib einen konkreten Einstieg für „\(context.originalQuery)“ ein."
                : "Wähle einen Start in der Nähe von „\(context.originalQuery)“ oder gib einen anderen ein. Prüfe den Zugang vorab."
        ))
    }
}

extension NativeGeocodingService: HikingStartProviding {
    func entrances(near area: LocationCandidate, arrival: HikingArrival) async throws -> [LocationCandidate] {
        let center = CLLocationCoordinate2D(latitude: area.coordinate.latitude, longitude: area.coordinate.longitude)
        let nearby = MKLocalPointsOfInterestRequest(center: center, radius: HikingStartSearch.radius)
        let categories: [MKPointOfInterestCategory] = switch arrival {
        case .walkingOnly: [.hiking]
        case .parking: [.parking]
        case .either: [.hiking, .parking]
        }
        nearby.pointOfInterestFilter = MKPointOfInterestFilter(including: categories)
        var items: [MKMapItem] = []
        do {
            items = try await MKLocalSearch(request: nearby).start().mapItems
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as MKError where error.code == .placemarkNotFound {
            // A regional text query can still find a named forest car park.
        }
        try Task.checkCancellation()
        if !items.contains(where: { HikingStartSearch.isNamedEntrance($0.name ?? "") }) {
            let request = MKLocalSearch.Request()
            let german = ["DE", "AT", "CH"].contains(area.countryCode)
            request.naturalLanguageQuery = switch arrival {
            case .walkingOnly: german ? "Wandereinstieg" : "trailhead"
            case .parking: german ? "Wanderparkplatz" : "hiking parking"
            case .either: german ? "Waldparkplatz" : "trailhead"
            }
            request.region = MKCoordinateRegion(
                center: center, latitudinalMeters: HikingStartSearch.radius * 2,
                longitudinalMeters: HikingStartSearch.radius * 2
            )
            request.regionPriority = .required
            request.resultTypes = .pointOfInterest
            do {
                items += try await MKLocalSearch(request: request).start().mapItems
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if items.isEmpty { throw error }
            }
        }
        try Task.checkCancellation()
        return items.enumerated().compactMap { index, item in
            guard let name = item.name, !name.isEmpty,
                  let category = item.pointOfInterestCategory, categories.contains(category)
            else { return nil }
            let label = LocationLanguageContext.normalizedWords(name)
            let parking = category == .parking || label.contains("parkplatz") || label.contains("parking")
            return Self.candidate(
                from: item, query: name, providerRank: index, kind: parking ? .landmark : .trailhead
            )
        }
    }

    func walkingLink(from entry: LocationCandidate, to area: LocationCandidate) async throws -> HikingWalkingLink? {
        func item(_ coordinate: Coordinate) -> MKMapItem {
            MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: nil)
        }
        let request = MKDirections.Request()
        request.source = item(entry.coordinate)
        request.destination = item(area.coordinate)
        request.transportType = .walking
        guard let route = try await MKDirections(request: request).calculate().routes.first,
              route.polyline.pointCount >= 2 else { return nil }
        let line = route.polyline
        let first = line.points()[0].coordinate
        let last = line.points()[line.pointCount - 1].coordinate
        return HikingWalkingLink(
            meters: route.distance,
            start: Coordinate(latitude: first.latitude, longitude: first.longitude),
            end: Coordinate(latitude: last.latitude, longitude: last.longitude)
        )
    }
}
