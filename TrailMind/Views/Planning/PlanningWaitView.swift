import SwiftUI

/// While the planner works, Buddy walks ahead. The steps below are the planner's
/// real ones; nothing here pretends to know how long it still takes.
struct GeneratingRouteView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let planner: PlannerViewModel
    @State private var cheer = 0

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    scene(safeTop: proxy.safeAreaInsets.top)
                        .frame(minHeight: isLarge ? 300 : 340, maxHeight: .infinity)
                    panel
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                }
                .frame(minHeight: proxy.size.height + proxy.safeAreaInsets.top)
            }
            .ignoresSafeArea(edges: .top)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(alignment: .bottom) { WalkingLandscape.meadow.ignoresSafeArea() }
        .background { WalkingLandscape.sky.ignoresSafeArea() }
        .overlay(alignment: .topLeading) {
            FloatingIconButton(symbol: "xmark", label: "Cancel", identifier: PlanningAccessibilityID.cancel,
                               action: planner.cancelGeneration)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(PlanningAccessibilityID.loading)
    }

    // MARK: Buddy on the way

    private func scene(safeTop: CGFloat) -> some View {
        GeometryReader { proxy in
            let ground = proxy.size.height - 56
            let size = min(262, proxy.size.width * 0.65, max(110, (ground - safeTop) * (isLarge ? 0.8 : 0.56)))
            ZStack(alignment: .top) {
                WalkingLandscape(ground: ground)
                VStack(spacing: 6) {
                    // The steps below already say what happens.
                    if !isLarge {
                        SpeechBubble {
                            WalkingWords(stage: activeStage)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 48)
                        .accessibilityHidden(true)
                    }
                    BuddyView(pose: .walk, motion: .walking, cheer: cheer)
                        .frame(width: size, height: size / BuddyView.aspectRatio)
                        .contentShape(.rect)
                        .onTapGesture { cheer += 1 }
                        .sensoryFeedback(.impact(weight: .light), trigger: cheer)
                }
                // Buddy's boots end at 94 % of the drawing and stand on the path.
                .frame(height: ground + 40 + size * 0.02, alignment: .bottom)
            }
        }
    }

    // MARK: What the planner does

    private var panel: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isGerman ? "Deine Route entsteht" : "Planning your route")
                    .font(.wanderfulScreenTitle)
                    .foregroundStyle(theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(currentTitle)
                    .font(.body)
                    .foregroundStyle(theme.inkSecondary)
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("planning.currentStage")
            }
            steps
            VStack(alignment: .leading, spacing: 8) {
                Text(isGerman ? "„\(planner.prompt)“" : "“\(planner.prompt)”")
                    .font(.subheadline)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let understanding = planner.understanding, understanding.summary != nil {
                    DisclosureGroup {
                        IntentUnderstandingView(understanding: understanding, style: .results)
                            .padding(.top, 8)
                    } label: {
                        Text(isGerman ? "So habe ich dich verstanden" : "How I understood you")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.onToken)
                            .frame(minHeight: 44)
                    }
                    .tint(theme.onToken)
                }
                Text(isGerman ? "Start und Ziel suchen · Route auf kartierten Wegen berechnen" : planner.generationFooter)
                    .font(.footnote)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 40, style: .continuous)
                .fill(theme.panel)
                .shadow(color: .black.opacity(0.16), radius: 18, y: 6)
        }
    }

    private var steps: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            ForEach(planner.generationStages) { stage in
                PlanningStep(title: isLarge ? stageTitle(stage) : shortTitle(stage.stage), status: stage.status, isWide: isLarge)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(stageTitle(stage))
                    .accessibilityValue(statusLabel(stage.status))
                    .accessibilityIdentifier("planning.stage.\(stage.stage.rawValue)")
            }
        }
        .animation(.smooth(duration: 0.4), value: activeStage)
    }

    private var isGerman: Bool { languageController.language == .german }
    private var activeStage: PlannerViewModel.GenerationStage {
        planner.generationStages.first { $0.status == .active }?.stage ?? .understanding
    }
    private var currentTitle: String {
        planner.generationStages.first { $0.status == .active }.map(stageTitle)
            ?? (isGerman ? "Route wird vorbereitet" : "Preparing your route")
    }

    private func shortTitle(_ stage: PlannerViewModel.GenerationStage) -> String {
        switch stage {
        case .understanding: isGerman ? "Wunsch" : "Wish"
        case .locations: isGerman ? "Orte" : "Places"
        case .routing: isGerman ? "Wege" : "Paths"
        case .preparation: isGerman ? "Karte" : "Map"
        }
    }

    private func stageTitle(_ stage: PlannerViewModel.GenerationStageState) -> String {
        guard isGerman else { return stage.title }
        switch stage.stage {
        case .understanding: return "Deine Anfrage verstehen"
        case .locations: return "Start und Ziel finden"
        case .routing: return "Die Route berechnen"
        case .preparation: return "Karte und Routendetails vorbereiten"
        }
    }

    private func statusLabel(_ status: PlannerViewModel.GenerationStageStatus) -> String {
        switch status {
        case .completed: isGerman ? "Abgeschlossen" : "Completed"
        case .active: isGerman ? "In Bearbeitung" : "In progress"
        case .pending: isGerman ? "Ausstehend" : "Pending"
        case .failed: isGerman ? "Fehlgeschlagen" : "Failed"
        }
    }
}

