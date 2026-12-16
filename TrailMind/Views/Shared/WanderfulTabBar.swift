import SwiftUI

/// Wanderful's tab bar: Saved and Profile on the sides, Plan raised in the
/// middle. It keeps a tab bar's placement and behavior, and only restyles it.
struct WanderfulTabBar: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var scaledBarHeight: CGFloat = 58
    @Binding var selection: AppTab

    static let barHeight: CGFloat = 58
    static let humpRise: CGFloat = 20

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            sideTab(.saved, title: "Saved", icon: .saved)
            if dynamicTypeSize.isAccessibilitySize { sideTab(.plan, title: "Plan", icon: .plan) } else { planTab }
            sideTab(.profile, title: "Profile", icon: .profile)
        }
        .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 12 : 20)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 6 : 0)
        .frame(height: dynamicTypeSize.isAccessibilitySize ? nil : scaledBarHeight)
        .background {
            TabBarHumpShape(rise: Self.humpRise)
                .fill(theme.mint)
                .shadow(color: theme.cardShadow, radius: 12, y: -2)
                .overlay {
                    TabBarHumpShape(rise: Self.humpRise)
                        .stroke(theme.outline.opacity(0.18), lineWidth: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab bar")
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func sideTab(_ tab: AppTab, title: LocalizedStringKey, icon: WanderfulIcon) -> some View {
        let isSelected = selection == tab
        return Button {
            select(tab)
        } label: {
            VStack(spacing: 3) {
                WanderfulIconImage(icon, size: 25, style: isSelected ? .filled : .outline, relativeTo: .caption2)
                    .foregroundStyle(theme.inkSecondary)
                Text(title)
                    .font(.wanderfulTabLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(isSelected ? theme.meadowText : theme.inkSecondary)
            }
            // Keep persistent navigation compact. A long press shows the full
            // label at the user's preferred accessibility size.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer { Text(title) }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tab.\(tab)")
    }

    private var planTab: some View {
        let isSelected = selection == .plan
        return Button {
            select(.plan)
        } label: {
            VStack(spacing: 3) {
                WanderfulIconImage(.plan, size: 32, relativeTo: .caption2)
                    .frame(width: 62, height: 62)
                    .background(theme.meadow, in: Circle())
                    .overlay { Circle().stroke(theme.mint, lineWidth: 4) }
                    .shadow(color: theme.cardShadow.opacity(2), radius: 6, y: 3)
                    .padding(.top, -(Self.humpRise + 14))
                Text("Plan")
                    .font(.wanderfulTabLabel)
                    .foregroundStyle(isSelected ? theme.meadowText : theme.inkSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tab.plan")
    }

    private func select(_ tab: AppTab) {
        guard selection != tab else { return }
        if reduceMotion {
            selection = tab
        } else {
            withAnimation(.snappy(duration: 0.22)) { selection = tab }
        }
    }
}

/// A flat bar with a soft rise in the middle that cradles the Plan button.
struct TabBarHumpShape: Shape {
    var rise: CGFloat
    var halfWidth: CGFloat = 62

    func path(in rect: CGRect) -> Path {
        let top = rect.minY
        let mid = rect.midX
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: top))
        path.addLine(to: CGPoint(x: mid - halfWidth, y: top))
        path.addCurve(
            to: CGPoint(x: mid, y: top - rise),
            control1: CGPoint(x: mid - halfWidth * 0.5, y: top),
            control2: CGPoint(x: mid - halfWidth * 0.55, y: top - rise)
        )
        path.addCurve(
            to: CGPoint(x: mid + halfWidth, y: top),
            control1: CGPoint(x: mid + halfWidth * 0.55, y: top - rise),
            control2: CGPoint(x: mid + halfWidth * 0.5, y: top)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: top))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct WanderfulTabBarHiddenKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
