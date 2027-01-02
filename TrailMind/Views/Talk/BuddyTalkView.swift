import SwiftUI

/// Talking a bigger tour over with Buddy. What both agreed on stays on top, one question is
/// open at a time, and the tours that were really calculated lie in the same talk.
struct BuddyTalkView: View {
    let talk: BuddyTalkModel
    /// The trip this is about.
    let outing: Outing?
    /// The picked tour already is the one in the trip.
    var isTaken = false
    let onShowMap: (TrailRoute) -> Void
    let onClose: () -> Void

    @State private var voice: VoicePlanningModel
    @State private var asksToStartOver = false
    @State private var stages: [UUID: [HikingStage]] = [:]
    @FocusState private var isWriting: Bool
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    init(talk: BuddyTalkModel, outing: Outing?, isTaken: Bool = false, language: AppLanguage, voiceService: (any VoicePlanningService)? = nil,
         onShowMap: @escaping (TrailRoute) -> Void, onClose: @escaping () -> Void) {
        self.talk = talk
        self.outing = outing
        self.isTaken = isTaken
        self.onShowMap = onShowMap
        self.onClose = onClose
        _voice = State(initialValue: VoicePlanningModel(service: voiceService ?? AppleSpeechVoicePlanningService(),
                                                        language: language == .german ? .german : .english))
    }

