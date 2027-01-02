import SwiftUI

/// A calm remark about the plan. It never blocks the way.
struct PlanningNoticeView: View {
    @Environment(TrailTheme.self) private var theme
    let message: String
    let symbol: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(theme.meadowText)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(theme.inset, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
    }
}

/// The user's own start stays. This offers a shorter day from a place closer to the sight.
struct CloserStartHint: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    let start: ResearchRouteStart
    let onPlan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(message, systemImage: "arrow.down.right.and.arrow.up.left")
                .font(.subheadline)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onPlan) {
                Text(isGerman ? "Ab \(place) planen" : "Plan from \(place)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.onToken)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(PlanningAccessibilityID.closerStart)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.inset, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var isGerman: Bool { languageController.language == .german }
    private var place: String { start.label(languageController.language) }
    private var message: String {
        guard let meters = start.thereAndBackMeters else {
            return isGerman ? "Kürzer ab \(place)." : "Shorter from \(place)."
        }
        let kilometers = Int((meters / 1_000).rounded())
        return isGerman ? "Kürzer ab \(place): etwa \(kilometers) km hin und zurück."
            : "Shorter from \(place): about \(kilometers) km there and back."
    }
}

/// How the route was made when nobody could read about it online. Nothing went wrong, so it stays quiet.
struct RouteOriginNote: View {
    let route: TrailRoute
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController

    var body: some View {
        Text(Self.words(for: route, language: languageController.language))
            .font(.footnote)
            .foregroundStyle(theme.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("route.origin")
    }

    static func words(for route: TrailRoute, language: AppLanguage) -> String {
        let service: String? = if case let .routed(evidence) = route.provenance { evidence.provider.displayName } else { nil }
        if language == .german {
            return "Weg und Orte kommen aus der Karte von OpenStreetMap" + (service.map { ", gemessen hat \($0)" } ?? "")
                + ". Öffnungszeiten und Sperrungen haben wir nicht im Internet nachgesehen."
        }
        return "The way and its places come from OpenStreetMap" + (service.map { ", measured by \($0)" } ?? "")
            + ". We have not looked up opening hours and closures online."
    }
}