/// One of the four real steps: a bar that fills when the step is done.
private struct PlanningStep: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let status: PlannerViewModel.GenerationStageStatus
    let isWide: Bool

    var body: some View {
        if isWide {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                mark
                label
            }
        } else {
            VStack(alignment: .leading, spacing: 7) {
                bar
                HStack(spacing: 4) {
                    if status == .completed { mark }
                    label.lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var label: some View {
        Text(title)
            .font(.system(.footnote, design: .rounded, weight: status == .active ? .bold : .semibold))
            .foregroundStyle(status == .pending ? theme.inkSecondary : theme.ink)
    }

    private var bar: some View {
        Capsule().fill(theme.tileLine)
            .frame(height: 12)
            .overlay(alignment: .leading) {
                switch status {
                case .completed: Capsule().fill(theme.sun)
                case .active: WalkingBar()
                case .failed: Capsule().fill(theme.change)
                case .pending: EmptyView()
                }
            }
            .clipShape(Capsule())
    }

    @ViewBuilder private var mark: some View {
        switch status {
        case .completed: Image(systemName: "checkmark.circle.fill").font(.footnote.weight(.bold)).foregroundStyle(theme.meadowText)
        case .active: Image(systemName: "figure.walk.circle.fill").font(.footnote.weight(.bold)).foregroundStyle(theme.meadowText)
        case .failed: Image(systemName: "exclamationmark.circle.fill").font(.footnote.weight(.bold)).foregroundStyle(theme.warning)
        case .pending: Image(systemName: "circle").font(.footnote.weight(.bold)).foregroundStyle(theme.inkSecondary)
        }
    }
}

/// A yellow piece that keeps walking through the running step. It shows work, not a percentage.
private struct WalkingBar: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely
    @State private var isAhead = false

    var body: some View {
        GeometryReader { proxy in
            let still = reduceMotion || !movesFreely
            Capsule().fill(theme.sun)
                .frame(width: proxy.size.width * (still ? 0.5 : 0.45))
                .offset(x: isAhead ? proxy.size.width : still ? 0 : -proxy.size.width * 0.45)
                .onAppear {
                    guard !still else { return }
                    withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: false)) { isAhead = true }
                }
        }
    }
}

/// What Buddy says on the way. Lines change with the real step, and now and then
/// within the long one.
private struct WalkingWords: View {
    let stage: PlannerViewModel.GenerationStage
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turn = 0

    var body: some View {
        let lines = lines
        Text(lines[turn % lines.count])
            .contentTransition(.opacity)
            .fixedSize(horizontal: false, vertical: true)
            .task(id: stage) {
                turn = 0
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(9))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : .smooth) { turn += 1 }
                }
            }
    }

    private var lines: [String] {
        let german = languageController.language == .german
        return switch stage {
        case .understanding: german ? ["Klingt gut! Ich lese deinen Wunsch."] : ["Sounds good! Reading your wish."]
        case .locations: german ? ["Ich schau, wo es losgeht."] : ["Looking up where we start."]
        case .routing: german
            ? ["Ich lauf schon mal vor!", "Ich vergleiche ein paar Wege.", "Gute Wege brauchen einen Moment.", "Trink schon mal einen Schluck."]
            : ["I’ll walk ahead!", "Comparing a few paths.", "Good paths take a moment.", "Have a sip of water."]
        case .preparation: german ? ["Ich zeichne dir die Karte."] : ["Drawing your map."]
        }
    }
}

/// Mountains, forest and near trees pass by at their own speed.
struct WalkingLandscape: View {
    let ground: CGFloat

    static let sky = LinearGradient(stops: [
        .init(color: Color("wf.walk.skyTop"), location: 0), .init(color: Color("wf.walk.skyBottom"), location: 0.5)
    ], startPoint: .top, endPoint: .bottom)
    static let meadow = Color("wf.walk.meadow")

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely

    var body: some View {
        GeometryReader { proxy in
            let moves = movesFreely && !reduceMotion
            ZStack(alignment: .topLeading) {
                Self.sky
                WalkingStrip(name: "wf.walk.far", seconds: 60, moves: moves).offset(y: ground - 324)
                WalkingStrip(name: "wf.walk.mid", seconds: 26, moves: moves).offset(y: ground - 292)
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color("wf.walk.grass"), Self.meadow], startPoint: .top, endPoint: .bottom)
                    Color("wf.walk.path").frame(height: 32).padding(.top, 22)
                }
                .frame(height: max(0, proxy.size.height - ground))
                .offset(y: ground)
                WalkingStrip(name: "wf.walk.near", seconds: 11, moves: moves).offset(y: ground - 286)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

private struct WalkingStrip: View {
    let name: String
    let seconds: Double
    let moves: Bool
    @State private var passes = false

    private static let width: CGFloat = 804

    var body: some View {
        HStack(spacing: 0) {
            Image(name).resizable().frame(width: Self.width, height: 300)
            Image(name).resizable().frame(width: Self.width, height: 300)
        }
        .offset(x: passes ? -Self.width : 0)
        .onAppear {
            guard moves else { return }
            withAnimation(.linear(duration: seconds).repeatForever(autoreverses: false)) { passes = true }
        }
        .frame(width: 0, height: 300, alignment: .topLeading)
    }
}
