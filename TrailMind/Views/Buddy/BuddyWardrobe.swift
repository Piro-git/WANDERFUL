import SwiftUI

/// Dressing Trail Buddy: finished looks first, then each part on its own.
/// Used in onboarding and in Profile.
struct BuddyWardrobe: View {
    @Binding var look: BuddyLook
    var stageHeight: CGFloat = 214

    enum Rack: String, CaseIterable, Identifiable {
        case looks, color, headwear, outfit, companion
        var id: Self { self }
    }

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var rack: Rack
    @State private var cheer = 0

    init(look: Binding<BuddyLook>, stageHeight: CGFloat = 214, rack: Rack = .looks) {
        _look = look
        self.stageHeight = stageHeight
        _rack = State(initialValue: rack)
    }

    private var language: AppLanguage { languageController.language }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    var body: some View {
        VStack(spacing: 14) {
            stage
            racks
            LazyVGrid(columns: columns, spacing: 10) { options }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title(rack))
        }
        .onChange(of: look) { _, _ in cheer += 1 }
    }

    // MARK: Stage

    private var stage: some View {
        BuddyView(look: look, motion: .lively, cheer: cheer)
            .padding(.top, 14)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity)
            .frame(height: stageHeight)
            .contentShape(.rect)
            .onTapGesture { cheer += 1 }
            .background { LandscapeView(landscape: .morning, ground: stageHeight - 26) }
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
            .overlay(alignment: .topTrailing) {
                FloatingIconButton(symbol: "shuffle", label: "Surprise me", identifier: "buddy.shuffle", action: shuffle)
                    .padding(10)
            }
            .overlay {
                // The figure itself is decorative; this says what it wears.
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel(text("Your Buddy", "Dein Buddy"))
                    .accessibilityValue(description)
                    .accessibilityIdentifier("buddy.stage")
                    .allowsHitTesting(false)
            }
    }

    private var description: String {
        [look.color.title(language), look.headwear?.title(language), look.outfit?.title(language), look.companion?.title(language)]
            .compactMap(\.self).joined(separator: ", ")
    }

    private func shuffle() {
        var next = look
        while next == look {
            next = BuddyLook(color: .allCases.randomElement() ?? .meadow, headwear: (BuddyHeadwear.allCases + [nil]).randomElement() ?? nil,
                             outfit: (BuddyOutfit.allCases + [nil]).randomElement() ?? nil, companion: (BuddyCompanion.allCases + [nil]).randomElement() ?? nil)
        }
        look = next
    }

    // MARK: Racks

    private func title(_ rack: Rack) -> String {
        switch rack {
        case .looks: text("Looks", "Looks")
        case .color: text("Colour", "Farbe")
        case .headwear: text("Head", "Kopf")
        case .outfit: text("Outfit", "Outfit")
        case .companion: text("Friend", "Freund")
        }
    }

    @ViewBuilder private var racks: some View {
        let picker = Picker(text("Part", "Teil"), selection: $rack) {
            ForEach(Rack.allCases) { Text(title($0)).tag($0) }
        }
        .accessibilityIdentifier("buddy.rack")
        if dynamicTypeSize.isAccessibilitySize {
            picker.pickerStyle(.menu).tint(theme.meadowText).frame(maxWidth: .infinity, minHeight: 44)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 2 : rack == .looks || rack == .color ? 4 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: count)
    }

    @ViewBuilder private var options: some View {
        switch rack {
        case .looks:
            ForEach(BuddyPreset.allCases) { preset in
                tile(preset.title(language), id: preset.rawValue, isOn: look == preset.look) { BuddyPortrait(look: preset.look) } action: { look = preset.look }
            }
        case .color:
            ForEach(BuddyColor.allCases) { color in
                tile(color.title(language), id: color.rawValue, isOn: look.color == color) { BuddyPortrait(look: BuddyLook(color: color)) } action: { look.color = color }
            }
        case .headwear:
            ForEach(BuddyHeadwear.allCases) { item in
                tile(item.title(language), id: item.rawValue, isOn: look.headwear == item) { BuddyPortrait(look: BuddyLook(color: look.color, headwear: item)) } action: { look.headwear = item }
            }
            none(isOn: look.headwear == nil) { look.headwear = nil }
        case .outfit:
            ForEach(BuddyOutfit.allCases) { item in
                tile(item.title(language), id: item.rawValue, isOn: look.outfit == item) { BuddyPortrait(look: BuddyLook(color: look.color, outfit: item)) } action: { look.outfit = item }
            }
            none(isOn: look.outfit == nil) { look.outfit = nil }
        case .companion:
            ForEach(BuddyCompanion.allCases) { item in
                tile(item.title(language), id: item.rawValue, isOn: look.companion == item) { BuddyCompanionPicture(companion: item) } action: { look.companion = item }
            }
            none(isOn: look.companion == nil) { look.companion = nil }
        }
    }

    private func none(isOn: Bool, action: @escaping () -> Void) -> some View {
        tile(text("None", "Ohne"), id: "none", isOn: isOn) {
            Image(systemName: "circle.slash").font(.title2.weight(.semibold)).foregroundStyle(theme.inkSecondary)
        } action: { action() }
    }

    private func tile(_ title: String, id: String, isOn: Bool, @ViewBuilder picture: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                picture().frame(height: 58)
                Text(title)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(LipTileStyle(isOn: isOn, cornerRadius: 18))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("buddy.option." + id)
    }
}

/// One of Buddy's friends on their own.
private struct BuddyCompanionPicture: View {
    let companion: BuddyCompanion

    var body: some View {
        let art = BuddyArt.shared
        BuddyShapes(key: "friend/" + companion.rawValue, shapes: art.poses[BuddyPose.wave.rawValue]?.friends[companion.rawValue] ?? [],
                    dye: art.dye(.meadow), box: box)
            .equatable()
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }

    /// Where the friend sits in the waving picture.
    private var box: CGRect {
        switch companion {
        case .bird, .butterfly: CGRect(x: 161, y: 24, width: 48, height: 48)
        case .dog, .marmot, .hedgehog: CGRect(x: -10, y: 152, width: 54, height: 54)
        }
    }
}

/// Buddy's wardrobe on its own page, from Profile.
struct BuddyWardrobeSheet: View {
    @Environment(BuddyLookStore.self) private var buddy: BuddyLookStore?
    @Environment(TrailTheme.self) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if let buddy {
                    BuddyWardrobe(look: Binding(get: { buddy.look }, set: { buddy.choose($0) }), stageHeight: 260)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background { theme.meadowPage.ignoresSafeArea() }
            .navigationTitle("Your Buddy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { dismiss() }.accessibilityIdentifier("buddy.done")
                }
            }
        }
        .tint(theme.meadowText)
    }
}

#Preview("Wardrobe") {
    BuddyWardrobeSheet()
        .environment(BuddyLookStore(defaults: UserDefaults(suiteName: "preview.buddy") ?? .standard))
        .environment(TrailTheme())
        .environment(AppLanguageController())
}
