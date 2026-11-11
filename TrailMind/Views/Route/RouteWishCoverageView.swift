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
                .foregroundStyle(theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .wanderfulCard()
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
                .foregroundStyle(item.isMet ? theme.meadowText : theme.inkSecondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(copy.wishTitle(item))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.ink)
                Text(copy.wishDetail(item))
                    .font(.caption)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(item.isMet ? theme.field : theme.sand, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            if !item.isMet {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(theme.warning, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.wishAccessibilityLabel(item))
        .accessibilityIdentifier("route.wish.\(item.id)")
    }
}
