import Foundation
import Observation

/// What the person is putting together before a route is planned. It outlives the plan
/// sheet, so coming back from the results finds every word as it was.
@Observable
final class PlanSession {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    /// Tapping words of a sentence, or writing and speaking freely.
    enum Mode: Equatable { case sentence, words }

    struct Request: Equatable {
        let prompt: String
        var start: LocationCandidate?
        var routeType: TrailRouteType?
        var plannedStart: Date?
    }

    var isOpen = false { didSet { if isOpen { wasOpened = true } } }
    private var wasOpened = false
    var mode: Mode = .sentence
    var draft: PlanDraft
    /// The free text, sent exactly as written.
    var words = ""
    /// Choices that add to the free text. Nil or false leaves it to the words.
    var wordsShape: TrailRouteType?
    var wordsStartHere = false
    /// The word being changed.
    var activeToken: PlanSentence.Token?
    var startsListening = false
    var voiceLanguage = VoicePlanningLanguage.deviceDefault
    private var submittedPrompt: String?

    init(draft: PlanDraft = PlanDraft()) { self.draft = draft }

    // MARK: Ways in

    func describe(listening: Bool = false) {
        mode = .words
        startsListening = listening
        activeToken = nil
        isOpen = true
    }

    func tapTogether(start: PlanDraft.Start) {
        mode = .sentence
        startsListening = false
        draft.start = start
        activeToken = start == .here ? .length : .start
        isOpen = true
    }

    func open(_ idea: PlanDraft) {
        mode = .sentence
        startsListening = false
        draft = idea
        activeToken = idea.missing == nil ? .length : .start
        isOpen = true
    }

    /// A fresh wish for one day of an outing.
    func plan(for day: Date?, profile: HikingPreferenceProfileV1?) {
        clear(profile: profile)
        if let day, day > .now { draft.plannedStart = day }
        tapTogether(start: .here)
    }

    /// Reopens the sheet for a request that is being changed. A request that did not come
    /// from this sheet, for example the first route after onboarding, is shown as text.
    func resume(prompt: String) {
        startsListening = false
        if prompt != submittedPrompt {
            mode = .words
            words = prompt
            wordsShape = nil
            wordsStartHere = false
        }
        isOpen = true
    }

    // MARK: Both ways of saying it

    func showSentence() {
        draft.adopt(words: words)
        if wordsStartHere { draft.start = .here }
        if let wordsShape { draft.shape = wordsShape }
        mode = .sentence
        activeToken = draft.missing == .destination ? .destination : (draft.missing == .start ? .start : .length)
    }

    func showWords(language: AppLanguage) {
        if words.isEmpty, draft.missing == nil, draft.start == .place {
            words = draft.prompt(here: "", language: language)
        }
        mode = .words
        activeToken = nil
    }

    /// Nothing has been opened or sent yet, so defaults may still change.
    var isUntouched: Bool { !isOpen && submittedPrompt == nil && !wasOpened }

    var startsHere: Bool { mode == .sentence ? draft.start == .here : wordsStartHere }

    var canSubmit: Bool {
        mode == .sentence || !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The finished request; `here` is the start at the phone's position, when one is wanted.
    func request(here: LocationCandidate?, language: AppLanguage) -> Request {
        let request = switch mode {
        case .sentence:
            Request(prompt: draft.prompt(here: here?.name ?? "", language: language),
                    start: here, routeType: draft.shape, plannedStart: draft.plannedStart)
        case .words:
            Request(prompt: words.trimmingCharacters(in: .whitespacesAndNewlines),
                    start: here, routeType: wordsShape, plannedStart: draft.plannedStart)
        }
        submittedPrompt = request.prompt
        return request
    }

    /// A fresh wish after "start over"; the person's usual activity and length stay.
    func clear(profile: HikingPreferenceProfileV1?) {
        self.draft = PlanDraft(profile: profile)
        words = ""
        wordsShape = nil
        wordsStartHere = false
        activeToken = nil
        submittedPrompt = nil
        isOpen = false
        wasOpened = false
    }
}
