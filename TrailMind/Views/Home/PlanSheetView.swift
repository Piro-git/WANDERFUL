import SwiftUI
import UIKit

/// The one place where a tour wish is put together: tap the words of a sentence, or
/// write and speak freely. Both end in the same request.
struct PlanSheetView: View {
    @Bindable var session: PlanSession
    /// Set while the tour is planned for an outing: its name and the day or days.
    var outing: String?
    let onPlan: (PlanSession.Request) -> Void
    let onClose: () -> Void

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @FocusState private var focus: PlanField?
    @ScaledMetric(relativeTo: .body) private var heightForPinnedConsent: CGFloat = 600
    @State private var voice: VoicePlanningModel
    @State private var locationService: any CurrentLocationProviding
    @State private var locationError: CurrentLocationError?
    /// Set while the start at the phone's position is being looked up.
    @State private var lookup: UUID?
    @State private var hasArrived = false
    /// Set when somebody would rather write than tap.
    @State private var opensKeyboard = false
    @State private var cheer = 0

    init(session: PlanSession, locationService: (any CurrentLocationProviding)? = nil, voiceService: (any VoicePlanningService)? = nil,
         outing: String? = nil,
         onPlan: @escaping (PlanSession.Request) -> Void, onClose: @escaping () -> Void) {
        self.session = session
        self.outing = outing
        self.onPlan = onPlan
        self.onClose = onClose
        _locationService = State(initialValue: locationService ?? CoreLocationCurrentLocationService())
        _voice = State(initialValue: VoicePlanningModel(service: voiceService ?? AppleSpeechVoicePlanningService(), initialPrompt: session.words, language: session.voiceLanguage))
    }

