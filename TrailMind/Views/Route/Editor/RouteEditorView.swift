import SwiftUI
import UIKit

/// Change a finished route by hand, with a button or in one's own words.
struct RouteEditorView: View {
    let onFinish: (TrailRoute) -> Void
    let onClose: () -> Void
    private let photoService: RouteCardStopPhotoService
    /// Runs once on arrival, when a change was already chosen elsewhere.
    private let firstCommand: RouteEditCommand?
    @State private var hasArrived = false

    @State private var model: RouteEditorModel
    @State private var voice: VoicePlanningModel
    @State private var photos: [String: UIImage] = [:]
    @State private var selection: String?
    @State private var showsStops = false
    @State private var asksToDiscard = false
    @State private var level = PanelLevel.middle
    @State private var panelHeight: CGFloat = 400
    @State private var cheer = 0
    @FocusState private var isWriting: Bool

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    init(route: TrailRoute, client: (any RouteEditServing)?, language: AppLanguage, voiceService: (any VoicePlanningService)? = nil,
         photoService: RouteCardStopPhotoService = .shared, firstCommand: RouteEditCommand? = nil, firstSelection: String? = nil, onFinish: @escaping (TrailRoute) -> Void, onClose: @escaping () -> Void) {
        _model = State(initialValue: RouteEditorModel(route: route, client: client, language: language))
        _voice = State(initialValue: VoicePlanningModel(service: voiceService ?? AppleSpeechVoicePlanningService(),
                                                        language: language == .german ? .german : .english))
        self.photoService = photoService
        self.firstCommand = firstCommand
        _selection = State(initialValue: firstSelection)
        self.onFinish = onFinish
        self.onClose = onClose
    }

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }
    private var overDays: Bool { !model.stages.isEmpty }
    private var words: RouteEditorWords { RouteEditorWords(language: languageController.language) }
    private func text(_ english: String, _ german: String) -> String { words.text(english, german) }

    var body: some View {
        GeometryReader { proxy in
            if isLarge {
                largeTextPage
            } else {
                ZStack(alignment: .bottom) {
                    map
                        .safeAreaPadding(.top, proxy.safeAreaInsets.top + 54)
                        .safeAreaPadding(.bottom, panelHeight + 14)
                        .ignoresSafeArea()
                    panel(openHeight: proxy.size.height - 62)
                        .padding(.horizontal, 8)
                        .padding(.bottom, proxy.safeAreaInsets.bottom > 0 && !isWriting ? -proxy.safeAreaInsets.bottom + 10 : 8)
                }
                .overlay(alignment: .top) { bar.padding(.horizontal, 16).padding(.top, 6) }
            }
        }
        .background(theme.meadowPage.ignoresSafeArea())
        .sheet(isPresented: $showsStops) { RouteStopListView(model: model, photos: photos) }
        .sheet(isPresented: $model.needsPermission, onDismiss: model.declinePermissionIfWaiting) {
            OnlinePlanningPermissionSheet(onAllow: model.continueAfterPermission)
        }
        .confirmationDialog(text("Discard your changes?", "Änderungen verwerfen?"), isPresented: $asksToDiscard, titleVisibility: .visible) {
            Button(text("Discard", "Verwerfen"), role: .destructive, action: close)
            Button(text("Keep changing", "Weiter anpassen"), role: .cancel) {}
        }
        .task {
            if !hasArrived, let firstCommand { model.command(firstCommand) }
            hasArrived = true
            await loadPhotos()
        }
        .onChange(of: selection) { _, selection in if selection != nil { level = .middle } }
        .onChange(of: level) { _, level in if level == .small { isWriting = false } }
        .onChange(of: model.remark?.id) { reactToRemark() }
        .onChange(of: scenePhase) { _, phase in if phase != .active, voice.state == .listening { voice.stop() } }
        .onDisappear { voice.dismiss(); model.cancel() }
        .interactiveDismissDisabled(model.hasChanges)
        .sensoryFeedback(trigger: model.remark?.id) { _, _ in
            guard let remark = model.remark else { return nil }
            return remark.isGood ? .success : .warning
        }
    }

    private var map: some View {
        RouteEditorMap(model: model, photos: photos, selection: $selection, covered: isLarge ? 0 : panelHeight) { isWriting = false }
    }

    // MARK: Bar

    private var bar: some View {
        HStack {
            FloatingIconButton(symbol: "xmark", label: "Close", identifier: "editor.close") { model.hasChanges ? asksToDiscard = true : close() }
            stopsButton
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                historyButton("arrow.uturn.backward", label: "Undo", identifier: "editor.undo", isOn: model.canUndo) { selection = nil; model.undo() }
                historyButton("arrow.uturn.forward", label: "Redo", identifier: "editor.redo", isOn: model.canRedo) { selection = nil; model.redo() }
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            Spacer(minLength: 8)
            Button { finish() } label: {
                Text(text("Done", "Fertig"))
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(theme.onSun)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 48)
                    .background(theme.sun, in: Capsule())
                    .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
                    .contentShape(.capsule)
            }
            .buttonStyle(PressableStyle())
            .disabled(model.isWorking)
            .opacity(model.isWorking ? 0.6 : 1)
            .accessibilityIdentifier("editor.done")
        }
    }

    private func historyButton(_ symbol: String, label: LocalizedStringKey, identifier: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(theme.ink.opacity(isOn ? 1 : 0.3))
                .frame(width: 48, height: 48)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Panel

    private var speech: RouteEditorWords.Speech {
        if model.isWorking { return words.searching }
        if let remark = model.remark { return words.speech(remark, before: model.previous, after: model.step) }
        return words.question(overDays: overDays)
    }

    private var pose: BuddyPose {
        if model.isWorking { return .walk }
        guard let remark = model.remark else { return model.hasChanges ? .map : .wave }
        return remark.isGood ? .jump : .oops
    }

    private func panel(openHeight: CGFloat) -> some View {
        PullUpPanel(level: $level, openHeight: openHeight, hasMore: false,
                    toggleLabel: { $0 == .small ? text("Show the controls again", "Bedienung wieder zeigen") : text("Show more of the map", "Mehr von der Karte zeigen") },
                    toggleIdentifier: "editor.panel.toggle", scrollIdentifier: "editor.panel", onRest: { if !isWriting { panelHeight = $0 } }) {
            let copy = RouteLocalizedCopy(route: model.route, language: languageController.language)
            PanelLine(title: model.isWorking || model.remark != nil ? speech.title : copy.headline,
                      detail: [copy.distance, copy.duration, copy.climb + " ↑"].joined(separator: "  ·  "), identifier: "editor.panel.line") { level = .middle }
        } summary: {
            VStack(alignment: .leading, spacing: 14) {
                if let selected { selectedPlace(selected) } else { overview }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: selection)
        } more: {
            EmptyView()
        } actions: {
            if selection == nil {
                sayField.padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 20)
            } else {
                Color.clear.frame(height: 22)
            }
        }
    }

    /// Buddy asks, looks for a way and says what came out, always in the same place.
    private var buddy: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            BuddyView(pose: pose, motion: model.isWorking ? .walking : .lively, cheer: cheer)
                .frame(height: 64)
                .contentShape(.rect)
                .onTapGesture { cheer += 1 }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(speech.title)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.ink)
                if let detail = speech.detail { Text(detail).font(.subheadline).foregroundStyle(theme.inkSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("editor.remark")
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: speech)
    }

    @ViewBuilder private var overview: some View {
        buddy
        RouteNumbers(route: model.route, baseline: model.hasChanges ? model.original : nil)
        if !isWriting {
            if overDays {
                RouteEditorDays(stages: model.stages, moves: model.step.dayMoves, finish: model.points.last?.name, words: words,
                                onSelect: selectEnd, onMove: model.makeDay)
                    .disabled(model.isWorking)
            }
            commands
        }
    }

    private var stopsButton: some View {
        let count = model.innerPoints.count
        return Button { showsStops = true } label: {
            HStack(spacing: 5) {
                Image(systemName: "list.bullet")
                Text(verbatim: "\(count)").contentTransition(.numericText())
            }
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel(text("Stops as a list, \(count)", "Stopps als Liste, \(count)"))
        .accessibilityIdentifier("editor.stops")
    }

    private var commands: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach([RouteEditCommand.shorter, .flatter, .woods, model.stages.count > 2 ? .fewerDays : .reverse]) { command in
                Button { selection = nil; model.command(command) } label: {
                    VStack(spacing: 7) {
                        icon(command)
                            .foregroundStyle(theme.meadowText)
                            .frame(height: 22)
                        Text(words.label(command))
                            .font(.system(.footnote, design: .rounded, weight: .semibold))
                            .lineLimit(isLarge ? nil : 1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(LipTileStyle(isOn: false, cornerRadius: 20))
                .accessibilityIdentifier("editor.command.\(command.rawValue)")
            }
        }
        .disabled(model.isWorking)
    }

    @ViewBuilder private func icon(_ command: RouteEditCommand) -> some View {
        if command == .flatter {
            GentleHill().stroke(style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).frame(width: 25, height: 7)
        } else {
            Image(systemName: words.symbol(command)).font(.system(size: 19, weight: .semibold))
        }
    }

    private var sayField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField(text("Say what should be different", "Sag, was anders sein soll"), text: $voice.prompt, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.body)
                    .foregroundStyle(theme.ink)
                    .focused($isWriting)
                    .submitLabel(.send)
                    .onSubmit(say)
                    .disabled(model.isWorking || voice.state.isCapturing)
                    .padding(.leading, 18)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("editor.words")
                if canSay {
                    Button(action: say) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(theme.selection, in: Circle())
                    }
                    .buttonStyle(PressableStyle(scale: 0.92))
                    .accessibilityLabel(text("Change the route", "Route ändern"))
                    .accessibilityIdentifier("editor.say")
                } else {
                    VoiceButton(voice: voice, size: 46) { isWriting = false; Task { await voice.start() } }
                        .disabled(model.isWorking)
                }
            }
            .padding(5)
            .background(theme.inset, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            // A second press or a line break sends, like in Messages.
            .onChange(of: voice.prompt) { _, words in
                guard words.contains("\n") else { return }
                voice.prompt = words.replacingOccurrences(of: "\n", with: "")
                say()
            }
            if showsVoiceStatus { VoiceStatusRow(voice: voice) }
        }
    }

    private var canSay: Bool { !voice.state.isCapturing && !voice.trimmedPrompt.isEmpty }
    private var showsVoiceStatus: Bool { voice.state != .idle && voice.state != .completed }

    // MARK: One place

    private enum Selected {
        case point(RouteEditPoint)
        case offer(DynamicResearchStop)
    }

    private var selected: Selected? {
        guard let selection else { return nil }
        if let point = model.points.first(where: { $0.id == selection }) { return .point(point) }
        return model.route.nearbyHighlights.first { $0.id == selection }.map(Selected.offer)
    }

    @ViewBuilder private func selectedPlace(_ selected: Selected) -> some View {
        switch selected {
        case let .point(point) where point.kind == .night: night(point)
        case let .point(point):
            place(words.pointName(point), detail: words.position(RouteGeometry.kilometers(to: point.lineIndex, on: model.route.path)),
                  photo: photos[point.id], category: point.kind == .start ? nil : point.category ?? "")
            if point.kind == .start || point.kind == .end {
                note(text("Drag it to begin somewhere else.", "Zieh ihn, um woanders loszugehen."), isShown: point.kind == .start)
            } else {
                Button(text("Take it out", "Weglassen"), systemImage: "minus.circle") { self.selection = nil; model.remove(point.id) }
                    .buttonStyle(.quietLip)
                    .disabled(model.isWorking)
                    .accessibilityIdentifier("editor.remove")
            }
        case let .offer(stop):
            let nearest = RouteDetailInsights.nearestPoint(to: stop.coordinate, on: model.route.path)
            place(stop.name, detail: nearest.map { words.beside($0.offsetMeters) + ", " + words.position($0.kilometers) } ?? "", photo: nil, category: stop.category)
            Button(text("Take it in", "Mitnehmen"), systemImage: "plus.circle") { self.selection = nil; model.add(stop) }
                .buttonStyle(.quietLip)
                .disabled(model.isWorking)
                .accessibilityIdentifier("editor.take")
        }
    }

    /// Where a day ends, with the other places it could end at.
    @ViewBuilder private func night(_ point: RouteEditPoint) -> some View {
        let day = point.endsDay ?? 1
        let choices = model.route.dayEndChoices(for: day)
        let stage = model.stages.first { $0.id == day }
        place(words.pointName(point), detail: [words.day(day), stage.map { words.length($0.kilometers) }].compactMap(\.self).joined(separator: " · "),
              photo: nil, category: "night")
        if choices.contains(where: { !$0.isCurrent }) {
            RouteEditorDayEnds(choices: choices, words: words) { model.endDay(day, at: $0) }
                .disabled(model.isWorking)
        }
        note(text("You can also drag the moon on the map.", "Du kannst den Mond auch auf der Karte ziehen."), isShown: true)
    }

    private func selectEnd(of day: Int) {
        selection = day < model.stages.count ? RouteEditPoint.nightID(day) : model.isLoop ? "start" : "end"
    }

    private func place(_ name: String, detail: String, photo: UIImage?, category: String?) -> some View {
        HStack(spacing: 14) {
            if category == "night" { NightMapMarker(size: 44) } else if let category { StopMapMarker(category: category, photo: photo, size: 44) } else { BuddyMapMarker(size: 48) }
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.wanderfulScreenTitle)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(detail).font(.subheadline).foregroundStyle(theme.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { selection = nil } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(theme.inkSecondary)
                    .frame(width: 44, height: 44).background(theme.inset, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("editor.selection.close")
        }
    }

    @ViewBuilder private func note(_ words: String, isShown: Bool) -> some View {
        if isShown { Text(words).font(.subheadline).foregroundStyle(theme.inkSecondary) }
    }

    // MARK: Very large text

    private var largeTextPage: some View {
        VStack(spacing: 0) {
            map.frame(height: 250)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    bar
                    if let selected { selectedPlace(selected) } else { overview }
                    sayField
                }
                .padding(20)
            }
            .background(theme.panel)
        }
    }

    // MARK: Actions

    private func say() {
        guard canSay, !model.isWorking else { return }
        isWriting = false
        selection = nil
        model.say(voice.trimmedPrompt)
    }

    private func finish() {
        voice.dismiss()
        model.hasChanges ? onFinish(model.route) : onClose()
    }

    private func close() {
        voice.dismiss()
        model.cancel()
        onClose()
    }

    /// Buddy cheers. A sentence that worked leaves the field empty.
    private func reactToRemark() {
        guard let remark = model.remark else { return }
        if remark.isGood {
            cheer += 1
            if remark.left == nil { voice.prompt = "" }
        }
        AccessibilityNotification.Announcement(speech.all).post()
    }

    private func loadPhotos() async {
        await photoService.loadGalleryUpdates(stops: RouteCardPhotoEligibility.stops(on: model.original), path: model.original.path) { loaded in
            guard !Task.isCancelled else { return }
            photos = loaded.reduce(into: photos) { result, item in
                if item.placeName != nil, result[item.photo.stopID] == nil { result[item.photo.stopID] = item.image }
            }
        }
    }
}

private struct GentleHill: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addCurve(to: CGPoint(x: rect.midX, y: rect.minY), control1: CGPoint(x: rect.width * 0.2, y: rect.maxY), control2: CGPoint(x: rect.width * 0.28, y: rect.minY))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control1: CGPoint(x: rect.width * 0.72, y: rect.minY), control2: CGPoint(x: rect.width * 0.8, y: rect.maxY))
        }
    }
}
