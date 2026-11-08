import SwiftUI

/// "Deine Wünsche": one calm row per explicit wish, met or open, with a short reason.
/// The state is carried by symbol shape and text, never by color alone.
struct RouteWishCoverageView: View {
    @Environment(TrailTheme.self) private var theme
    let coverage: RouteWishCoverage
    let copy: RouteLocalizedCopy

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: copy.wishSectionTitle, subtitle: copy.wishSectionSubtitle)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(coverage.items) { item in
                    WishRow(item: item, copy: copy)
                }
            }
            Text(copy.wishSectionFootnote)
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .trailCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route.wishes")
    }
}

private struct WishRow: View {
    @Environment(TrailTheme.self) private var theme
    let item: RouteWishCoverage.Item
    let copy: RouteLocalizedCopy

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: item.isMet ? "checkmark.circle.fill" : "minus.circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(item.isMet ? theme.forest : theme.secondaryText)
            VStack(alignment: .leading, spacing: 2) {
                Text(copy.wishTitle(item))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.graphite)
                Text(copy.wishDetail(item))
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.wishAccessibilityLabel(item))
        .accessibilityIdentifier("route.wish.\(item.id)")
    }
}