    private var language: AppLanguage { languageController.language }
    private var allowsOnlinePlanning: Bool { OnlinePlanningConsent.isGranted(storedVersion: consentVersion) }
    private var consent: OnlinePlanningConsentCopy { OnlinePlanningConsentCopy(language: language) }
    private var isTyping: Bool { focus != nil }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    var body: some View {
        GeometryReader { proxy in
            let hero = heroHeight(in: proxy.size)
            ZStack(alignment: .top) {
                LandscapeView(landscape: .morning, ground: (hasArrived ? hero : proxy.size.height * 0.56) + proxy.safeAreaInsets.top - 4)
                    .ignoresSafeArea()
                buddy(hero: hero, width: proxy.size.width)
                panel(height: proxy.size.height)
                    .padding(.top, hero)
                    .offset(y: hasArrived || reduceMotion ? 0 : proxy.size.height * 0.4)
                topBar
            }
        }
        .toolbar(.hidden, for: .navigationBar, .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(text("Done", "Fertig")) { focus = nil }
                    .accessibilityIdentifier("composer.keyboardDone")
            }
        }
        .task { await arrive() }
        .task(id: lookup) { await findStart() }
        .onChange(of: voice.prompt) { _, words in session.words = words }
        .onChange(of: session.words) { _, words in if voice.prompt != words { voice.prompt = words } }
        .onChange(of: voice.language) { _, language in session.voiceLanguage = language }
        // The text field is only there after the change, so the keyboard follows it.
        .onChange(of: session.mode) { _, mode in
            if mode == .words, opensKeyboard, !dynamicTypeSize.isAccessibilitySize { focus = .words }
            opensKeyboard = false
        }
        .onChange(of: allowsOnlinePlanning) { _, allowed in if !allowed { lookup = nil } }
        .onChange(of: voice.state) { old, new in announceListening(from: old, to: new) }
        .onChange(of: scenePhase) {
            guard scenePhase != .active, voice.state.isCapturing else { return }
            if voice.state == .listening { voice.stop() } else { voice.dismiss() }
        }
        .onDisappear { voice.dismiss(); lookup = nil }
        .accessibilityAction(.escape, close)
    }

    // MARK: Picture

    /// The landscape gives way to the keyboard and to large text.
    private func heroHeight(in size: CGSize) -> CGFloat {
        if isTyping || dynamicTypeSize.isAccessibilitySize || size.height < 560 { return 62 }
        return min(150, size.height * 0.19)
    }

    @ViewBuilder
    private func buddy(hero: CGFloat, width: CGFloat) -> some View {
        let small = hero < 100
        BuddyView(pose: .map, motion: .lively, cheer: cheer)
            .frame(width: small ? 74 : 162)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, small ? 24 : 26)
            .padding(.top, small ? hero - 66 : hero - 158)
            .opacity(dynamicTypeSize.isAccessibilitySize ? 0 : 1)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            FloatingIconButton(symbol: "xmark", label: "Close", identifier: "home.fromHere.close", action: close)
            modeSwitch
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    // MARK: Panel

    private func panel(height: CGFloat) -> some View {
        // The full permission text needs room; on small screens it scrolls with the form.
        let inlineAction = dynamicTypeSize.isAccessibilitySize || (!allowsOnlinePlanning && (isTyping || height < heightForPinnedConsent))
        return ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if dynamicTypeSize.isAccessibilitySize { kind }
                    if session.mode == .sentence { sentence } else { ownWords }
                    if let token = session.activeToken {
                        PlanTokenEditor(session: session, token: token, locationError: locationError, isLocating: lookup != nil, focus: $focus)
                            .id(token)
                            .transition(.opacity)
                    }
                    if !isTyping || focus == .words {
                        PlanWishTiles(isOn: isOn, toggle: toggle)
                            .disabled(voice.state.isCapturing)
                    }
                    if session.mode == .sentence, !isTyping {
                        Text(text("Tap a word to change it.", "Tipp auf ein Wort, um es zu ändern."))
                            .font(.subheadline)
                            .foregroundStyle(theme.inkSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    if session.startsHere, !isTyping {
                        Label(PlanCopy.locationNote(language: language), systemImage: "location.fill")
                            .font(.footnote)
                            .foregroundStyle(theme.inkSecondary)
                    }
                    if inlineAction { submitArea }
                    if allowsOnlinePlanning { OnlinePlanningStatusRow() } else { OnlinePlanningConsentCard() }
                }
                .padding(.horizontal, 20)
                .padding(.top, dynamicTypeSize.isAccessibilitySize ? 26 : 6)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: session.activeToken) { _, token in
                guard let token else { return }
                withAnimation(reduceMotion ? nil : .smooth) { scroll.scrollTo(token) }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                kind
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                    .background {
                        LinearGradient(stops: [.init(color: theme.panel, location: 0.9), .init(color: theme.panel.opacity(0), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !inlineAction {
                submitArea
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .padding(.bottom, 4)
                    .background {
                        LinearGradient(stops: [.init(color: theme.panel.opacity(0), location: 0), .init(color: theme.panel, location: 0.16)],
                                       startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea(edges: .bottom)
                    }
            }
        }
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous)
                .fill(theme.panel)
                .shadow(color: .black.opacity(0.1), radius: 14, y: -4)
                .ignoresSafeArea(edges: .bottom)
        }
        .clipShape(PanelClip())
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: session.activeToken)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: session.mode)
        .disabled(lookup != nil)
    }

    /// The most important choice stays in sight while everything else scrolls.
    private var kind: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let outing, !isTyping {
                Label(outing, systemImage: "backpack.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.changeText)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(outing)
                    .accessibilityIdentifier("plan.outing")
            }
            PlanKindPicker(session: session).disabled(voice.state.isCapturing)
        }
    }

    private var sentence: some View {
        PlanSentenceView(sentence: PlanSentence(draft: session.draft, language: language), activeToken: session.activeToken) { token in
            focus = nil
            session.activeToken = token
            focusField(for: token)
        }
    }

    // MARK: Own words

    private var ownWords: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !isTyping {
                Text(voice.state == .completed ? text("Is that right?", "Passt das so?") : text("Tell me about it", "Erzähl mal"))
                    .font(.wanderfulScreenTitle)
                    .foregroundStyle(theme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            ZStack(alignment: .topLeading) {
                if voice.prompt.isEmpty {
                    Text(text("A loop from your town, about 10 km, with views…", "Eine Runde ab deinem Ort, ca. 10 km, mit Aussicht…"))
                        .foregroundStyle(theme.inkSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextEditor(text: $voice.prompt)
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(theme.ink)
                    .tint(theme.selection)
                    .focused($focus, equals: .words)
                    .textInputAutocapitalization(.sentences)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Route request")
                    .accessibilityHint("Describe a start, destination or loop, plus distance or time.")
                    .accessibilityIdentifier(PlanningAccessibilityID.promptInput)
            }
            .font(.system(.title3, design: .rounded, weight: .semibold))
            .frame(minHeight: isTyping ? 76 : dynamicTypeSize.isAccessibilitySize ? 230 : 118)
            .padding(12)
            .background(theme.inset, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            // Below the text, so nothing moves away from under the words while they are written.
            PlanKindNote(session: session).disabled(voice.state.isCapturing)
            VoiceStatusRow(voice: voice)
            wordsChoices
        }
    }

    /// Shortcuts for what is easier to tap than to write.
    private var wordsChoices: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button { focus = nil; toggleHere() } label: {
                    choiceLabel(text("From here", "Ab hier"), symbol: "location.fill", isActive: false, isSet: session.startsHere)
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(session.startsHere ? .isSelected : [])
                .accessibilityIdentifier("plan.choice.start")
                choice(.date, session.draft.plannedStart.map { PlanSentence.dayWord(for: $0, language: language, now: .now).text.capitalizedFirst } ?? text("Day", "Tag"),
                       symbol: "calendar", isSet: session.draft.plannedStart != nil)
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
        .disabled(voice.state.isCapturing)
    }

    /// Like the wishes, the start here is written into the words and taken out of them again.
    private func toggleHere() {
        guard session.startsHere else { return togglePhrase(text("from here", "ab hier")) }
        let words = voice.prompt.replacingOccurrences(of: #",?\s*\b(?:ab hier|von hier(?: aus)?|from here|starting here|(?:ab|von) meinem Standort|from my location)\b"#,
                                                      with: "", options: [.regularExpression, .caseInsensitive])
        voice.prompt = words.trimmingCharacters(in: CharacterSet(charactersIn: ", "))
    }

    private func choice(_ token: PlanSentence.Token, _ title: String, symbol: String, isSet: Bool) -> some View {
        let isActive = session.activeToken == token
        return Button {
            focus = nil
            session.activeToken = isActive ? nil : token
        } label: {
            choiceLabel(title, symbol: symbol, isActive: isActive, isSet: isSet)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("plan.choice.\(token.identifier)")
    }

    private func choiceLabel(_ title: String, symbol: String, isActive: Bool, isSet: Bool) -> some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isActive ? .white : isSet ? theme.onToken : theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(isActive ? theme.selection : isSet ? theme.token : theme.inset, in: Capsule())
    }

    // MARK: Wishes

    private static let phrases: [(DesiredFeature?, english: String, german: String)] = [
        (.forest, "through forest", "durch den Wald"),
        (.water, "past water", "am Wasser vorbei"),
        (.viewpoint, "with views", "mit Aussicht"),
        (.quiet, "on quiet paths", "auf ruhigen Wegen"),
        (nil, "with a place to eat", "mit Einkehr")
    ]

    private func phrase(for wish: DesiredFeature?) -> String {
        let match = Self.phrases.first { $0.0 == wish }
        return (language == .german ? match?.german : match?.english) ?? ""
    }

    private func isOn(_ wish: DesiredFeature?) -> Bool {
        switch (session.mode, wish) {
        case let (.sentence, wish?): session.draft.wishes.contains(wish)
        case (.sentence, nil): session.draft.wantsFood
        case (.words, _): voice.prompt.localizedCaseInsensitiveContains(phrase(for: wish))
        }
    }

    private func toggle(_ wish: DesiredFeature?) {
        switch (session.mode, wish) {
        case let (.sentence, wish?): session.draft.toggleWish(wish)
        case (.sentence, nil): session.draft.wantsFood.toggle()
        case (.words, _): togglePhrase(phrase(for: wish))
        }
        cheer += 1
    }

    /// In free text a tile writes its wish into the words, and takes it out again.
    private func togglePhrase(_ phrase: String) {
        let current = voice.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = current.range(of: phrase, options: .caseInsensitive) {
            let before = current[..<range.lowerBound].trimmingCharacters(in: CharacterSet(charactersIn: ", "))
            let after = current[range.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: ", "))
            voice.prompt = [before, after].filter { !$0.isEmpty }.joined(separator: ", ")
        } else {
            voice.prompt = current.isEmpty ? phrase.capitalizedFirst : current + (current.hasSuffix(",") ? " " : ", ") + phrase
        }
    }

    // MARK: Switching and planning

    /// Always at the same place, so going back and forth is one tap each way.
    private var modeSwitch: some View {
        let isSentence = session.mode == .sentence
        return Button {
            focus = nil
            if isSentence { opensKeyboard = true; session.showWords(language: language) } else { voice.dismiss(); session.showSentence() }
        } label: {
            Label(isSentence ? text("Write instead", "Lieber schreiben") : text("Tap instead", "Lieber antippen"),
                  systemImage: isSentence ? "pencil.line" : "hand.tap.fill")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.ink)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(lookup != nil)
        .accessibilityIdentifier("plan.switchMode")
    }

    private var submitArea: some View {
        VStack(spacing: 10) {
            if !allowsOnlinePlanning {
                OnlinePlanningSubmitDisclosure(copy: consent)
                    .accessibilityIdentifier("home.example.disclosure")
            }
            HStack(spacing: 12) {
                VoiceButton(voice: voice) {
                    focus = nil
                    session.activeToken = nil
                    session.mode = .words
                    Task { await voice.start() }
                }
                ComposerBuildButton(
                    title: lookup != nil ? text("Finding your start", "Start wird gesucht") : allowsOnlinePlanning ? consent.build : consent.allowAndBuild,
                    isEnabled: session.canSubmit && !voice.state.isCapturing && lookup == nil,
                    isWorking: lookup != nil,
                    action: submit
                )
                .accessibilityHint(allowsOnlinePlanning ? "" : consent.allowAndBuildHint)
                .accessibilityIdentifier(PlanningAccessibilityID.submit)
            }
        }
    }

    private func submit() {
        focus = nil
        if session.mode == .sentence, session.draft.needsPlace {
            session.activeToken = .start
            focusField(for: .start)
            return
        }
        guard session.canSubmit else { return }
        // Tapping "Allow & plan route" is the explicit, one-time permission.
        if !allowsOnlinePlanning { consentVersion = OnlinePlanningConsent.currentVersion }
        voice.dismiss()
        locationError = nil
        if session.startsHere { lookup = UUID() } else { onPlan(session.request(here: nil, language: language)) }
    }

    private func findStart() async {
        guard let id = lookup else { return }
        do {
            let start = try await locationService.currentStart()
            try Task.checkCancellation()
            guard lookup == id, OnlinePlanningConsent.isGranted() else { return }
            onPlan(session.request(here: start, language: language))
            lookup = nil
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, lookup == id else { return }
            locationError = (error as? CurrentLocationError) ?? .unavailable
            lookup = nil
            // The message stands next to the place, which only the sentence shows.
            if session.mode == .words { session.showSentence() }
            session.activeToken = .start
        }
    }

    private func close() {
        lookup = nil
        voice.dismiss()
        focus = nil
        onClose()
    }

    private func arrive() async {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { hasArrived = true }
        if session.startsListening {
            session.startsListening = false
            await voice.start()
        } else if session.mode == .words {
            if !dynamicTypeSize.isAccessibilitySize { focus = .words }
        } else {
            focusField(for: session.activeToken)
        }
    }

    /// Opens the keyboard only for words that have to be typed.
    private func focusField(for token: PlanSentence.Token?) {
        guard !dynamicTypeSize.isAccessibilitySize else { return }
        switch token {
        case .start where session.draft.needsPlace: focus = .start
        default: break
        }
    }

    private func announceListening(from old: VoicePlanningState, to new: VoicePlanningState) {
        if old != .listening, new == .listening {
            AccessibilityNotification.Announcement(text("Listening started", "Aufnahme gestartet")).post()
        } else if old == .listening, new != .listening {
            AccessibilityNotification.Announcement(text("Listening stopped", "Aufnahme beendet")).post()
        }
    }
}

/// Rounded on top, open below, so the form reaches the screen's edge.
private struct PanelClip: Shape {
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40, style: .continuous)
            .path(in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + 200))
    }
}

