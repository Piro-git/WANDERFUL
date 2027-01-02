import Foundation
import Observation

/// The conversations with Buddy about bigger tours: one for the next idea and one in every
/// trip. Buddy only talks and keeps the plan; routes come from the usual planning.
@Observable
final class BuddyTalkModel {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    /// What the talk wants from the app.
    struct Request: Equatable {
        enum Kind: Equatable { case build, take(TrailRoute), changed(from: UUID, to: TrailRoute) }
        let id = UUID()
        let kind: Kind
    }

    enum Problem: Equatable { case offline, busy, resting, failed, notAllowed }

    private(set) var current: BuddyTalk?
    private(set) var isThinking = false
    /// A route is being changed, which takes longer than an answer.
    private(set) var isChanging = false
    private(set) var problem: Problem?
    /// The tours on the table, and the one that is picked.
    private(set) var routes: [TrailRoute] = []
    private(set) var chosenID: UUID?
    /// The tours appear below this line.
    private(set) var routesAfter: UUID?
    private(set) var request: Request?
    /// Set when a sentence waits for the permission to plan online.
    var needsPermission = false

    @ObservationIgnored var client: (any BuddyTalkServing)?
    @ObservationIgnored var editClient: (any RouteEditServing)?
    @ObservationIgnored var language: AppLanguage = .english

    private(set) var talks: [BuddyTalk] = []
    private let store: any BuddyTalkStoring
    private let isAllowed: @Sendable () -> Bool
    private var hasLoaded = false
    /// Nothing may be written over a file that could not be read.
    private var isBlocked = false
    private var routesTalk: UUID?
    private var task: Task<Void, Never>?
    /// What has to be asked again after a failure or once it is allowed.
    private var waiting: Ask?
    private struct Ask {
        let event: BuddyTalkQuestion.Event?
        var before: TrailRoute?
    }

    init(store: any BuddyTalkStoring = FileBuddyTalkStore.application,
         isAllowed: @escaping @Sendable () -> Bool = { OnlinePlanningConsent.isGranted() }) {
        self.store = store
        self.isAllowed = isAllowed
    }

