import Foundation

/// "Near me" must start from the device position. Geocoding a self-reference such as
/// "me" finds unrelated places (the ISO code ME is Montenegro). The position is read
/// once, with When In Use permission, only when a request names the person's location.
@MainActor
final class CurrentLocationAwareResolver: LocationResolving {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    private let base: any LocationResolving
    private let makeCurrentLocation: @MainActor () -> any CurrentLocationProviding

    init(
        base: any LocationResolving,
        makeCurrentLocation: @escaping @MainActor () -> any CurrentLocationProviding = {
            CoreLocationCurrentLocationService()
        }
    ) {
        self.base = base
        self.makeCurrentLocation = makeCurrentLocation
    }

    func resolve(_ context: LocationQueryContext) async throws -> LocationResolution {
        guard context.requestedField != .endLocationQuery,
              Self.refersToCurrentLocation(context.originalQuery)
        else {
            return try await base.resolve(context)
        }
        do {
            return .resolved(try await makeCurrentLocation().currentStart())
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return .needsClarification(Self.startClarification(query: context.originalQuery))
        }
    }

    static func startClarification(query: String) -> LocationClarification {
        LocationClarification(
            query: query,
            question: "Where should the route start?",
            supportingText: "Wanderful can’t use your current location right now. Enter a nearby town, valley or trailhead, or allow location access in Settings.",
            candidates: [],
            allowsFreeText: true,
            germanQuestion: "Wo soll die Route starten?",
            germanSupportingText: "Wanderful kann deinen Standort gerade nicht verwenden. Gib einen Ort, ein Tal oder einen Wanderparkplatz in der Nähe ein oder erlaube den Standortzugriff in den Einstellungen."
        )
    }

    private static let selfReferences: Set<String> = [
        "me", "myself", "here", "near me", "close to me", "around me", "near here",
        "my location", "my current location", "current location", "my position",
        "mir", "mich", "hier", "bei mir", "um mich herum", "in meiner nahe", "meiner nahe",
        "hier in der nahe", "mein standort", "meinem standort", "meinen standort",
        "aktueller standort", "aktuellem standort", "mein aktueller standort",
        "meinem aktuellen standort", "meine position", "aktuelle position"
    ]

    /// The start query for "the position of this phone".
    static func query(in language: AppLanguage) -> String { language == .german ? "Mein Standort" : "My location" }

    static func refersToCurrentLocation(_ query: String) -> Bool {
        selfReferences.contains(LocationLanguageContext.normalizedWords(query).lowercased())
    }
}