    private var language: AppLanguage { languageController.language }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }
    private var lines: [BuddyTalk.Line] { talk.current?.lines ?? [] }
    private var hasBegun: Bool { talk.current?.hasBegun == true }
    private var plan: TalkPlan { talk.current?.plan ?? TalkPlan() }

    var body: some View {
        VStack(spacing: 0) {
            header
            conversation
            bottom
        }
        .background(theme.meadowPage.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("talk.page")
        .confirmationDialog(text("Start over?", "Neu anfangen?"), isPresented: $asksToStartOver, titleVisibility: .visible) {
            Button(text("Forget this talk", "Gespräch vergessen"), role: .destructive) { talk.startOver(outing) }
        } message: {
            Text(text("What you agreed on is gone. Tours in your trip stay.", "Was ihr besprochen habt, ist dann weg. Touren im Ausflug bleiben."))
        }
        .sheet(isPresented: Binding(get: { talk.needsPermission }, set: { talk.needsPermission = $0 }), onDismiss: talk.permissionClosed) {
            OnlinePlanningPermissionSheet(onAllow: talk.continueAfterPermission)
        }
        .onChange(of: lines.last?.id) {
            if let line = lines.last, line.from == .buddy { AccessibilityNotification.Announcement(line.all).post() }
        }
        .task(id: talk.routes.map(\.stagesID)) { stages = Dictionary(talk.routes.map { ($0.id, HikingStage.of($0)) }) { first, _ in first } }
        .onChange(of: scenePhase) { _, phase in if phase != .active, voice.state == .listening { voice.stop() } }
        .onDisappear { voice.dismiss() }
    }

    // MARK: What is agreed

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                roundButton("xmark", label: text("Close", "Schließen"), identifier: "talk.close", action: onClose)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.wanderfulCardTitle)
                        .foregroundStyle(theme.ink)
                        .lineLimit(isLarge ? 3 : 1)
                        .accessibilityAddTraits(.isHeader)
                    // Always in sight, not only before the first sentence.
                    Text(text("Buddy is an AI and can be wrong", "Buddy ist eine KI und kann sich irren"))
                        .font(.footnote)
                        .foregroundStyle(theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("talk.ai")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if hasBegun {
                    Menu {
                        if plan.hasPlace, !talk.isBusy {
                            Button(text("Plan it now", "Jetzt planen"), systemImage: "map") { talk.planNow() }
                        }
                        Button(text("Start over", "Neu anfangen"), systemImage: "arrow.counterclockwise", role: .destructive) { asksToStartOver = true }
                    } label: { roundLabel("ellipsis") }
                    .accessibilityLabel(text("More", "Mehr"))
                    .accessibilityIdentifier("talk.more")
                }
            }
            let facts = plan.facts(language)
            if !facts.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(facts) { fact in
                            Label(fact.text, systemImage: fact.symbol)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(theme.onToken)
                                .lineLimit(1)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(theme.token, in: Capsule())
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -16)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text("Agreed so far: ", "Bisher besprochen: ") + facts.map(\.text).joined(separator: ", "))
                .accessibilityIdentifier("talk.facts")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        // The header never scrolls away. Grown without an end it would leave no room for the talk.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: plan)
    }

    private var title: String {
        if let outing { return outing.title }
        return plan.title.isEmpty ? text("Your big tour", "Deine große Tour") : plan.title
    }

    private func roundLabel(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(theme.ink)
            .frame(width: 44, height: 44)
            .background(theme.panel, in: Circle())
            .contentShape(.circle)
    }

    private func roundButton(_ symbol: String, label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { roundLabel(symbol) }
            .buttonStyle(PressableStyle(scale: 0.92))
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
    }

    // MARK: What was said

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !hasBegun { greeting }
                    ForEach(lines) { line in
                        bubble(line)
                        if line.id == talk.routesAfter { tours }
                    }
                    if !lines.contains(where: { $0.id == talk.routesAfter }) { tours }
                    if talk.isBusy { thinking }
                    if let problem = talk.problem { trouble(problem) }
                    if !talk.isBusy, talk.problem == nil { answers }
                    Color.clear.frame(height: 1).id(Self.end)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .defaultScrollAnchor(hasBegun ? .bottom : .top, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: [lines.count, talk.isBusy ? 1 : 0, talk.problem == nil ? 0 : 1, talk.routes.count]) {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { proxy.scrollTo(Self.end, anchor: .bottom) }
            }
        }
    }

    private static let end = "talk.end"

    private var greeting: some View {
        VStack(spacing: 6) {
            SpeechBubble {
                Text(hello)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("talk.greeting")
            }
            BuddyView(pose: .wave, motion: .lively).frame(height: isLarge ? 100 : 160)
            Text(text("Length and paths are only certain once the tour is planned.", "Länge und Wege stehen erst fest, wenn die Tour geplant ist."))
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var hello: String {
        guard outing != nil else {
            return text("Tell me about your tour: where to, how long, who comes along? I’ll ask if something is missing.",
                        "Erzähl mir von deiner Tour: Wohin, wie lange, wer kommt mit? Wenn mir was fehlt, frag ich nach.")
        }
        if let route = talk.chosen {
            let distance = RouteDisplayFormat.distance(kilometers: route.distanceKilometers, language: language)
            return text("You already have a tour of \(distance). What should be different?", "Ihr habt schon eine Tour mit \(distance). Was soll anders sein?")
        }
        return plan.hasPlace ? text("\(plan.area) it is! What should make this tour special?", "\(plan.area), schön! Was soll die Tour besonders machen?")
            : text("Where would you like to go, and what should make it special?", "Wohin soll es gehen, und was soll die Tour besonders machen?")
    }

    private func bubble(_ line: BuddyTalk.Line) -> some View {
        let isBuddy = line.from == .buddy
        return HStack(alignment: .bottom, spacing: 8) {
            if isBuddy, !isLarge { BuddyAvatar(size: 34, background: theme.token) }
            VStack(alignment: .leading, spacing: 6) {
                if !line.text.isEmpty { Text(line.text) }
                if let question = line.question { Text(question).fontWeight(.bold) }
            }
            .font(.body)
            .foregroundStyle(isBuddy ? theme.ink : .white)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background(isBuddy ? theme.panel : theme.selection, in: Self.shape(isBuddy: isBuddy))
            .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: isBuddy ? .leading : .trailing)
        .padding(isBuddy ? .trailing : .leading, isLarge ? 12 : 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((isBuddy ? "Buddy: " : text("You: ", "Du: ")) + line.all)
        .accessibilityIdentifier(isBuddy ? "talk.buddy" : "talk.person")
    }

    private static func shape(isBuddy: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: isBuddy ? 7 : 22, bottomTrailingRadius: isBuddy ? 22 : 7, topTrailingRadius: 22, style: .continuous)
    }

    private var thinking: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !isLarge { BuddyAvatar(size: 34, background: theme.token) }
            HStack(spacing: 10) {
                if talk.isChanging { Text(text("Looking for a good way …", "Ich such dir einen guten Weg …")) }
                Image(systemName: "ellipsis")
                    .font(.title3.weight(.bold))
                    .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
            }
            .foregroundStyle(theme.inkSecondary)
            .padding(.horizontal, 15)
            .frame(minHeight: 42)
            .background(theme.panel, in: Self.shape(isBuddy: true))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(talk.isChanging ? text("Buddy is looking for a way", "Buddy sucht einen Weg") : text("Buddy is thinking", "Buddy überlegt"))
        .accessibilityIdentifier("talk.thinking")
    }

    private func trouble(_ problem: BuddyTalkModel.Problem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(words(for: problem))
            if problem != .resting {
                troubleButton(problem == .notAllowed ? text("Show permission", "Erlaubnis ansehen") : text("Try again", "Noch mal versuchen")) { talk.retry() }
                    .accessibilityIdentifier("talk.retry")
            } else if plan.hasPlace, talk.routes.isEmpty {
                troubleButton(text("Plan it now", "Jetzt planen")) { talk.planNow() }
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 15)
        .padding(.top, 11)
        .padding(.bottom, problem == .resting && (!plan.hasPlace || !talk.routes.isEmpty) ? 11 : 2)
        .background(theme.panel, in: Self.shape(isBuddy: true))
        .padding(.leading, isLarge ? 0 : 42)
    }

    private func troubleButton(_ words: String, action: @escaping () -> Void) -> some View {
        Button(words, action: action)
            .fontWeight(.bold)
            .foregroundStyle(theme.meadowText)
            .frame(minHeight: 44)
    }

    private func words(for problem: BuddyTalkModel.Problem) -> String {
        switch problem {
        case .offline: text("I can’t get online right now.", "Ich komme gerade nicht ins Netz.")
        case .busy: text("A lot is going on right now. Try again in a minute.", "Gerade ist viel los. Versuch es in einer Minute noch mal.")
        case .resting: text("I can’t talk any more today. Planning still works.", "Reden geht heute nicht mehr, planen schon.")
        case .failed: text("I didn’t catch that. Nothing is lost.", "Das kam bei mir nicht an. Es ist nichts verloren.")
        case .notAllowed: text("I need your permission for online planning to answer.", "Zum Antworten brauche ich deine Erlaubnis für die Online-Planung.")
        }
    }

    // MARK: Answers to tap

    private var shownAnswers: [String] {
        guard hasBegun else {
            if !talk.routes.isEmpty {
                return [text("What do you think of it?", "Was hältst du davon?"), text("Shorter days", "Kürzere Tage"), text("More woods", "Mehr Wald")]
            }
            return outing == nil
                ? [text("A weekend with friends", "Ein Wochenende mit Freunden"), text("Three days from place to place", "Drei Tage von Ort zu Ort"), text("I don’t know where yet", "Ich weiß noch nicht, wohin")]
                : [text("Water and rocks", "Wasser und Felsen"), text("Keep it easy-going", "Gemütlich bleiben"), text("What would you do?", "Was würdest du machen?")]
        }
        return talk.current?.answers ?? []
    }

    @ViewBuilder private var answers: some View {
        // About a single finished tour there is nothing left to decide for somebody else.
        let asks = lines.last?.question != nil && talk.routes.count != 1
        if !shownAnswers.isEmpty || asks {
            WrappingChipLayout(spacing: 8, alignment: hasBegun ? .leading : .center) {
                ForEach(shownAnswers, id: \.self) { answer in chip(answer, isQuiet: false) { talk.say(answer) } }
                if asks { chip(text("You decide", "Entscheide du"), isQuiet: true) { talk.letBuddyDecide() }.accessibilityIdentifier("talk.decide") }
            }
            .padding(.leading, isLarge || !hasBegun ? 0 : 42)
            .padding(.top, 2)
        }
    }

    private func chip(_ words: String, isQuiet: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(words)
                .font(.system(.callout, weight: .semibold))
                .foregroundStyle(isQuiet ? theme.onToken : theme.ink)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(isQuiet ? theme.token : theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay { if !isQuiet { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(theme.tokenLine, lineWidth: 1.5) } }
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: The calculated tours

    @ViewBuilder private var tours: some View {
        if !talk.routes.isEmpty {
            VStack(spacing: 8) {
                ForEach(Array(talk.routes.enumerated()), id: \.element.id) { index, route in
                    BuddyTalkTour(route: route, number: talk.routes.count > 1 ? index + 1 : nil, stages: stages[route.id] ?? [],
                                  isChosen: talk.routes.count > 1 ? talk.chosen?.id == route.id : nil) { talk.choose(route.id) }
                }
            }
            .padding(.leading, isLarge ? 0 : 42)
        }
    }

    // MARK: Writing, and the one next step

    private var bottom: some View {
        VStack(spacing: 10) {
            if !isWriting || talk.routes.isEmpty { nextStep }
            SpokenField(voice: voice, placeholder: hasBegun ? text("Or just write", "Oder schreib einfach") : text("Tell Buddy", "Erzähl es Buddy"),
                        sendLabel: text("Send", "Senden"), identifier: "talk", isBusy: talk.isBusy, isWriting: $isWriting, onSend: send)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                .fill(theme.panel)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    @ViewBuilder private var nextStep: some View {
        if let route = talk.chosen {
            let layout = isLarge ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button(text("On the map", "Auf der Karte")) { onShowMap(route) }
                    .buttonStyle(.quietLip)
                    .accessibilityIdentifier("talk.map")
                if !isTaken {
                    Button(text("Take it", "Nehmen")) { talk.takeChosen() }
                        .buttonStyle(.sun)
                        .accessibilityIdentifier("talk.take")
                }
            }
            .disabled(talk.isBusy)
        } else if hasBegun, plan.hasPlace, talk.current?.isReady == true {
            Button(text("Plan it now", "Jetzt planen")) { talk.planNow() }
                .buttonStyle(.sun)
                .disabled(talk.isBusy)
                .accessibilityIdentifier("talk.plan")
        }
    }

    private func send() {
        guard !talk.isBusy, !voice.state.isCapturing, !voice.trimmedPrompt.isEmpty else { return }
        let words = voice.trimmedPrompt
        voice.prompt = ""
        // The answer and the next step need the room of the keyboard.
        isWriting = false
        talk.say(words)
    }
}

/// One calculated tour: its shape, its numbers and its days.
private struct BuddyTalkTour: View {
    let route: TrailRoute
    let number: Int?
    let stages: [HikingStage]
    /// Nil when there is nothing to pick from.
    let isChosen: Bool?
    let onChoose: () -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var language: AppLanguage { languageController.language }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    var body: some View {
        Button(action: onChoose) { content }
            .buttonStyle(LipTileStyle(isOn: isChosen == true, cornerRadius: 22))
            .allowsHitTesting(isChosen != nil)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isChosen == true ? .isSelected : [])
            .accessibilityIdentifier("talk.tour.\(number ?? 1)")
    }

    private var content: some View {
        let copy = RouteLocalizedCopy(route: route, language: language)
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        return layout {
            RouteShapeGlyph(route: route, color: theme.selection, lineWidth: 3).frame(width: 62, height: 62).padding(.top, 2)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text([number.map { "Tour \($0)" }, copy.distance].compactMap(\.self).joined(separator: " · ")).font(.wanderfulRowTitle)
                    Text("\(copy.duration) · ↑ \(copy.climb)").font(.subheadline)
                }
                if !stages.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(stages) { stage in
                            Text(day(stage)).font(.footnote).monospacedDigit()
                        }
                    }
                } else if !route.dynamicResearchStops.isEmpty {
                    Text(route.dynamicResearchStops.prefix(3).map(\.name).joined(separator: ", ")).font(.footnote)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let isChosen {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChosen ? theme.selection : theme.inkSecondary.opacity(0.7))
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
    }

    private func day(_ stage: HikingStage) -> String {
        let length = RouteDisplayFormat.distance(kilometers: stage.kilometers, language: language)
        let end = RouteLocalizedCopy.shortPlace(stage.id == stages.count ? route.waypoints.last?.name : stage.town?.name)
        return text("Day", "Tag") + " \(stage.id) · \(length)" + (end.map { text(" to ", " bis ") + $0 } ?? "")
    }
}

/// The way into a talk from Home: one quiet row.
struct BuddyTalkRow: View {
    /// An unfinished talk that belongs to no trip yet.
    let talk: BuddyTalk?
    let onOpen: () -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        Button(action: onOpen) {
            HStack(spacing: 12) {
                if !isLarge { BuddyAvatar(size: 44, background: .white) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.wanderfulRowTitle)
                    Text(talk == nil ? text("Talk it over with Buddy", "Besprich sie mit Buddy") : text("Keep talking with Buddy", "Mit Buddy weiterreden"))
                        .font(.subheadline)
                        .opacity(0.85)
                }
                .multilineTextAlignment(.leading)
                .lineLimit(isLarge ? nil : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7).accessibilityHidden(true)
            }
            .foregroundStyle(theme.ink)
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .padding(.vertical, isLarge ? 12 : 0)
            .frame(minHeight: 64)
            .contentShape(.rect(cornerRadius: 32))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 32))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.talk")
    }

    private var title: String {
        guard let talk else { return text("A big tour?", "Große Tour?") }
        return !talk.plan.title.isEmpty ? talk.plan.title : !talk.plan.area.isEmpty ? talk.plan.area : text("Your big tour", "Deine große Tour")
    }
}

/// The same way in from a trip that already has a tour.
struct OutingTalkRow: View {
    let hasTalk: Bool
    let language: AppLanguage
    let onOpen: () -> Void
    @Environment(TrailTheme.self) private var theme

    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                BuddyAvatar(size: 40, background: theme.token)
                Text(hasTalk ? text("Keep talking with Buddy", "Mit Buddy weiterreden") : text("Talk it over with Buddy", "Mit Buddy besprechen"))
                    .font(.wanderfulRowTitle)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(theme.inkSecondary).accessibilityHidden(true)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .background(theme.panel, in: .rect(cornerRadius: 26, style: .continuous))
            .contentShape(.rect(cornerRadius: 26))
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("outing.talk")
    }
}