    var isOpen: Bool { current != nil }
    var isBusy: Bool { isThinking || isChanging }
    var chosen: TrailRoute? { routes.first { $0.id == chosenID } ?? routes.first }

    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }

    // MARK: Opening and closing

    func loadIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        do { talks = try store.load() } catch { isBlocked = true }
    }

    /// The unfinished talk of a trip, or the one that belongs to no trip yet.
    func talk(of outing: UUID?) -> BuddyTalk? { talks.last { $0.outing == outing } }

    func open(_ outing: Outing?, tours: [TrailRoute] = []) {
        loadIfNeeded()
        stop()
        let talk = talk(of: outing?.id) ?? BuddyTalk(outing: outing?.id, plan: outing.map { TalkPlan(outing: $0) } ?? TalkPlan())
        if routesTalk != talk.id {
            routes = Array(tours.prefix(3))
            chosenID = routes.first?.id
            routesAfter = talk.lines.last?.id
            routesTalk = talk.id
        }
        current = talk
    }

    func close() {
        stop()
        current = nil
    }

    /// Forgets what was said and begins again.
    func startOver(_ outing: Outing?) {
        guard let current else { return }
        stop()
        talks.removeAll { $0.id == current.id }
        persist()
        self.current = nil
        routes = []
        routesTalk = nil
        open(outing)
    }

    /// From now on the talk belongs to this trip.
    func attach(to outing: UUID) {
        guard current != nil else { return }
        talks.removeAll { $0.outing == outing && $0.id != current?.id }
        change { $0.outing = outing }
    }

    /// The talk of a deleted trip goes with it.
    func prune(keeping outings: Set<UUID>) {
        loadIfNeeded()
        let kept = talks.filter { $0.outing.map(outings.contains) ?? true }
        guard kept.count != talks.count else { return }
        talks = kept
        persist()
    }

    // MARK: Talking

    func say(_ words: String) {
        let words = BuddyTalk.clean(words, limit: BuddyTalk.personLimit)
        guard !words.isEmpty, !isBusy, current != nil else { return }
        change { talk in
            talk.add(.init(from: .person, text: words))
            talk.answers = []
        }
        ask(nil)
    }

    func letBuddyDecide() { say(text("You decide", "Entscheide du")) }

    /// Plans with what is known, without asking Buddy once more.
    func planNow() {
        guard !isBusy, current?.plan.hasPlace == true else { return }
        change { talk in
            talk.add(.init(from: .person, text: text("Plan it now", "Jetzt planen")))
            talk.answers = []
        }
        problem = nil
        request = Request(kind: .build)
    }

    func choose(_ route: UUID) { if routes.contains(where: { $0.id == route }) { chosenID = route } }

    func takeChosen() { if let chosen, !isBusy { request = Request(kind: .take(chosen)) } }

    func retry() {
        guard let waiting, !isBusy else { return }
        ask(waiting.event, before: waiting.before)
    }

    func continueAfterPermission() {
        needsPermission = false
        guard let waiting, isAllowed() else { return }
        ask(waiting.event, before: waiting.before)
    }

    /// The permission sheet was closed. Without an answer the sentence waits.
    func permissionClosed() { if waiting != nil, !isBusy, !isAllowed() { problem = .notAllowed } }

    // MARK: What the planner found

    /// The planning is over and its tours lie on the table.
    func built(_ routes: [TrailRoute]) {
        guard current != nil, !routes.isEmpty else { return }
        self.routes = Array(routes.prefix(3))
        chosenID = routes.first?.id
        routesTalk = current?.id
        routesAfter = current?.lines.last?.id
        ask(.built)
    }

    /// The planning found nothing. Buddy says so, and the talk goes on.
    func notBuilt(_ reason: String) {
        guard current != nil else { return }
        change { $0.add(.init(from: .buddy, text: reason)) }
    }

    /// A tour was changed by hand on its map.
    func replace(_ old: UUID, with route: TrailRoute) {
        guard let index = routes.firstIndex(where: { $0.id == old }) else { return }
        routes[index] = route
        if chosenID == old { chosenID = route.id }
    }

    // MARK: Asking

    private func ask(_ event: BuddyTalkQuestion.Event?, before: TrailRoute? = nil) {
        problem = nil
        waiting = Ask(event: event, before: before)
        guard let talk = current else { return }
        guard isAllowed() else {
            needsPermission = true
            return
        }
        guard let client else {
            problem = .failed
            return
        }
        let numbered = routes.enumerated().map { BuddyTalkQuestion.Route($0.element, number: $0.offset + 1, language: language) }
        let number = (routes.firstIndex { $0.id == chosenID } ?? 0) + 1
        let question = BuddyTalkQuestion(lines: talk.lines, plan: talk.plan, routes: numbered, chosen: number, event: event,
                                         before: before.map { BuddyTalkQuestion.Route($0, number: number, language: language) }, language: language)
        isThinking = true
        task = Task { [weak self] in
            let outcome: Result<BuddyTalkAnswer, Error>
            do { outcome = .success(try await client.answer(question)) } catch { outcome = .failure(error) }
            guard let self, !Task.isCancelled else { return }
            isThinking = false
            switch outcome {
            case let .success(answer): receive(answer)
            case let .failure(error): fail(error)
            }
        }
    }

    private func receive(_ answer: BuddyTalkAnswer) {
        waiting = nil
        guard answer.declined != true else { return change { $0.leaveOutLastWords(answer.say) } }
        change { talk in
            talk.add(.init(from: .buddy, text: answer.say, question: answer.ask.isEmpty ? nil : answer.ask))
            talk.plan = answer.plan
            talk.answers = answer.answers
            talk.isReady = answer.ready
        }
        let index = (answer.route ?? 1) - 1
        let route = routes.indices.contains(index) ? routes[index] : chosen
        switch answer.action {
        case .talk: break
        case .build: request = Request(kind: .build)
        case .take:
            guard let route else { return }
            chosenID = route.id
            request = Request(kind: .take(route))
        case .change:
            guard let route, let words = answer.change, !words.isEmpty else { return }
            chosenID = route.id
            change(route, words: words)
        }
    }

    private func fail(_ error: Error) {
        switch error {
        case is CancellationError: break
        case is URLError: problem = .offline
        case is BuddyIsResting: problem = .resting
        case OutdoorAdventurePlanningClientFailure.rateLimited: problem = .busy
        default: problem = .failed
        }
    }

    /// The routing service measures the change; Buddy then says what came out.
    private func change(_ route: TrailRoute, words: String) {
        guard let editClient else { return notBuilt(text("I can't change routes right now.", "Routen ändern geht gerade nicht.")) }
        isChanging = true
        let language = language, before = RouteEditorModel.Step(route: route, points: RouteEditDraft.points(of: route))
        task = Task { [weak self] in
            let outcome: Result<RouteEditResult, Error>
            do { outcome = .success(try await editClient.edit(route, points: before.points, change: .words(words), language: language)) }
            catch { outcome = .failure(error) }
            guard let self, !Task.isCancelled else { return }
            isChanging = false
            switch outcome {
            case let .success(result):
                guard let index = routes.firstIndex(where: { $0.id == route.id }) else { return }
                routes[index] = result.route
                chosenID = result.route.id
                routesAfter = current?.lines.last?.id
                request = Request(kind: .changed(from: route.id, to: result.route))
                ask(.changed, before: route)
            case let .failure(error):
                let kind: RouteEditorModel.Remark.Kind
                switch error {
                case let kept as RouteEditKept: kind = .refused(kept, nil)
                case let failure as OutdoorAdventurePlanningClientFailure: kind = .failed(failure)
                case is URLError: kind = .offline
                default: kind = .failed(.unavailable)
                }
                notBuilt(RouteEditorWords(language: language).speech(.init(kind: kind), before: before, after: before).all)
            }
        }
    }

    private func stop() {
        task?.cancel()
        task = nil
        isThinking = false
        isChanging = false
        problem = nil
        waiting = nil
        needsPermission = false
    }

    // MARK: Keeping

    private func change(_ change: (inout BuddyTalk) -> Void) {
        guard var talk = current else { return }
        change(&talk)
        current = talk
        guard talk.hasBegun else { return }
        if let index = talks.firstIndex(where: { $0.id == talk.id }) { talks[index] = talk } else { talks.append(talk) }
        persist()
    }

    /// A talk that cannot be written down still goes on.
    private func persist() { if !isBlocked { try? store.save(talks) } }
}
