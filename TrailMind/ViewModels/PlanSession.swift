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
    /// The free text, sent as written.
    var words = "" { didSet { if words != oldValue { reading = PlanWords(words) } } }
    /// What the phone reads from the free text while it is being written.
    private(set) var reading = PlanWords("")
    /// A kind chosen above the free text. Nil leaves it to the words.
    var wordsShape: TrailRouteType?
    /// A place that may be meant, such as the name of the outing. One tap takes it.
    private(set) var suggestedPlace: String?
    /// The word being changed.
    var activeToken: PlanSentence.Token?
    var startsListening = false
    var voiceLanguage = VoicePlanningLanguage.deviceDefault
    private var submittedPrompt: String?
    /// Text and sentence the last time one was made from the other.
    private var synced: (words: String, draft: PlanDraft)?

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
        activeToken = draft.needsPlace ? .start : .length
        isOpen = true
    }

    func open(_ idea: PlanDraft, suggestedPlace: String? = nil) {
        mode = .sentence
        startsListening = false
        draft = idea
        self.suggestedPlace = suggestedPlace
        activeToken = idea.needsPlace ? .start : .length
        isOpen = true
    }

    /// Reopens the sheet for a request that is being changed. A request that did not come
    /// from this sheet, for example the first route after onboarding, is shown as text.
    func resume(prompt: String) {
        startsListening = false
        if prompt != submittedPrompt {
            mode = .words
            words = prompt
            wordsShape = nil
            synced = nil
        }
        isOpen = true
    }

    // MARK: Both ways of saying it

    /// The kind of tour that would be planned now, and whether the person chose it.
    var shape: TrailRouteType? { mode == .sentence ? draft.shape : wordsShape ?? reading.shape }
    var hasChosenShape: Bool { mode == .sentence || wordsShape != nil }

    /// Tapping the chosen kind again leaves it to the words.
    func choose(_ shape: TrailRouteType) {
        if mode == .sentence { draft.shape = shape } else { wordsShape = wordsShape == shape ? nil : shape }
    }

    /// Several days without a number: the free text needs one next to it.
    var asksForDays: Bool { mode == .words && shape == .multiDay && reading.days == nil }

    /// Carries the text into the sentence. Going back and forth without a change changes nothing.
    func showSentence() {
        if !words.isBlank, words != synced?.words { draft.adopt(words: words) }
        if let wordsShape { draft.shape = wordsShape }
        synced = (words, draft)
        mode = .sentence
        activeToken = draft.needsPlace ? .start : .length
    }

    /// Writes the sentence down. The person's own text stays as long as nothing was tapped since.
    func showWords(language: AppLanguage) {
        var before = synced?.draft
        before?.plannedStart = draft.plannedStart
        if words.isBlank || (before != nil && draft != before) {
            words = draft.needsPlace ? "" : draft.prompt(here: language == .german ? "hier" : "here", language: language)
            wordsShape = words.isEmpty ? (draft.shape == .loop ? nil : draft.shape) : reading.shape == draft.shape ? nil : draft.shape
        }
        synced = (words, draft)
        mode = .words
        activeToken = nil
    }

    /// Nothing has been opened or sent yet, so defaults may still change.
    var isUntouched: Bool { !isOpen && submittedPrompt == nil && !wasOpened }

    var startsHere: Bool { mode == .sentence ? draft.start == .here : reading.startsHere }

    var canSubmit: Bool {
        mode == .sentence || !words.isBlank
    }

    /// The finished request; `here` is the start at the phone's position, when one is wanted.
    func request(here: LocationCandidate?, language: AppLanguage) -> Request {
        let request = switch mode {
        case .sentence:
            Request(prompt: draft.prompt(here: here?.name ?? "", language: language),
                    start: here ?? draft.pinnedStart, routeType: draft.shape, plannedStart: draft.plannedStart)
        case .words:
            Request(prompt: words.trimmingCharacters(in: .whitespacesAndNewlines)
                        + (asksForDays ? (language == .german ? ", \(draft.days) Tage" : ", \(draft.days) days") : ""),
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
        suggestedPlace = nil
        synced = nil
        activeToken = nil
        submittedPrompt = nil
        isOpen = false
        wasOpened = false
    }
}

private extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