/// The sentence itself, wrapped word by word.
struct PlanSentenceView: View {
    let sentence: PlanSentence
    let activeToken: PlanSentence.Token?
    let onTap: (PlanSentence.Token) -> Void

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        WrappingChipLayout(spacing: 8) {
            ForEach(sentence.units) { unit in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    if !unit.lead.isEmpty { Text(unit.lead) }
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        if unit.isPlain { Text(unit.word).contentTransition(.numericText()) } else { word(unit) }
                        if !unit.trail.isEmpty { Text(unit.trail).accessibilityHidden(true) }
                    }
                }
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            Button { onTap(.more) } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(activeToken == .more ? .white : theme.onToken)
                    .frame(width: 40, height: 40)
                    .background(activeToken == .more ? theme.selection : theme.token, in: Circle())
                    .contentShape(.circle.inset(by: -3))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(languageController.language == .german ? "Eigenen Wunsch ergänzen" : "Add your own wish")
            .accessibilityIdentifier("plan.token.more")
        }
        .font(.system(.title, design: .rounded, weight: .heavy))
        .foregroundStyle(theme.ink)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: sentence.plainText)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(sentence.plainText)
    }

    private func word(_ unit: PlanSentence.Unit) -> some View {
        let isActive = activeToken == unit.token
        return Button { onTap(unit.token) } label: {
            Text(unit.word)
                .lineLimit(1)
                .foregroundStyle(isActive ? .white : theme.onToken)
                .contentTransition(.numericText())
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(isActive ? theme.selection : theme.token, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay {
                    if unit.isOpen, !isActive {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(theme.tokenLine, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
                }
                .contentShape(.rect.inset(by: -4))
        }
        .buttonStyle(PressableStyle(scale: 0.95))
        .accessibilityHint(languageController.language == .german ? "Ändern" : "Change")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("plan.token.\(unit.id)")
    }
}

/// Wishes with their drawings. The fifth looks in from the side, so the row reads as a row.
struct PlanWishTiles: View {
    let isOn: (DesiredFeature?) -> Bool
    let toggle: (DesiredFeature?) -> Void

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController

    private struct Tile: Identifiable {
        let wish: DesiredFeature?
        let item: WanderfulItemImage.Item
        var id: String { wish?.rawValue ?? "food" }
    }
    private static let tiles = [Tile(wish: .forest, item: .wood), Tile(wish: .water, item: .water), Tile(wish: .viewpoint, item: .view),
                                Tile(wish: .quiet, item: .quiet), Tile(wish: nil, item: .pot)]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Self.tiles) { tile in
                    let on = isOn(tile.wish)
                    Button { toggle(tile.wish) } label: {
                        VStack(spacing: 4) {
                            WanderfulItemImage(tile.item, size: 42)
                            Text(title(tile.wish))
                                .font(.system(.footnote, design: .rounded, weight: .bold))
                                .fixedSize()
                        }
                        .padding(.horizontal, 6)
                        .frame(minWidth: 82, minHeight: 88)
                    }
                    .buttonStyle(LipTileStyle(isOn: on))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("composer.wish.\(tile.id)")
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(languageController.language == .german ? "Wünsche" : "Wishes")
    }

    private func title(_ wish: DesiredFeature?) -> String {
        guard let wish else { return languageController.language == .german ? "Einkehr" : "Food stop" }
        return PlanSentence.word(for: wish, language: languageController.language).capitalizedFirst
    }
}
