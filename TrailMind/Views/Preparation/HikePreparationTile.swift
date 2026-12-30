import SwiftUI

/// The route page's packing tile: sage green that deepens as items get packed,
/// with a check once everything is in the bag. Opens the screen before the start.
struct HikePreparationTile: View {
    let input: PreparationInput
    let title: String
    var wide = false
    let onOpen: () -> Void
    @State private var progress: (packed: Int, total: Int)?
    @State private var loadFailed = false

    private var fraction: Double {
        guard let progress, progress.total > 0 else { return 0 }
        return min(1, Double(progress.packed) / Double(progress.total))
    }
    private var isComplete: Bool { (progress?.total ?? 0) > 0 && fraction >= 1 }

    var body: some View {
        Button(action: onOpen) {
            Group {
                if wide {
                    HStack(spacing: 14) {
                        backpack
                        VStack(alignment: .leading, spacing: 6) { labels; bar }
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).accessibilityHidden(true)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top) {
                            Text(title.uppercased()).font(.caption2.weight(.heavy)).tracking(0.6)
                            Spacer(minLength: 4)
                            backpack
                        }
                        Spacer(minLength: 2)
                        status
                        bar
                    }
                }
            }
            .foregroundStyle(isComplete ? .white : WanderfulSticker.ink)
            .frame(maxWidth: .infinity, minHeight: wide ? nil : 112, alignment: .topLeading)
            .padding(13)
            .wanderfulSticker(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onChange(of: input, initial: true) { refresh() }
        // Packing happens on another screen.
        .onAppear(perform: refresh)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route.preparation")
    }

    /// Sage at the start, forest green when everything is packed.
    private var colors: [Color] {
        let start = (r: 0.89, g: 0.96, b: 0.92), end = (r: 0.18, g: 0.43, b: 0.30)
        let t = isComplete ? 1 : fraction * 0.45
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        let top = Color(red: mix(start.r, end.r), green: mix(start.g, end.g), blue: mix(start.b, end.b))
        let bottom = Color(red: mix(0.75, end.r - 0.04), green: mix(0.89, end.g - 0.06), blue: mix(0.80, end.b - 0.04))
        return [top, bottom]
    }

    private var backpack: some View {
        Image(systemName: isComplete ? "checkmark.circle.fill" : "backpack.fill")
            .font(.title2.weight(.semibold))
            .foregroundStyle(isComplete ? .white : WanderfulSticker.forest)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var labels: some View {
        Text(title.uppercased()).font(.caption2.weight(.heavy)).tracking(0.6)
        status
    }

    @ViewBuilder private var status: some View {
        Group {
            if loadFailed { Text("Open to review your saved list.") }
            else if let progress, progress.total > 0 { Text("\(progress.packed) of \(progress.total) packed") }
            else { Text("Your list & departure checks") }
        }
        .font(.system(.subheadline, design: .rounded, weight: .heavy))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var bar: some View {
        Capsule()
            .fill(WanderfulSticker.ink.opacity(0.14))
            .frame(height: 8)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(isComplete ? WanderfulSticker.sun : WanderfulSticker.forest)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }

    private func refresh() {
        progress = PreparationStore().progress(for: input)
        loadFailed = progress == nil
    }
}
