import SwiftUI

/// Shows what the AI understood from the request, so people can see their wish was heard
/// while the route is researched. Everything shown is the user's own request, restated.
struct IntentUnderstandingView: View {
    enum Style {
        /// Centered on the planning screen, replacing the quoted prompt.
        case planning
        /// Leading-aligned chips under the results header.
        case results
    }

    @Environment(AppLanguageController.self) private var languageController
    @Environment(TrailTheme.self) private var theme
    let understanding: IntentUnderstanding
    var style: Style = .planning

    var body: some View {
        VStack(alignment: style == .planning ? .center : .leading, spacing: 10) {
            if style == .planning {
                Label(isGerman ? "Verstanden" : "Understood", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.moss)
                if let summary = understanding.summary {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(theme.graphite)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if style == .results, !visibleChips.isEmpty {
                Text(isGerman ? "Angefragt · nicht bestätigt" : "Requested · not verified")
                    .font(.caption)
                    .foregroundStyle(theme.inkSecondary)
            }
            if !visibleChips.isEmpty {
                WrappingChipLayout(spacing: 6, alignment: style == .planning ? .center : .leading) {
                    ForEach(visibleChips) { chip in
                        Label(chip.title, systemImage: chip.symbol)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.forest)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(style == .results ? theme.sand.opacity(0.4) : theme.mossSoft.opacity(0.62), in: Capsule())
                            .overlay {
                                if style == .results {
                                    Capsule().stroke(theme.warning.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                }
                            }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: style == .planning ? .center : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier("planning.understanding")
    }

    private struct Chip: Identifiable {
        let title: String
        let symbol: String
        var id: String { symbol + title }
    }

    private var chips: [Chip] {
        understanding.companions.map { Chip(title: title(for: $0), symbol: symbol(for: $0)) }
            + understanding.mustVisitPlaces.map { Chip(title: $0, symbol: "mappin.and.ellipse") }
            + understanding.wishes.map { Chip(title: $0, symbol: "heart") }
    }

    /// The planning screen already restates everything in the summary; a few chips suffice.
    private var visibleChips: [Chip] {
        style == .planning ? Array(chips.prefix(4)) : chips
    }

    private var accessibilityLabel: String {
        var parts = [isGerman ? "Verstanden" : "Understood"]
        if style == .planning, let summary = understanding.summary { parts.append(summary) }
        parts += understanding.mustVisitPlaces.isEmpty ? [] : [(isGerman ? "Über: " : "Via: ") + understanding.mustVisitPlaces.joined(separator: ", ")]
        parts += understanding.companions.map(title(for:))
        parts += understanding.wishes
        if style == .results { parts.append(isGerman ? "Angefragt, nicht bestätigt" : "Requested, not verified") }
        return parts.joined(separator: ". ")
    }

    private var isGerman: Bool { languageController.language == .german }

    private func title(for companion: IntentUnderstanding.Companion) -> String {
        switch companion {
        case .children: isGerman ? "mit Kindern" : "with children"
        case .dog: isGerman ? "mit Hund" : "with a dog"
        case .seniors: isGerman ? "mit Älteren" : "with older companions"
        case .stroller: isGerman ? "mit Kinderwagen" : "with a stroller"
        case .wheelchair: isGerman ? "mit Rollstuhl" : "with a wheelchair"
        case .beginners: isGerman ? "für Einsteiger" : "for beginners"
        }
    }

    private func symbol(for companion: IntentUnderstanding.Companion) -> String {
        switch companion {
        case .children: "figure.and.child.holdinghands"
        case .dog: "dog"
        case .seniors: "figure.2"
        case .stroller: "stroller"
        case .wheelchair: "figure.roll"
        case .beginners: "leaf"
        }
    }
}

/// Places chips in rows and wraps them, so long wishes never truncate the whole set.
struct WrappingChipLayout: Layout {
    var spacing: CGFloat
    var alignment: HorizontalAlignment = .leading

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = alignment == .center ? bounds.minX + (bounds.width - row.width) / 2 : bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                let width = min(size.width, bounds.width)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: width, height: size.height))
                x += width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, width maximumWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let width = min(size.width, maximumWidth)
            let proposedWidth = current.indices.isEmpty ? width : current.width + spacing + width
            if !current.indices.isEmpty, proposedWidth > maximumWidth {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? width : current.width + spacing + width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
