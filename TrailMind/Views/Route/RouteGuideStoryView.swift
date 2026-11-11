import SwiftUI

/// "Unterwegs": the route told stop by stop, under "Deine Wünsche". Read-only and calm:
/// a small marker per step (start, numbered stop, finish) and the backend's sentences.
/// Open wishes and notes follow as quieter secondary text.
struct RouteGuideStoryView: View {
    @Environment(TrailTheme.self) private var theme
    let story: RouteGuideStory
    let copy: RouteLocalizedCopy

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: copy.guideSectionTitle, subtitle: copy.guideSectionSubtitle)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(story.sections.enumerated()), id: \.element) { index, section in
                    GuideStep(section: section, stopNumber: story.stopNumber(of: section), copy: copy)
                        .accessibilityIdentifier("route.guide.\(index)")
                }
            }
            Text(copy.guideFootnote(story))
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .wanderfulCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route.guide")
    }
}

private struct GuideStep: View {
    @Environment(TrailTheme.self) private var theme
    @ScaledMetric(relativeTo: .subheadline) private var markerSize: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let section: RouteGuideStory.Section
    let stopNumber: Int?
    let copy: RouteLocalizedCopy

    private var isRouteStep: Bool { [.start, .stop, .finish].contains(section.kind) }

    var body: some View {
        // At accessibility sizes the marker sits above the text so the sentence keeps the full width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            marker
                .frame(width: markerSize, height: markerSize)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            Text(section.text)
                .font(isRouteStep ? .body : .footnote)
                .foregroundStyle(isRouteStep ? theme.graphite : theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.guideAccessibilityPrefix(section, stopNumber: stopNumber) + ". " + section.text)
    }

    @ViewBuilder private var marker: some View {
        switch section.kind {
        case .stop:
            Text(stopNumber.map(String.init) ?? "·")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(theme.meadowText)
                .frame(width: markerSize, height: markerSize)
                .background(theme.mintSelected, in: Circle())
        default:
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isRouteStep ? theme.forest : theme.secondaryText)
        }
    }

    private var symbol: String {
        switch section.kind {
        case .start: "figure.hiking"
        case .finish: "flag.checkered"
        case .food: "fork.knife"
        case .open: "minus.circle"
        case .hints, .stop: "info.circle"
        }
    }
}
