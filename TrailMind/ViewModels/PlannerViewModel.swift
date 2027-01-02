import CoreLocation
import Foundation
import Observation

@MainActor
@Observable
final class PlannerViewModel {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    enum GenerationStage: Int, CaseIterable, Identifiable, Sendable {
        case understanding
        case locations
        case routing
        case preparation

        var id: Self { self }
    }

    enum GenerationStageStatus: Equatable, Sendable {
        case pending
        case active
        case completed
        case failed
    }

    struct GenerationStageState: Identifiable, Equatable, Sendable {
        let stage: GenerationStage
        let title: String
        let status: GenerationStageStatus

        var id: GenerationStage { stage }
    }

    struct GenerationFailure: Equatable, Sendable {
        let stage: GenerationStage
        let message: String
    }

    struct OperationTimeouts: Equatable, Sendable {
        #if DEBUG && WANDERFUL_PRIVATE_OWNER
        // Free hosting may need a cold wake before authorization can begin.
        static let production = OperationTimeouts(
            parserSeconds: 115,
            geocodingSeconds: 15,
            routingSeconds: 140
        )
        #else
        static let production = OperationTimeouts(
            parserSeconds: 22,
            geocodingSeconds: 15,
            routingSeconds: 45
        )
        #endif

        let parserSeconds: TimeInterval
        let geocodingSeconds: TimeInterval
        let routingSeconds: TimeInterval

        /// Reading the phone's position may first wait for the person to answer the permission question.
        var currentLocationSeconds: TimeInterval { max(geocodingSeconds, 60) }

        init(
            parserSeconds: TimeInterval,
            geocodingSeconds: TimeInterval,
            routingSeconds: TimeInterval = 45
        ) {
            self.parserSeconds = parserSeconds
            self.geocodingSeconds = geocodingSeconds
            self.routingSeconds = routingSeconds
        }
    }

    enum Phase: Equatable {
        case home
        case generating
        case clarification
        case recovery
        case suggestions
    }

    enum RecoveryKind: Equatable, Sendable {
        case invalidPrompt
        case malformedIntent
        case intentUnavailable
        case geocoding
        case routing
        case timedOut
        case unverified
        case unexpected
    }

    enum ClarificationKind: Equatable, Sendable {
        case location(IntentMissingField)
        case routeType
        /// "Multi-day tour or day route?", asked once when a multi-day reading meets one-day signals.
        case tripLength
    }

    enum ClarificationAnswer: Equatable, Sendable {
        case text(String)
        case locationCandidate(LocationCandidate)
        case routeType(TrailRouteType)
        case tripLength(TripLengthChoice)
    }

    /// The user's answer to "Multi-day tour or day route?".
    enum TripLengthChoice: Equatable, Sendable {
        case multiDay
        case dayRoute
    }

    /// How a request that may span several days is handled. A wrong guess costs the user at most
    /// one tap: only an unambiguous remote reading switches by itself, everything else asks.
    enum MultiDayReading: Equatable, Sendable {
        /// No multi-day reading: planned exactly as on main.
        case none
        /// The intent step counted days and read nothing one-day: the multi-day flow.
        case automatic(days: Int)
        /// A day count next to one-day signals, or only the local words: ask once.
        case ask(days: Int)
    }

    struct PlanningAttempt: Equatable, Sendable {
        let id: UUID
        let originalPrompt: String
    }

    struct ValidationSnapshot: Equatable, Sendable {
        let status: IntentValidationStatus
        let repaired: Bool
        let repairReason: String?
        let missingFields: [IntentMissingField]
        let clarificationReason: String?
        let clarificationQuestion: String?

        init(_ result: IntentValidationResult) {
            status = result.status
            repaired = result.repaired
            repairReason = result.repairReason
            missingFields = result.missingFields
            clarificationReason = result.clarificationReason
            clarificationQuestion = result.clarificationQuestion
        }
    }

    struct PreparedAttempt: Equatable, Sendable {
        let id: UUID
        let originalPrompt: String
        let intent: AdventureIntent
        let validatedIntent: ValidatedAdventureIntent
        let validation: ValidationSnapshot
        let parserDebugInfo: IntentParserDebugInfo?
        let selectedLocations: [IntentMissingField: LocationCandidate]
        /// True after a multi-day end was refused as the start's place. `validatedIntent` still
        /// names that end, so this attempt never resolves locations again: retrying brings the
        /// end question back, and only a new end that passes validation resumes routing.
        let awaitsDifferentEnd: Bool

        init(
            id: UUID,
            originalPrompt: String,
            intent: AdventureIntent,
            validatedIntent: ValidatedAdventureIntent,
            validation: ValidationSnapshot,
            parserDebugInfo: IntentParserDebugInfo?,
            selectedLocations: [IntentMissingField: LocationCandidate] = [:],
            awaitsDifferentEnd: Bool = false
        ) {
            self.id = id
            self.originalPrompt = originalPrompt
            self.intent = intent
            self.validatedIntent = validatedIntent
            self.validation = validation
            self.parserDebugInfo = parserDebugInfo
            self.selectedLocations = selectedLocations
            self.awaitsDifferentEnd = awaitsDifferentEnd
        }

        func withID(_ id: UUID) -> PreparedAttempt {
            PreparedAttempt(
                id: id,
                originalPrompt: originalPrompt,
                intent: intent,
                validatedIntent: validatedIntent,
                validation: validation,
                parserDebugInfo: parserDebugInfo,
                selectedLocations: selectedLocations,
                awaitsDifferentEnd: awaitsDifferentEnd
            )
        }

        func selecting(
            _ candidate: LocationCandidate,
            for field: IntentMissingField,
            id: UUID
        ) -> PreparedAttempt {
            var selections = selectedLocations
            selections[field] = candidate
            return PreparedAttempt(
                id: id,
                originalPrompt: originalPrompt,
                intent: intent,
                validatedIntent: validatedIntent,
                validation: validation,
                parserDebugInfo: parserDebugInfo,
                selectedLocations: selections,
                awaitsDifferentEnd: awaitsDifferentEnd
            )
        }

        /// The same attempt without one place: its selection and its words are both dropped,
        /// every other selection (a resolved or picked start) is kept. A cleared end marks the
        /// attempt as waiting for a different end (`awaitsDifferentEnd`).
        func clearing(_ field: IntentMissingField, id: UUID) -> PreparedAttempt {
            var selections = selectedLocations
            selections.removeValue(forKey: field)
            let cleared = switch field {
            case .startLocationQuery: intent.with(start: nil, end: intent.endLocationQuery)
            case .endLocationQuery: intent.with(start: intent.startLocationQuery, end: nil)
            case .regionQuery, .routeType: intent
            }
            return PreparedAttempt(
                id: id,
                originalPrompt: originalPrompt,
                intent: cleared,
                validatedIntent: validatedIntent,
                validation: validation,
                parserDebugInfo: parserDebugInfo,
                selectedLocations: selections,
                awaitsDifferentEnd: awaitsDifferentEnd || field == .endLocationQuery
            )
        }
    }

    struct ResolvedAttempt: Equatable, Sendable {
        let prepared: PreparedAttempt
        let request: RoutePlanningRequest
        let start: Coordinate
        let end: Coordinate?
    }

    struct PendingClarification: Equatable, Sendable {
        let id: UUID
        let originalPrompt: String
        let intent: AdventureIntent
        let validation: ValidationSnapshot
        let parserDebugInfo: IntentParserDebugInfo?
        let question: String
        let kind: ClarificationKind
        let supportingText: String?
        let locationCandidates: [LocationCandidate]
        let allowsFreeText: Bool
        let preparedAttempt: PreparedAttempt?
        let researchClarificationContext: ResearchClarificationContext?
        let germanQuestion: String?
        let germanSupportingText: String?
        /// Places already resolved or picked while the request still needs an answer before it
        /// validates (no `preparedAttempt` yet). Answering keeps them, so a start picked from a
        /// list is neither looked up nor offered again.
        let retainedSelections: [IntentMissingField: LocationCandidate]

        init(
            id: UUID,
            originalPrompt: String,
            intent: AdventureIntent,
            validation: ValidationSnapshot,
            parserDebugInfo: IntentParserDebugInfo?,
            question: String,
            kind: ClarificationKind,
            supportingText: String?,
            locationCandidates: [LocationCandidate],
            allowsFreeText: Bool,
            preparedAttempt: PreparedAttempt?,
            researchClarificationContext: ResearchClarificationContext? = nil,
            germanQuestion: String? = nil,
            germanSupportingText: String? = nil,
            retainedSelections: [IntentMissingField: LocationCandidate] = [:]
        ) {
            self.id = id
            self.originalPrompt = originalPrompt
            self.intent = intent
            self.validation = validation
            self.parserDebugInfo = parserDebugInfo
            self.question = question
            self.kind = kind
            self.supportingText = supportingText
            self.locationCandidates = locationCandidates
            self.allowsFreeText = allowsFreeText
            self.preparedAttempt = preparedAttempt
            self.researchClarificationContext =
                researchClarificationContext
            self.germanQuestion = germanQuestion
            self.germanSupportingText = germanSupportingText
            self.retainedSelections = retainedSelections
        }

        /// The same question, help text and kept places under a new id (a fresh answer field).
        func withID(_ id: UUID) -> Self {
            Self(
                id: id, originalPrompt: originalPrompt, intent: intent, validation: validation,
                parserDebugInfo: parserDebugInfo, question: question, kind: kind,
                supportingText: supportingText, locationCandidates: locationCandidates,
                allowsFreeText: allowsFreeText, preparedAttempt: preparedAttempt,
                researchClarificationContext: researchClarificationContext,
                germanQuestion: germanQuestion, germanSupportingText: germanSupportingText,
                retainedSelections: retainedSelections
            )
        }

        /// The same question again under a new id (a fresh answer field), with other help text.
        func asking(id: UUID, supportingText: String) -> Self {
            Self(
                id: id, originalPrompt: originalPrompt, intent: intent, validation: validation,
                parserDebugInfo: parserDebugInfo, question: question, kind: kind,
                supportingText: supportingText, locationCandidates: locationCandidates,
                allowsFreeText: allowsFreeText, preparedAttempt: preparedAttempt,
                researchClarificationContext: researchClarificationContext,
                germanQuestion: germanQuestion, germanSupportingText: nil,
                retainedSelections: retainedSelections
            )
        }
    }

    struct ResearchClarificationContext: Equatable, Sendable {
        enum Origin: Equatable, Sendable {
            case adapter
            case coordinator
        }

        static let maximumQuestionCount = 16

        let origin: Origin
        let adapterGaps: [AdventureResearchIntentAdapterGapV1]
        let backendPlanningGaps: [OutdoorAdventurePlanningGapV1]
        let questions: [AdventureResearchClarificationQuestionV1]

        init?(
            origin: Origin,
            adapterGaps: [AdventureResearchIntentAdapterGapV1],
            backendPlanningGaps: [OutdoorAdventurePlanningGapV1],
            questions: [AdventureResearchClarificationQuestionV1]
        ) {
            guard (1...Self.maximumQuestionCount).contains(questions.count)
            else { return nil }

            self.origin = origin
            self.adapterGaps = adapterGaps
            self.backendPlanningGaps = backendPlanningGaps
            self.questions = questions
        }
    }

    struct ResearchPlanningContext: Equatable, Sendable {
        enum LegacyFallbackReason: Error, Equatable, Sendable {
            case adapterUnsupported
            case coordinatorUnsupported
            case noViableRoute
            case coordinatorFailure(
                OutdoorAdventurePlanningCoordinatorFailureV1
            )
            case invalidResearchResult
        }

        enum Outcome: Equatable, Sendable {
            case routed
            case partial
            case legacyFallback(LegacyFallbackReason)
        }

        struct AlternativeSidecar: Equatable, Sendable {
            let attemptID: String
            let routeResultID: String
            let researchProvenance: ResearchRouteProvenanceV1
            let waypointVisits: [ResearchWaypointVisitV1]
            let highlightApproaches: [ResearchHighlightApproachV2]

            init(
                attemptID: String,
                routeResultID: String,
                researchProvenance: ResearchRouteProvenanceV1,
                waypointVisits: [ResearchWaypointVisitV1],
                highlightApproaches: [ResearchHighlightApproachV2] = []
            ) {
                self.attemptID = attemptID
                self.routeResultID = routeResultID
                self.researchProvenance = researchProvenance
                self.waypointVisits = waypointVisits
                self.highlightApproaches = highlightApproaches
            }
        }

        let outcome: Outcome
        let adapterGaps: [AdventureResearchIntentAdapterGapV1]
        let backendPlanningGaps: [OutdoorAdventurePlanningGapV1]
        let selectionState: ResearchGuidedRoutedEnvelopeStateV1?
        let sourceEnvelopeState: ResearchGuidedRoutedEnvelopeStateV1?
        let rejectionCounts: [String: Int]
        let remainingLimitations: [String]
        let alternativesBySuggestionID: [UUID: AlternativeSidecar]
    }

    struct PlanningSuccess: Equatable {
        let originalPrompt: String
        let suggestions: [RouteSuggestion]
        let notice: String?
        let researchContext: ResearchPlanningContext?
        var understanding: IntentUnderstanding? = nil
        /// Where and why research began the loop somewhere else than the named area's middle.
        var startNote: String? = nil
        /// Offered when the user's own start makes the day long.
        var closerStart: ResearchRouteStart? = nil
    }

    struct PlanningRecovery: Equatable, Sendable {
        let originalPrompt: String
        let message: String
        let messageIsLocalized: Bool
        let stage: GenerationStage
        let kind: RecoveryKind
        let preparedAttempt: PreparedAttempt?
        let researchFailureReason: ResearchPlanningContext.LegacyFallbackReason?
        let researchClarificationContext: ResearchClarificationContext?
        /// A cancelled question that already holds a resolved or picked place
        /// (`PendingClarification.retainedSelections`, no `preparedAttempt` yet). Retrying asks it
        /// again with that place kept instead of reading the prompt anew.
        let retainedClarification: PendingClarification?

        init(
            originalPrompt: String,
            message: String,
            stage: GenerationStage,
            kind: RecoveryKind,
            preparedAttempt: PreparedAttempt?,
            researchClarificationContext: ResearchClarificationContext? = nil,
            researchFailureReason: ResearchPlanningContext.LegacyFallbackReason? = nil,
            messageIsLocalized: Bool = false,
            retainedClarification: PendingClarification? = nil
        ) {
            self.retainedClarification = retainedClarification
            self.researchFailureReason = researchFailureReason
            self.originalPrompt = originalPrompt
            self.message = message
            self.messageIsLocalized = messageIsLocalized
            self.stage = stage
            self.kind = kind
            self.preparedAttempt = preparedAttempt
            self.researchClarificationContext =
                researchClarificationContext
        }
    }

    /// The only observable planning source of truth.
    /// idle/editing → understanding → clarification (when needed) → locations →
    /// routing → preparation → suggestions, with explicit no-route, error, and
    /// cancelled recovery states. Every asynchronous transition is attempt-scoped.
    enum State: Equatable {
        case idle(prompt: String)
        case editing(prompt: String)
        case understanding(PlanningAttempt)
        case awaitingClarification(PendingClarification)
        case resolvingLocations(PreparedAttempt)
        case generatingRoutes(ResolvedAttempt)
        case preparingSuggestions(ResolvedAttempt)
        case suggestionsReady(PlanningSuccess)
        case noRoutes(PlanningRecovery)
        case recoverableError(PlanningRecovery)
        case cancelled(PlanningRecovery)
    }

    private struct SendableRoutingResult: @unchecked Sendable {
        let value: RoutingResult
    }

    private struct SendableResearchPlanningResult: @unchecked Sendable {
        let value: OutdoorAdventurePlanningCoordinatorResultV1
    }

    private enum ResearchPathDecision {
        case useLegacy(
            context: ResearchPlanningContext?,
            notice: String?
        )
        case suggestions(
            [RouteSuggestion],
            notice: String?,
            context: ResearchPlanningContext
        )
        case handled
    }

    private enum PlannerIssue: Error, Sendable {
        case invalidIntent(String)
        case timedOut
        case unverifiedRoutes
        case remoteIntentUnavailable
        case unsupportedClarification
    }

    @MainActor
    private final class TimeoutRace<Value: Sendable> {
        nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

        private var continuation: CheckedContinuation<Value, Error>?
        private var operationTask: Task<Void, Never>?
        private var timeoutTask: Task<Void, Never>?
        private var terminalResult: Result<Value, Error>?

        func install(
            continuation: CheckedContinuation<Value, Error>,
            seconds: TimeInterval,
            operationDidFinish:
                @escaping @MainActor @Sendable () -> Void = {},
            operation: @escaping @MainActor @Sendable () async throws -> Value
        ) {
            if let terminalResult {
                continuation.resume(with: terminalResult)
                return
            }

            self.continuation = continuation
            operationTask = Task { @MainActor [weak self] in
                defer { operationDidFinish() }
                do {
                    let value = try await operation()
                    self?.resolve(.success(value))
                } catch {
                    self?.resolve(.failure(error))
                }
            }
            timeoutTask = Task.detached { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(seconds))
                } catch {
                    return
                }
                await self?.resolve(.failure(PlannerIssue.timedOut))
            }
        }

        func cancel() {
            resolve(.failure(CancellationError()))
        }

        private func resolve(_ result: Result<Value, Error>) {
            guard terminalResult == nil else { return }
            terminalResult = result
            operationTask?.cancel()
            timeoutTask?.cancel()
            operationTask = nil
            timeoutTask = nil
            continuation?.resume(with: result)
            continuation = nil
        }
    }

    private let intentParsingProvider: any IntentParsingProvider
    private let intentValidationService: IntentValidationService
    private let locationResolver: any LocationResolving
    private let routingCoordinator: any RoutingCoordinating
    private let researchIntentAdapter: any AdventureResearchIntentAdaptingV1
    var plannedStartAt: Date? = nil
    var interfaceLanguage: AppLanguage = .english
    private let dynamicResearchClient: (any DynamicResearchPlanning)?
    @ObservationIgnored private var pinnedStart: LocationCandidate?
    /// The kind picked for this attempt. Nil lets the prompt decide.
    /// It lives only as long as the attempt: a new request or Start Over clears it.
    @ObservationIgnored private var attemptRouteType: TrailRouteType?
    /// The request as a one-day route, kept while a multi-day reading came from its words alone.
    private var typedMultiDayOneDayIntent: AdventureIntent?
    /// The answer to "Multi-day tour or day route?" (or "Plan a one-day route instead") for this
    /// attempt. A day route also tells research not to look for places to stay.
    @ObservationIgnored private var attemptTripLength: TripLengthChoice?
    /// Whether the current multi-day question can offer "Plan a one-day route instead".
    var canPlanOneDayInstead: Bool {
        guard case let .awaitingClarification(pending) = state else { return false }
        return pending.intent.routeType == .multiDay && typedMultiDayOneDayIntent != nil
    }
    private let researchPlanningCoordinator:
        any OutdoorAdventurePlanningCoordinatingV1
    private let outdoorEvidenceProvider: any OutdoorRouteEvidenceProviding
    private let operationTimeouts: OperationTimeouts
    private let hikingProfilePlanningAdapter: HikingProfileRoutePlanningAdapterV1
    @ObservationIgnored private let hikingProfileProvider:
        @MainActor @Sendable () -> HikingPreferenceProfileV1?
    @ObservationIgnored private let researchFeatureAvailable:
        @MainActor @Sendable () -> Bool
    @ObservationIgnored private let researchOperationDidFinish:
        @MainActor @Sendable (UUID) -> Void
    private enum OnlinePlanningAction {
        case start(String, pinnedStart: LocationCandidate?, routeType: TrailRouteType?)
        case answer(ClarificationAnswer)
        case retry
        case oneDayInstead
    }

    @ObservationIgnored private let allowsOnlinePlanning: @MainActor () -> Bool
    private var pendingOnlinePlanningAction: OnlinePlanningAction?
    var needsOnlinePlanningConsent: Bool { pendingOnlinePlanningAction != nil }

    @ObservationIgnored private let attemptIDProvider: @MainActor () -> UUID
    @ObservationIgnored private var activeRequestID: UUID?
    @ObservationIgnored private var planningTaskID: UUID?
    @ObservationIgnored private var planningTask: Task<Void, Never>?
    @ObservationIgnored private var outdoorEvidenceTask: Task<Void, Never>?
    @ObservationIgnored private(set) var outdoorEvidenceBySuggestionID: [
        UUID: OutdoorRouteEvidenceSnapshot
    ] = [:]

    private(set) var state: State = .idle(prompt: "")
#if DEBUG
    private(set) var generationDebugError: String?
#endif

    var phase: Phase {
        switch state {
        case .idle, .editing:
            .home
        case .understanding, .resolvingLocations, .generatingRoutes, .preparingSuggestions:
            .generating
        case .awaitingClarification:
            .clarification
        case .suggestionsReady:
            .suggestions
        case .noRoutes, .recoverableError, .cancelled:
            .recovery
        }
    }

    /// What the AI intent step understood, once a request has been parsed.
    var understanding: IntentUnderstanding? {
        switch state {
        case let .resolvingLocations(prepared):
            prepared.intent.understanding
        case let .generatingRoutes(resolved), let .preparingSuggestions(resolved):
            resolved.prepared.intent.understanding
        case let .suggestionsReady(success):
            success.understanding
        default:
            nil
        }
    }

    var prompt: String {
        switch state {
        case let .idle(prompt), let .editing(prompt):
            prompt
        case let .understanding(attempt):
            attempt.originalPrompt
        case let .awaitingClarification(clarification):
            clarification.originalPrompt
        case let .resolvingLocations(attempt):
            attempt.originalPrompt
        case let .generatingRoutes(attempt), let .preparingSuggestions(attempt):
            attempt.prepared.originalPrompt
        case let .suggestionsReady(success):
            success.originalPrompt
        case let .noRoutes(recovery), let .recoverableError(recovery), let .cancelled(recovery):
            recovery.originalPrompt
        }
    }

    var suggestions: [RouteSuggestion] {
        guard case let .suggestionsReady(success) = state else { return [] }
        return success.suggestions
    }

    var suggestionNotice: String? {
        guard case let .suggestionsReady(success) = state else { return nil }
        return success.notice
    }

    var researchPlanningContext: ResearchPlanningContext? {
        guard case let .suggestionsReady(success) = state else { return nil }
        return success.researchContext
    }

    var currentClarification: PendingClarification? {
        guard case let .awaitingClarification(clarification) = state else { return nil }
        return clarification
    }

    var currentRecovery: PlanningRecovery? {
        switch state {
        case let .noRoutes(recovery), let .recoverableError(recovery), let .cancelled(recovery):
            recovery
        default:
            nil
        }
    }

    var isEditing: Bool {
        if case .editing = state { return true }
        return false
    }

    var generationRequestID: UUID? { activeRequestID }

    var generationStages: [GenerationStageState] {
        let activeStage: GenerationStage?
        let failedStage: GenerationStage?
        switch state {
        case .understanding:
            activeStage = .understanding
            failedStage = nil
        case .resolvingLocations:
            activeStage = .locations
            failedStage = nil
        case .generatingRoutes:
            activeStage = .routing
            failedStage = nil
        case .preparingSuggestions:
            activeStage = .preparation
            failedStage = nil
        case let .recoverableError(recovery), let .noRoutes(recovery):
            activeStage = nil
            failedStage = recovery.stage
        default:
            activeStage = nil
            failedStage = nil
        }
        return Self.stageStates(active: activeStage, failed: failedStage)
    }

    var generationFailure: GenerationFailure? {
        guard case let .recoverableError(recovery) = state else { return nil }
        return GenerationFailure(stage: recovery.stage, message: recovery.message)
    }

    var errorMessage: String? {
        guard case let .recoverableError(recovery) = state else { return nil }
        return recovery.message
    }

    var generatedRoute: TrailRoute? { nil }

    var generationStep: Int {
        generationStages.firstIndex { $0.status == .active || $0.status == .failed }
            ?? max(generationStages.lastIndex(where: { $0.status == .completed }) ?? 0, 0)
    }

    var completedGenerationStageCount: Int {
        generationStages.count { $0.status == .completed }
    }

    var generationMessages: [String] {
        generationStages.map(\.title)
    }

    var generationFooter: String {
        "Searching with Apple geocoding · calculating a mapped route"
    }

    init(
        intentParsingProvider: any IntentParsingProvider = IntentParsingProviderFactory.makeDefaultProvider(),
        intentValidationService: IntentValidationService = IntentValidationService(),
        geocodingService: (any GeocodingService)? = nil,
        locationResolver: (any LocationResolving)? = nil,
        routingCoordinator: any RoutingCoordinating = RoutingCoordinator(),
        dynamicResearchClient: (any DynamicResearchPlanning)? = DynamicResearchPlanningClientFactory.makeDefault(),
        researchIntentAdapter: any AdventureResearchIntentAdaptingV1 =
            AdventureResearchIntentAdapterV1(),
        researchPlanningCoordinator:
            any OutdoorAdventurePlanningCoordinatingV1 =
                OutdoorAdventurePlanningCoordinatorV1(),
        researchFeatureAvailable:
            @escaping @MainActor @Sendable () -> Bool = {
                TrailMindBackendConfiguration
                    .researchGuidedPlanningEnabled()
            },
        researchOperationDidFinish:
            @escaping @MainActor @Sendable (UUID) -> Void = { _ in },
        outdoorEvidenceProvider: any OutdoorRouteEvidenceProviding = OutdoorRouteEvidenceProviderFactory.makeDefault(),
        hikingProfilePlanningAdapter: HikingProfileRoutePlanningAdapterV1 =
            HikingProfileRoutePlanningAdapterV1(),
        hikingProfileProvider:
            @escaping @MainActor @Sendable () -> HikingPreferenceProfileV1? = { nil },
        operationTimeouts: OperationTimeouts = .production,
        allowsOnlinePlanning: @escaping @MainActor () -> Bool = { true },
        attemptIDProvider: @escaping @MainActor () -> UUID = { UUID() }
    ) {
        self.intentParsingProvider = intentParsingProvider
        self.intentValidationService = intentValidationService
        if let locationResolver {
            self.locationResolver = locationResolver
        } else if let geocodingService {
            self.locationResolver = LegacyGeocodingLocationResolver(
                geocodingService: geocodingService
            )
        } else {
            // Typed "near me" starts use the device position instead of geocoding "me".
            self.locationResolver = CurrentLocationAwareResolver(
                base: LocationResolutionService(provider: NativeGeocodingService())
            )
        }
        self.routingCoordinator = routingCoordinator
        self.researchIntentAdapter = researchIntentAdapter
        self.dynamicResearchClient = dynamicResearchClient
        self.researchPlanningCoordinator = researchPlanningCoordinator
        self.researchFeatureAvailable = researchFeatureAvailable
        self.researchOperationDidFinish =
            researchOperationDidFinish
        self.outdoorEvidenceProvider = outdoorEvidenceProvider
        self.hikingProfilePlanningAdapter = hikingProfilePlanningAdapter
        self.hikingProfileProvider = hikingProfileProvider
        self.operationTimeouts = operationTimeouts
        self.allowsOnlinePlanning = allowsOnlinePlanning
        self.attemptIDProvider = attemptIDProvider
    }

    func startPlanning(prompt: String) {
        startPlanning(prompt: prompt, pinnedStart: nil)
    }

    /// A pinned start (the phone's position for "From here") is used as the exact
    /// route start instead of geocoding the place named in the prompt.
    func startPlanning(prompt: String, pinnedStart: LocationCandidate?) {
        startPlanning(prompt: prompt, pinnedStart: pinnedStart, routeType: pinnedStart == nil ? nil : .loop)
    }

    /// Plans a route whose kind is already known. The kind applies to this attempt only.
    func startPlanning(prompt: String, routeType: TrailRouteType) {
        startPlanning(prompt: prompt, pinnedStart: nil, routeType: routeType)
    }

    /// Plans with whatever was picked next to the words. Without a kind, the words decide it,
    /// also for a tour from the phone's position.
    func startPlanning(prompt: String, pinnedStart: LocationCandidate?, routeType: TrailRouteType?) {
        invalidateActiveRequest()
        self.pinnedStart = nil
        attemptRouteType = nil
        attemptTripLength = nil
        typedMultiDayOneDayIntent = nil
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else {
            state = .recoverableError(
                PlanningRecovery(
                    originalPrompt: cleanPrompt,
                    message: "Describe where you want to go and what kind of route you want.",
                    stage: .understanding,
                    kind: .invalidPrompt,
                    preparedAttempt: nil
                )
            )
            return
        }
        guard authorize(.start(cleanPrompt, pinnedStart: pinnedStart, routeType: routeType)) else { return }
        self.pinnedStart = pinnedStart
        attemptRouteType = routeType
        beginUnderstanding(prompt: cleanPrompt)
    }

    /// Plans the shown request again from the closer start research found.
    func startPlanning(from start: ResearchRouteStart) {
        guard case let .suggestionsReady(success) = state else { return }
        startPlanning(prompt: start.prompt(success.originalPrompt, interfaceLanguage), pinnedStart: start.candidate(interfaceLanguage))
    }

    /// A route changed by hand takes the place of the proposal it came from. What was
    /// said about the old way does not belong to it any more, so it gets its own card.
    /// The same way with other days stays the proposal it was.
    func replaceRoute(of suggestionID: UUID, with route: TrailRoute) {
        guard case let .suggestionsReady(success) = state,
              let index = success.suggestions.firstIndex(where: { $0.id == suggestionID || $0.route.id == route.id }) else { return }
        var suggestions = success.suggestions
        let old = suggestions[index]
        suggestions[index] = old.route.path == route.path
            ? RouteSuggestion(id: old.id, route: route, explanation: old.explanation, debugMetadata: old.debugMetadata)
            : RouteSuggestion(route: route, explanation: route.dynamicResearchExplanation ?? "")
        state = .suggestionsReady(PlanningSuccess(
            originalPrompt: success.originalPrompt, suggestions: suggestions, notice: success.notice, researchContext: success.researchContext,
            understanding: success.understanding, startNote: success.startNote, closerStart: success.closerStart))
    }

    func startTextRoute(prompt: String) {
        startPlanning(prompt: prompt)
    }

    func answerClarification(_ answer: ClarificationAnswer) {
        guard case let .awaitingClarification(pending) = state else { return }
        // A second tap on "Multi-day tour"/"Day route" can arrive after the next question is
        // already showing (the row is still on screen during the transition): ignore it.
        if case .tripLength = answer, pending.kind != .tripLength { return }
        guard authorize(.answer(answer)) else { return }
        invalidateActiveRequest()
        let requestID = attemptIDProvider()
        // A multi-day tour ends somewhere else: an end that repeats the start is asked again.
        if Self.repeatsMultiDayStart(answer, pending: pending) {
            activeRequestID = nil
            state = .awaitingClarification(pending.asking(
                id: requestID, supportingText: IntentClarificationQuestion.multiDaySameEnd
            ))
            return
        }

        do {
            if case .tripLength = pending.kind {
                guard case let .tripLength(choice) = answer else { throw PlannerIssue.unsupportedClarification }
                try chooseTripLength(choice, pending: pending, requestID: requestID)
                return
            }
            if let preparedAttempt = pending.preparedAttempt,
               case let .location(field) = pending.kind {
                try resumeLocationClarification(
                    answer,
                    pending: pending,
                    preparedAttempt: preparedAttempt,
                    field: field,
                    requestID: requestID
                )
                return
            }
            let mergedIntent = try Self.merge(answer, into: pending.intent, for: pending.kind)
            let validationResult = intentValidationService.validateResult(mergedIntent)
            var retainedSelections = pending.retainedSelections
            if case let .location(field) = pending.kind { retainedSelections.removeValue(forKey: field) }
            try continueAfterValidation(
                validationResult,
                parsedIntent: mergedIntent,
                parserDebugInfo: pending.parserDebugInfo,
                requestID: requestID,
                originalPrompt: pending.originalPrompt,
                selectedLocations: retainedSelections
            )
        } catch {
            transitionToFailure(
                error,
                requestID: nil,
                originalPrompt: pending.originalPrompt,
                stage: .understanding,
                preparedAttempt: nil
            )
        }
    }

    func submitClarification(_ answer: ClarificationAnswer) {
        answerClarification(answer)
    }

    /// Plans a request the words alone made multi-day as the one-day route it would otherwise
    /// have been. Retrying keeps that kind instead of asking the multi-day questions again.
    func planOneDayInstead() {
        guard case let .awaitingClarification(pending) = state, canPlanOneDayInstead,
              let reading = typedMultiDayOneDayIntent, authorize(.oneDayInstead) else { return }
        // A start the user already gave for the tour stays: its words, and the place it resolved
        // to or was picked from a list of matching places, so it is not looked up again.
        let givenStart = pending.intent.startLocationQuery
        let oneDay = givenStart.map { reading.with(start: $0, end: reading.endLocationQuery) } ?? reading
        let resolvedStart = givenStart == nil ? nil
            : pending.preparedAttempt?.selectedLocations[.startLocationQuery]
                ?? pending.retainedSelections[.startLocationQuery]
        invalidateActiveRequest()
        typedMultiDayOneDayIntent = nil
        attemptTripLength = .dayRoute
        let requestID = attemptIDProvider()
        do {
            try continueAfterValidation(
                intentValidationService.validateResult(oneDay),
                parsedIntent: oneDay,
                parserDebugInfo: pending.parserDebugInfo,
                requestID: requestID,
                originalPrompt: pending.originalPrompt,
                selectedLocations: resolvedStart.map { [.startLocationQuery: $0] } ?? [:]
            )
        } catch {
            transitionToFailure(
                error,
                requestID: nil,
                originalPrompt: pending.originalPrompt,
                stage: .understanding,
                preparedAttempt: nil
            )
        }
    }

    static func repeatsMultiDayStart(_ answer: ClarificationAnswer, pending: PendingClarification) -> Bool {
        guard pending.intent.routeType == .multiDay, case .location(.endLocationQuery) = pending.kind else { return false }
        switch answer {
        case let .text(value):
            guard let start = pending.intent.startLocationQuery else { return false }
            return sameText(value, start)
        case let .locationCandidate(candidate):
            return pending.preparedAttempt?.selectedLocations[.startLocationQuery]?.id == candidate.id
        case .routeType, .tripLength:
            return false
        }
    }

    /// "Multi-day tour" takes the multi-day flow; "Day route" plans exactly what main plans for
    /// this prompt. Either answer holds for the rest of the attempt, retries included.
    private func chooseTripLength(_ choice: TripLengthChoice, pending: PendingClarification, requestID: UUID) throws {
        attemptTripLength = choice
        let intent: AdventureIntent
        switch choice {
        case .multiDay:
            intent = Self.applyingStartSuggestion(to: Self.applying(.multiDay, to: pending.intent))
        case .dayRoute:
            typedMultiDayOneDayIntent = nil
            intent = pending.intent
        }
        try continueAfterValidation(
            intentValidationService.validateResult(intent),
            parsedIntent: intent,
            parserDebugInfo: pending.parserDebugInfo,
            requestID: requestID,
            originalPrompt: pending.originalPrompt
        )
    }

    /// Asks for the end of a multi-day tour again when it resolved to the start's place. The
    /// resolved start (also one picked from a list of matching places) stays; only the end goes.
    func askForADifferentMultiDayEnd(_ prepared: PreparedAttempt, requestID: UUID) {
        guard isActive(requestID) else { return }
        activeRequestID = nil
        state = .awaitingClarification(Self.differentMultiDayEndQuestion(
            prepared.clearing(.endLocationQuery, id: requestID)
        ))
    }

    /// The end question for an attempt whose end was refused (`awaitsDifferentEnd`).
    static func differentMultiDayEndQuestion(_ kept: PreparedAttempt) -> PendingClarification {
        PendingClarification(
            id: kept.id,
            originalPrompt: kept.originalPrompt,
            intent: kept.intent,
            validation: kept.validation,
            parserDebugInfo: kept.parserDebugInfo,
            question: IntentClarificationQuestion.multiDayEnd,
            kind: .location(.endLocationQuery),
            supportingText: IntentClarificationQuestion.multiDaySameEnd,
            locationCandidates: [],
            allowsFreeText: true,
            preparedAttempt: kept
        )
    }

    func retryGeneration() {
        guard let recovery = currentRecovery, authorize(.retry) else { return }
        invalidateActiveRequest()
        if let preparedAttempt = recovery.preparedAttempt {
            let freshAttempt = preparedAttempt.withID(attemptIDProvider())
            // A refused end is never looked up again: the end question returns, start kept.
            guard !freshAttempt.awaitsDifferentEnd else {
                state = .awaitingClarification(Self.differentMultiDayEndQuestion(freshAttempt))
                return
            }
            state = .resolvingLocations(freshAttempt)
            launchAttempt(id: freshAttempt.id)
        } else if let clarification = recovery.retainedClarification {
            // A resolved or picked place is never looked up or offered again: the question
            // returns with it kept.
            state = .awaitingClarification(clarification.withID(attemptIDProvider()))
        } else {
            beginUnderstanding(prompt: recovery.originalPrompt)
        }
    }

    private func authorize(_ action: OnlinePlanningAction) -> Bool {
        guard allowsOnlinePlanning() else {
            pendingOnlinePlanningAction = action
            return false
        }
        return true
    }

    func resumeAfterOnlinePlanningConsent() {
        guard allowsOnlinePlanning(), let action = pendingOnlinePlanningAction else { return }
        dismissOnlinePlanningConsent()
        switch action {
        case let .start(prompt, start, routeType): startPlanning(prompt: prompt, pinnedStart: start, routeType: routeType)
        case let .answer(answer): answerClarification(answer)
        case .retry: retryGeneration()
        case .oneDayInstead: planOneDayInstead()
        }
    }

    func dismissOnlinePlanningConsent() {
        pendingOnlinePlanningAction = nil
    }

    func onlinePlanningConsentDidChange() {
        guard !allowsOnlinePlanning() else { return }
        if activeRequestID != nil { cancelGeneration() }
        outdoorEvidenceTask?.cancel()
        outdoorEvidenceTask = nil
    }

    func editRequest() {
        let retainedPrompt = prompt
        invalidateActiveRequest()
        state = .editing(prompt: retainedPrompt)
    }

    func cancelGeneration() {
        let recovery: PlanningRecovery
        switch state {
        case let .understanding(attempt):
            recovery = cancelledRecovery(prompt: attempt.originalPrompt, stage: .understanding, prepared: nil)
        case let .awaitingClarification(pending):
            recovery = cancelledRecovery(
                prompt: pending.originalPrompt,
                stage: pending.preparedAttempt == nil ? .understanding : .locations,
                prepared: pending.preparedAttempt,
                clarification: pending.preparedAttempt == nil && !pending.retainedSelections.isEmpty ? pending : nil
            )
        case let .resolvingLocations(prepared):
            recovery = cancelledRecovery(prompt: prepared.originalPrompt, stage: .locations, prepared: prepared)
        case let .generatingRoutes(resolved):
            recovery = cancelledRecovery(prompt: resolved.prepared.originalPrompt, stage: .routing, prepared: resolved.prepared)
        case let .preparingSuggestions(resolved):
            recovery = cancelledRecovery(prompt: resolved.prepared.originalPrompt, stage: .preparation, prepared: resolved.prepared)
        default:
            return
        }
        invalidateActiveRequest()
        state = .cancelled(recovery)
    }

    func reset() {
        invalidateActiveRequest()
        pinnedStart = nil
        attemptRouteType = nil
        attemptTripLength = nil
        typedMultiDayOneDayIntent = nil
        state = .idle(prompt: "")
    }

    func dismissError() {
        editRequest()
    }

    func consumeGeneratedRoute() -> TrailRoute? { nil }

    #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
    /// A decoded private probe result still requires actual technical acceptance.
    /// This only changes existing local presentation state, never starts work.
    func rejectUnacceptedOwnerProbeSuggestions() {
        guard case .suggestionsReady = state else { return }
        transitionToFailure(PlannerIssue.unverifiedRoutes, requestID: nil,
            originalPrompt: prompt, stage: .preparation, preparedAttempt: nil)
    }
    #endif

    /// Compatibility waiter used by deterministic tests; planning starts at submission.
    func generate() async {
        let task = planningTask
        await task?.value
    }

#if DEBUG
    /// Evaluates the same availability gate used by the production research
    /// decision without starting any planning, authorization, or routing work.
    func stagingProofEvaluateResearchGuidedPlanningGate() -> Bool {
        researchGuidedPlanningIsAvailable()
    }

    /// Captures the exact in-flight attempt so proof-only cancellation can
    /// await quiescence even after `cancelGeneration()` clears model state.
    func stagingProofPlanningTaskForQuiescence() -> Task<Void, Never>? {
        planningTask
    }
#endif

    private func beginUnderstanding(prompt: String) {
#if DEBUG
        generationDebugError = nil
#endif
        let attempt = PlanningAttempt(id: attemptIDProvider(), originalPrompt: prompt)
        state = .understanding(attempt)
        launchAttempt(id: attempt.id)
    }

    private func launchAttempt(id: UUID) {
        planningTask?.cancel()
        activeRequestID = id
        planningTaskID = id
        planningTask = Task { [weak self] in
            await self?.runAttempt(requestID: id)
        }
    }

    private func launchOutdoorEvidenceFetch(for suggestions: [RouteSuggestion]) {
        outdoorEvidenceTask?.cancel()
        guard outdoorEvidenceProvider.collectionEnabled else {
            outdoorEvidenceTask = nil
            outdoorEvidenceBySuggestionID = [:]
            return
        }
        let candidates = suggestions.compactMap { suggestion -> OutdoorEvidencePostRoutingCandidate? in
            guard suggestion.route.isVerifiedRoutedResult,
                  case let .routed(provenance) = suggestion.route.provenance,
                  suggestion.route.path.count >= 2
            else { return nil }
            return OutdoorEvidencePostRoutingCandidate(
                suggestionID: suggestion.id,
                query: OutdoorRouteEvidenceQuery(
                    routeFingerprint: provenance.factFingerprint,
                    geometry: suggestion.route.path
                )
            )
        }
        guard !candidates.isEmpty else {
            outdoorEvidenceTask = nil
            return
        }
        let expectedSuggestionIDs = Set(suggestions.map(\.id))
        let collector = OutdoorEvidencePostRoutingCollector(provider: outdoorEvidenceProvider)
        outdoorEvidenceTask = Task { [weak self] in
            let snapshots = await collector.collect(candidates)
            guard !Task.isCancelled, let self,
                  case let .suggestionsReady(success) = self.state,
                  Set(success.suggestions.map(\.id)) == expectedSuggestionIDs
            else { return }
            self.outdoorEvidenceBySuggestionID = snapshots.filter {
                expectedSuggestionIDs.contains($0.key)
            }
            self.outdoorEvidenceTask = nil
        }
    }

    private func invalidateActiveRequest() {
        dismissOnlinePlanningConsent()
        activeRequestID = nil
        planningTaskID = nil
        planningTask?.cancel()
        planningTask = nil
        outdoorEvidenceTask?.cancel()
        outdoorEvidenceTask = nil
        outdoorEvidenceBySuggestionID = [:]
    }
}

private extension PlannerViewModel {
    func resumeLocationClarification(
        _ answer: ClarificationAnswer,
        pending: PendingClarification,
        preparedAttempt: PreparedAttempt,
        field: IntentMissingField,
        requestID: UUID
    ) throws {
        switch answer {
        case let .locationCandidate(candidate):
            guard let providerCandidate = pending.locationCandidates.first(where: { $0.id == candidate.id }) else {
                throw PlannerIssue.unsupportedClarification
            }
            guard providerCandidate.semanticKind.isUsableRouteAnchor else {
                if field == .startLocationQuery, rereadRequest(preparedAttempt, naming: providerCandidate.name) { return }
                activeRequestID = nil
                state = .awaitingClarification(
                    PendingClarification(
                        id: requestID,
                        originalPrompt: pending.originalPrompt,
                        intent: pending.intent,
                        validation: pending.validation,
                        parserDebugInfo: pending.parserDebugInfo,
                        question: field == .endLocationQuery
                            ? "Which specific place in this area should be the destination?"
                            : "Where in this area should the hike start?",
                        kind: pending.kind,
                        supportingText: "Enter a nearby town, valley or trailhead so Wanderful does not route from an arbitrary map center.",
                        locationCandidates: [],
                        allowsFreeText: true,
                        preparedAttempt: preparedAttempt
                    )
                )
                return
            }

            let freshAttempt = preparedAttempt.selecting(
                providerCandidate,
                for: field,
                id: requestID
            )
            state = .resolvingLocations(freshAttempt)
            launchAttempt(id: requestID)

        case .text:
            let mergedIntent = try Self.merge(answer, into: preparedAttempt.intent, for: pending.kind)
            let validationResult = intentValidationService.validateResult(mergedIntent)
            var retainedSelections = preparedAttempt.selectedLocations
            retainedSelections.removeValue(forKey: field)
            try continueAfterValidation(
                validationResult,
                parsedIntent: mergedIntent,
                parserDebugInfo: pending.parserDebugInfo,
                requestID: requestID,
                originalPrompt: pending.originalPrompt,
                selectedLocations: retainedSelections
            )

        case .routeType, .tripLength:
            throw PlannerIssue.unsupportedClarification
        }
    }

    static func clarificationKind(for result: IntentValidationResult) -> ClarificationKind? {
        if result.missingFields.contains(.routeType) {
            return .routeType
        }

        if result.missingFields.contains(.startLocationQuery) {
            return .location(.startLocationQuery)
        }
        if result.missingFields.contains(.regionQuery) {
            return .location(.regionQuery)
        }
        if result.missingFields.contains(.endLocationQuery) {
            return .location(.endLocationQuery)
        }
        return nil
    }

    static func merge(
        _ answer: ClarificationAnswer,
        into intent: AdventureIntent,
        for kind: ClarificationKind
    ) throws -> AdventureIntent {
        var routeType = intent.routeType
        var startLocationQuery = intent.startLocationQuery
        var endLocationQuery = intent.endLocationQuery
        var regionQuery = intent.regionQuery
        var preferenceExplicitness = intent.preferenceExplicitness

        switch (kind, answer) {
        case let (.location(field), .text(value)):
            let cleanedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanedValue.isEmpty else { throw PlannerIssue.unsupportedClarification }
            switch field {
            case .startLocationQuery:
                startLocationQuery = cleanedValue
            case .endLocationQuery:
                endLocationQuery = cleanedValue
            case .regionQuery:
                regionQuery = cleanedValue
            case .routeType:
                throw PlannerIssue.unsupportedClarification
            }
        case let (.routeType, .routeType(value)):
            routeType = value
            preferenceExplicitness.routeShape = .specified
        case (.location, .locationCandidate):
            throw PlannerIssue.unsupportedClarification
        default:
            throw PlannerIssue.unsupportedClarification
        }

        // An answered place is the user's own: a suggestion it replaces is no longer in use.
        let understanding = intent.understanding.map {
            Self.keepingSuggestionsInUse($0, start: startLocationQuery, end: endLocationQuery)
        }

        return AdventureIntent(
            rawPrompt: intent.rawPrompt,
            parserSource: intent.parserSource,
            confidence: intent.confidence,
            activityType: intent.activityType,
            routeType: routeType,
            startLocationQuery: startLocationQuery,
            endLocationQuery: endLocationQuery,
            regionQuery: regionQuery,
            targetDistanceKm: intent.targetDistanceKm,
            targetDurationMinutes: intent.targetDurationMinutes,
            difficulty: intent.difficulty,
            desiredFeatures: intent.desiredFeatures,
            avoidFeatures: intent.avoidFeatures,
            mustHaveResearchExperiences:
                intent.mustHaveResearchExperiences,
            preferredResearchExperiences:
                intent.preferredResearchExperiences,
            maximumElevationGainMeters:
                intent.maximumElevationGainMeters,
            transportMode: intent.transportMode,
            preferenceExplicitness: preferenceExplicitness,
            understanding: understanding
        )
    }

    static func stageStates(
        active activeStage: GenerationStage?,
        failed failedStage: GenerationStage?
    ) -> [GenerationStageState] {
        let titles = [
            "Understanding your route request",
            "Finding the start and destination",
            "Calculating the outdoor route",
            "Preparing the map and route details"
        ]
        return zip(GenerationStage.allCases, titles).map { stage, title in
            let status: GenerationStageStatus
            if stage == failedStage {
                status = .failed
            } else if let failedStage, stage.rawValue < failedStage.rawValue {
                status = .completed
            } else if stage == activeStage {
                status = .active
            } else if let activeStage, stage.rawValue < activeStage.rawValue {
                status = .completed
            } else {
                status = .pending
            }
            return GenerationStageState(stage: stage, title: title, status: status)
        }
    }

}

extension PlannerViewModel {
    /// An explicit choice wins over what the prompt seemed to say: "Ilsenburg zum Brocken"
    /// can read as a loop to the summit, but a picked "Strecke" must stay point to point.
    /// A loop keeps no separate destination. A route with a destination reads a missing one
    /// from the prompt's own "von … nach/zum …" wording; validation asks if that fails too.
    ///
    /// Without a picked kind, a remote reading that counts several days and reads nothing
    /// one-day (`MultiDayReading.automatic`) takes the same path as a picked "Mehrtägig".
    /// Pass `readsMultiDay: false` once the user has answered "Day route".
    static func applying(
        _ choice: TrailRouteType?, to intent: AdventureIntent,
        pinnedStartName: String? = nil, readsMultiDay: Bool = true
    ) -> AdventureIntent {
        let automatic: Bool = if readsMultiDay, case .automatic = multiDayReading(for: intent) { true } else { false }
        let choice = choice ?? (automatic ? .multiDay : pinnedStartName == nil ? nil : intent.routeType)
        guard let choice, choice != intent.routeType || pinnedStartName != nil else { return intent }
        var preferenceExplicitness = intent.preferenceExplicitness
        var startLocationQuery = pinnedStartName ?? intent.startLocationQuery
        var endLocationQuery = choice == .loop ? nil : intent.endLocationQuery
        // With an end of its own to suggest, the intent step has read that the finish is open.
        if choice != .loop, endLocationQuery?.isEmpty ?? true, intent.understanding?.startSuggestion?.end == nil,
           let local = try? RoutePromptParser().parse(intent.rawPrompt),
           local.routeType != .loop, let localEnd = local.endLocationQuery, !localEnd.isEmpty {
            endLocationQuery = localEnd
            if startLocationQuery?.isEmpty ?? true { startLocationQuery = local.startLocationQuery }
        }
        var targetDurationMinutes = intent.targetDurationMinutes
        if choice == .multiDay {
            // A trail's name is no place to start or end a multi-day tour ("auf dem Rennsteig"
            // must not start on a street called Rennsteig); validation then asks for a real one.
            // Only here: the intent keeps main's reading, so "Day route" and older apps keep it.
            if pinnedStartName == nil, let start = startLocationQuery, isTrailOnly(start, in: intent) {
                startLocationQuery = nil
            }
            if let end = endLocationQuery, isTrailOnly(end, in: intent) {
                endLocationQuery = nil
            }
            // A whole trip's time is no per-route target, and planning accepts at most one day.
            if let minutes = targetDurationMinutes, minutes > 1_440 { targetDurationMinutes = nil }
        }
        preferenceExplicitness.routeShape = .specified
        return AdventureIntent(
            rawPrompt: intent.rawPrompt,
            parserSource: intent.parserSource,
            confidence: intent.confidence,
            activityType: intent.activityType,
            routeType: choice,
            startLocationQuery: startLocationQuery,
            endLocationQuery: endLocationQuery,
            regionQuery: intent.regionQuery,
            targetDistanceKm: intent.targetDistanceKm,
            targetDurationMinutes: targetDurationMinutes,
            difficulty: intent.difficulty,
            desiredFeatures: intent.desiredFeatures,
            avoidFeatures: intent.avoidFeatures,
            mustHaveResearchExperiences: intent.mustHaveResearchExperiences,
            preferredResearchExperiences: intent.preferredResearchExperiences,
            maximumElevationGainMeters: intent.maximumElevationGainMeters,
            transportMode: intent.transportMode,
            preferenceExplicitness: preferenceExplicitness,
            understanding: intent.understanding
        )
    }

    /// When the user named only an area ("3 Tage in der Sächsischen Schweiz"), plan from the start
    /// (and, for a multi-day tour or a journey, the end) the intent step suggested for that area
    /// instead of asking for it. A place the user wrote, picked or answered always wins: only a
    /// missing start, or a loop start that merely repeats the area's name, is replaced.
    static func applyingStartSuggestion(to intent: AdventureIntent) -> AdventureIntent {
        guard intent.parserSource == .remoteAI, var understanding = intent.understanding,
              let suggestion = understanding.startSuggestion else { return intent }
        func blank(_ value: String?) -> Bool {
            value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        }
        var startLocationQuery = intent.startLocationQuery
        var endLocationQuery = intent.endLocationQuery
        let startIsOnlyTheArea = intent.regionQuery.map { region in
            startLocationQuery.map { sameText($0, region) } ?? false
        } ?? false
        if blank(startLocationQuery) || startIsOnlyTheArea,
           !(endLocationQuery.map { sameText($0, suggestion.start) } ?? false) {
            startLocationQuery = suggestion.start
            understanding.suggestedStartInUse = suggestion.start
        }
        if intent.routeType != .loop, blank(endLocationQuery), let end = suggestion.end,
           !(startLocationQuery.map { sameText($0, end) } ?? false) {
            endLocationQuery = end
            understanding.suggestedEndInUse = end
        }
        guard startLocationQuery != intent.startLocationQuery || endLocationQuery != intent.endLocationQuery
        else { return intent }
        return AdventureIntent(
            rawPrompt: intent.rawPrompt,
            parserSource: intent.parserSource,
            confidence: intent.confidence,
            activityType: intent.activityType,
            routeType: intent.routeType,
            startLocationQuery: startLocationQuery,
            endLocationQuery: endLocationQuery,
            regionQuery: intent.regionQuery,
            targetDistanceKm: intent.targetDistanceKm,
            targetDurationMinutes: intent.targetDurationMinutes,
            difficulty: intent.difficulty,
            desiredFeatures: intent.desiredFeatures,
            avoidFeatures: intent.avoidFeatures,
            mustHaveResearchExperiences: intent.mustHaveResearchExperiences,
            preferredResearchExperiences: intent.preferredResearchExperiences,
            maximumElevationGainMeters: intent.maximumElevationGainMeters,
            transportMode: intent.transportMode,
            preferenceExplicitness: intent.preferenceExplicitness,
            understanding: understanding
        )
    }

    /// "In meiner Nähe" or "from here" without any place: the tour starts at the phone's
    /// position instead of asking where. A start or an area the request names always wins.
    static func startingNearby(_ intent: AdventureIntent, language: AppLanguage) -> AdventureIntent {
        func blank(_ value: String?) -> Bool {
            value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        }
        guard blank(intent.startLocationQuery), blank(intent.regionQuery), startsNearby(intent.rawPrompt) else { return intent }
        return intent.with(start: CurrentLocationAwareResolver.query(in: language), end: intent.endLocationQuery)
    }

    /// Whether the words ask for a tour around the person. Only used when they name no place:
    /// "in der Nähe von Goslar" is read as Goslar.
    static func startsNearby(_ prompt: String) -> Bool {
        var words = " " + LocationLanguageContext.normalizedWords(prompt) + " "
        for away in [" weit von hier ", " weg von hier ", " far from here ", " away from here "] {
            words = words.replacingOccurrences(of: away, with: " ")
        }
        return [
            " in meiner nahe ", " in meiner naheren umgebung ", " in meiner umgebung ", " in meiner gegend ", " in unserer nahe ",
            " hier in der ", " von hier ", " ab hier ", " bei mir ", " bei uns ", " um mich herum ", " in der nahe ",
            " near me ", " close to me ", " around me ", " nearby ", " near here ", " around here ", " from here ", " in my area "
        ].contains(where: words.contains)
    }

    /// Drops the "suggested" label from a start or end the user has since replaced with a place
    /// of their own, so their answer is never shown as Wanderful's suggestion.
    static func keepingSuggestionsInUse(
        _ understanding: IntentUnderstanding, start: String?, end: String?
    ) -> IntentUnderstanding {
        var understanding = understanding
        if let suggested = understanding.suggestedStartInUse, !(start.map { sameText($0, suggested) } ?? false) {
            understanding.suggestedStartInUse = nil
        }
        if let suggested = understanding.suggestedEndInUse, !(end.map { sameText($0, suggested) } ?? false) {
            understanding.suggestedEndInUse = nil
        }
        return understanding
    }

    /// Decision table (no route kind picked):
    /// - remote reading without `durationDays` → `.none`, exactly as on main (the local words are
    ///   never consulted on a remote reading);
    /// - remote `durationDays` ≥ 2 and no one-day signal → `.automatic` (the multi-day flow);
    /// - remote `durationDays` ≥ 2 next to a one-day signal (a loop, a target of at most 60 km
    ///   or 12 h) → `.ask`;
    /// - no remote reading (local fallback) and the narrow local reader sees several days → `.ask`.
    static func multiDayReading(for intent: AdventureIntent) -> MultiDayReading {
        switch intent.parserSource {
        case .remoteAI:
            guard let days = intent.understanding?.requestedDays else { return .none }
            return hasOneDaySignals(intent) ? .ask(days: days) : .automatic(days: days)
        case .localRuleBased:
            return MultiDayPromptReading.requestedDays(in: intent.rawPrompt).map { .ask(days: $0) } ?? .none
        }
    }

    /// A shape or size that reads like one day: a loop the intent step named (not the app's
    /// default for a missing shape), at most 60 km or at most 12 hours.
    static func hasOneDaySignals(_ intent: AdventureIntent) -> Bool {
        (intent.routeType == .loop && intent.understanding?.routeShapeUnstated != true)
            || (intent.targetDistanceKm.map { $0 <= 60 } ?? false)
            || (intent.targetDurationMinutes.map { $0 <= 720 } ?? false)
    }

    /// Whether a start or end is only the name of a trail the user wants to follow: a named
    /// trail of the reading, or an endpoint the backend reported as one (`trailEndpoints`;
    /// the backend deduplicates `namedTrails` against the endpoints, as on main).
    static func isTrailOnly(_ place: String, in intent: AdventureIntent) -> Bool {
        guard let understanding = intent.understanding else { return false }
        return (understanding.namedTrails + understanding.trailEndpoints).contains { sameText($0, place) }
    }

    static func prompt(_ original: String, naming area: String) -> String? {
        let area = area.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = LocationLanguageContext.normalizedWords(String(area.split(separator: ",").first ?? ""))
        guard !name.isEmpty else { return nil }
        guard !LocationLanguageContext.normalizedWords(original).contains(name) else { return lookingAround(original, area: area) }
        return original.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,"))) + ", " + area
    }

    /// "ab Sächsische Schweiz" asks for a start somewhere in the Sächsische Schweiz.
    private static func lookingAround(_ original: String, area: String) -> String? {
        let name = area.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? area
        let pattern = "(?<![\\p{L}\\p{N}])(ab|von|vom|from)\\s+(?:(?:der|dem|the)\\s+)?" + NSRegularExpression.escapedPattern(for: name) + "(?![\\p{L}\\p{N}])"
        guard let found = original.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let isEnglish = original[found].lowercased().hasPrefix("from")
        return original.replacingCharacters(in: found, with: isEnglish ? "in the \(name) area" : "in der Region \(name)")
    }

    /// A place Wanderful came up with is never asked back ("Which Bad Schandau?"): nobody could
    /// answer that. The map search often stumbles over the added area, so the name is looked up
    /// once more on its own, close to where the first answers or the area lie.
    func settleSuggestion(_ resolution: LocationResolution, for context: LocationQueryContext, in region: String?) async throws -> LocationResolution {
        var known: [LocationCandidate]
        switch resolution {
        case .resolved, .unavailable: return resolution
        case .noResults: known = []
        case let .needsClarification(clarification): known = clarification.candidates.filter(\.semanticKind.isUsableRouteAnchor)
        }
        func lookUp(_ query: String, near: Coordinate?) async throws -> LocationResolution {
            let again = LocationQueryContext(originalQuery: query, originalPrompt: context.originalPrompt, localeIdentifier: context.localeIdentifier,
                                             routeType: context.routeType, activityType: context.activityType, requestedField: context.requestedField,
                                             preferredCoordinate: near, requiresAccessibleStart: context.requiresAccessibleStart)
            return try await withTimeout(seconds: operationTimeouts.geocodingSeconds) { try await self.locationResolver.resolve(again) }
        }
        func meters(_ a: Coordinate, _ b: Coordinate) -> Double {
            CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
        }
        if let start = context.preferredCoordinate {
            known.removeAll { LocationResolutionPolicy.endpointsExceedRouteLimit(start: start, end: $0.coordinate) }
        }
        var center = known.first?.coordinate, reach = 40_000.0
        if center == nil, let region {
            center = switch try await lookUp(region, near: context.preferredCoordinate) {
            case let .resolved(area): area.coordinate
            case let .needsClarification(clarification): clarification.candidates.first?.coordinate
            case .noResults, .unavailable: nil
            }
            reach = 80_000
        }
        if center == nil, let start = context.preferredCoordinate {
            center = start
            reach = LocationResolutionPolicy.maximumEndpointDistanceMeters
        }
        let name = context.originalQuery.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        if !name.isEmpty, !Self.sameText(name, context.originalQuery) {
            let found: [LocationCandidate] = switch try await lookUp(name, near: center) {
            case let .resolved(place): [place]
            // Several places of that name: only a known area can tell them apart.
            case let .needsClarification(clarification): center == nil ? [] : clarification.candidates
            case .noResults, .unavailable: []
            }
            known = found.filter { place in
                place.semanticKind.isUsableRouteAnchor && center.map { meters(place.coordinate, $0) <= reach } ?? true
            } + known
        }
        // "Kurort Rathen" is "Rathen" on the map.
        func plain(_ name: String?) -> String { LocationLanguageContext.withoutPlaceTitle(LocationLanguageContext.normalizedWords(name ?? "")) }
        let wanted = plain(name)
        let best = known.first { plain($0.name) == wanted }
            ?? known.first { LocationLanguageContext.normalizedWords($0.displayName).contains(wanted) }
            ?? known.first { plain($0.locality) == wanted }
        return best.map(LocationResolution.resolved) ?? resolution
    }

    /// Whether a typed start turned out to be no place to set off from: a region, a park or
    /// nothing the map search knows.
    static func isOnlyAnArea(_ resolution: LocationResolution, query: String) -> Bool {
        switch resolution {
        case let .resolved(candidate):
            !candidate.semanticKind.isUsableRouteAnchor
        case let .needsClarification(clarification):
            LocationLanguageContext.broadRegion(in: query) != nil
                || !(clarification.candidates.first?.semanticKind.isUsableRouteAnchor ?? false)
        case .noResults:
            true
        case .unavailable:
            false
        }
    }

    /// Says where the loop begins and why, using only what was measured.
    static func startNote(for start: ResearchRouteStart, area: String, areaCenter: Coordinate, understanding: IntentUnderstanding?,
                          wishesForest: Bool, language: AppLanguage) -> String {
        let place = start.label(language), german = language == .german
        if understanding?.mustVisitPlaces.isEmpty == false {
            return german ? "Start: \(place). Näher am Ziel, damit die Runde eine normale Tagestour bleibt."
                : "Start: \(place). Closer to the goal, so the loop stays a normal day out."
        }
        let name = area.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? area
        let kilometers = max(1, Int((start.distance(from: areaCenter) / 1_000).rounded()))
        let reason = wishesForest
            ? (german ? "damit mehr von der Runde im Wald liegt" : "so more of the loop is in the woods")
            : (german ? "damit weniger von der Runde durch den Ort führt" : "so less of the loop runs through town")
        return german ? "Start: \(place). Etwa \(kilometers) km von \(name) entfernt, \(reason)."
            : "Start: \(place). About \(kilometers) km from \(name), \(reason)."
    }

    static func sameText(_ lhs: String, _ rhs: String) -> Bool {
        func folded(_ value: String) -> String {
            value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return folded(lhs) == folded(rhs)
    }

    /// Research mode stops here; only the pre-existing unsupported-adapter path
    /// may proceed to standard routing. Preserve the typed cause for recovery.
    static func researchStopReason(
        outcome: ResearchPlanningContext.Outcome?,
        routableHighlightAccessEnabled: Bool
    ) -> ResearchPlanningContext.LegacyFallbackReason? {
        guard routableHighlightAccessEnabled,
              case let .legacyFallback(reason)? = outcome,
              reason != .adapterUnsupported else { return nil }
        return reason
    }

    static func recoveryKind(for error: Error, stage: GenerationStage) -> RecoveryKind {
        if error is DynamicResearchServiceFailure { return .routing }
        if let failure = error as? OutdoorAdventurePlanningClientFailure {
            switch failure {
            case .timedOut: return .timedOut
            case .invalidResponse, .responseTooLarge: return .unverified
            default: return .routing
            }
        }
        if let reason = error as? ResearchPlanningContext.LegacyFallbackReason {
            return switch reason {
            case .coordinatorFailure(.timedOut): .timedOut
            case .invalidResearchResult, .coordinatorFailure(.invalidResult): .unverified
            default: .routing
            }
        }
        if let issue = error as? PlannerIssue {
            return switch issue {
            case .timedOut:
                .timedOut
            case .invalidIntent, .unsupportedClarification:
                .malformedIntent
            case .remoteIntentUnavailable:
                .intentUnavailable
            case .unverifiedRoutes:
                .unverified
            }
        }
        if error is RoutePromptParserError || error is IntentValidationError {
            return .malformedIntent
        }
        #if DEBUG
        if error is RemoteAIIntentParsingProvider.ProviderError {
            return .intentUnavailable
        }
        #endif
        if error is GeocodingServiceError {
            return .geocoding
        }
        if error is RouteEligibilityError {
            return .unverified
        }
        if error is GraphHopperError || error is RoutingError {
            return .routing
        }
        if error is URLError {
            return stage == .understanding ? .intentUnavailable : .routing
        }
        return .unexpected
    }

    static let researchSourcesUnavailableNotice =
        "Researched highlights are unavailable right now. These are standard loop routes based on real paths; requested features are preferences, not verified."

    /// Personal iPhone test builds only: when research sources fail, plan standard
    /// GraphHopper routes instead of stopping. Ordinary builds keep the strict stop.
    static func personalTestFallsBackToStandardRouting(after error: Error) -> Bool {
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        guard OwnerPhoneTestConfiguration.load() != nil else { return false }
        if let failure = error as? DynamicResearchServiceFailure { return failure.allowsStandardRoutingFallback }
        guard let failure = error as? OutdoorAdventurePlanningClientFailure else { return false }
        // "No fitting route" is an answer, not an outage. The other engine has no key in these builds and would only hide it.
        return [.unavailable, .timedOut, .rejected, .invalidResponse].contains(failure)
        #else
        return false
        #endif
    }

    static func userMessage(for error: Error) -> String {
        if let failure = error as? DynamicResearchServiceFailure {
            return failure.message
        }
        if let error = error as? AppAttestServiceError {
            return error.localizedDescription
        }
        if let error = error as? DynamicResearchConfigurationFailure {
            return error.localizedDescription
        }
        if let failure = error as? OutdoorAdventurePlanningClientFailure {
            return (failure.errorDescription ?? "Route planning is unavailable.") + " No extra route search was started."
        }
        if let reason = error as? ResearchPlanningContext.LegacyFallbackReason {
            let message: String = switch reason {
            case .coordinatorFailure(.timedOut):
                "Route planning took too long to respond. Your request may still be suitable."
            case .coordinatorFailure(.unavailable):
                "The planning service couldn’t complete your request right now."
            case .coordinatorFailure(.authorizationFailed):
                "Wanderful couldn’t access route planning with this session. Check your planning access before continuing."
            case .coordinatorFailure(.rateLimited):
                "The planning service has reached its request limit. Please wait before trying again."
            case .coordinatorFailure(.rejected):
                "The planning service couldn’t accept this request."
            case .coordinatorUnsupported, .adapterUnsupported:
                "This kind of route request isn’t supported by research planning yet."
            case .noViableRoute:
                "No fitting route was found among the researched options. You can adjust the distance, start location, or preferences."
            case .invalidResearchResult, .coordinatorFailure(.invalidResult):
                "Wanderful couldn’t verify the planning result."
            }
            return message + " No extra route search was started."
        }
        if let issue = error as? PlannerIssue {
            return switch issue {
            case let .invalidIntent(message):
                message
            case .timedOut:
                "This route is taking longer than expected. Try again, shorten the distance, or choose a nearby trailhead."
            case .remoteIntentUnavailable:
                "AI route understanding is unavailable right now. No route was generated. Please try again later."
            case .unverifiedRoutes:
                "Wanderful couldn’t verify the returned route. Try again or edit the request."
            case .unsupportedClarification:
                "Wanderful couldn’t apply that clarification without changing your request. Edit the prompt and try again."
            }
        }
        if let error = error as? RoutePromptParserError {
            return error.localizedDescription
        }
        if let error = error as? IntentValidationError {
            return error.localizedDescription
        }
        if error is RemoteAIIntentParsingProvider.ProviderError {
            return "Route understanding isn’t available right now. Try again or edit the request."
        }
        if let error = error as? GeocodingServiceError {
            return switch error {
            case .emptyQuery:
                "Add a start location, then try again."
            case let .noResults(query):
                "Wanderful couldn’t find “\(query)”. Check the spelling or choose a nearby trailhead."
            case .endpointsTooClose:
                "Start and destination are too close together. Choose a more specific destination."
            case .endpointsTooFar:
                "The selected places are more than 200 km apart. Check the start and destination before planning again."
            case let .needsClarification(query):
                "Wanderful needs a more specific town, valley or trailhead for “\(query)”."
            case .network:
                "Wanderful couldn’t reach location search. Check your connection and try again."
            case .requestInProgress:
                "Location search is still busy. Try again in a moment."
            case .unavailable, .failed:
                "Location search isn’t available right now. Try again or edit the place name."
            }
        }
        if let error = error as? GraphHopperError {
            return switch error {
            case let .planningFailure(reason):
                reason.message
            case .missingAPIKey:
                "Live routing isn’t configured yet. Try again after routing setup is complete."
            case .noRouteFound:
                "Wanderful couldn’t find a mapped route between these places. Try a nearby trailhead or edit the request."
            case let .network(message) where message.localizedCaseInsensitiveContains("timed out"):
                "This route is taking longer than expected. Try again, shorten the distance, or choose a nearby trailhead."
            case .network:
                "Wanderful couldn’t reach the routing service. Check your connection and try again."
            case .api, .invalidEndpoint, .invalidResponse, .decoding:
                "Wanderful couldn’t calculate this route. Try again or edit the request."
            }
        }
        if let error = error as? RoutingError {
            return error.localizedDescription
        }
        if error is RouteEligibilityError {
            return "Wanderful couldn’t verify the returned route. Try again or edit the request."
        }
        if let error = error as? URLError {
            return error.code == .timedOut
                ? "This route is taking longer than expected. Try again, shorten the distance, or choose a nearby trailhead."
                : "Wanderful couldn’t connect. Check your network and try again."
        }
        return "Wanderful couldn’t build this route. Try again or edit the request."
    }

}

private extension PlannerViewModel {
    static func isNoRoutesError(_ error: Error) -> Bool {
        if let graphHopperError = error as? GraphHopperError,
           case .noRouteFound = graphHopperError {
            return true
        }
        if let routingError = error as? RoutingError,
           case .loopRouteNotFound = routingError {
            return true
        }
        return false
    }

    func cancelledRecovery(
        prompt: String,
        stage: GenerationStage,
        prepared: PreparedAttempt?,
        clarification: PendingClarification? = nil
    ) -> PlanningRecovery {
        PlanningRecovery(
            originalPrompt: prompt,
            message: "Route planning was cancelled. Your request is still here.",
            stage: stage,
            kind: .unexpected,
            preparedAttempt: prepared,
            retainedClarification: clarification
        )
    }
}

private extension PlannerViewModel {
    static let standardResearchFallbackNotice =
        "A standard routed option was built because research-guided matching was unavailable."

    func researchGuidedPlanningIsAvailable() -> Bool {
        researchFeatureAvailable()
    }

    static func mergedPlanningNotice(
        researchNotice: String?,
        routingNotice: String?
    ) -> String? {
        switch (researchNotice, routingNotice) {
        case (nil, nil):
            nil
        case let (notice?, nil), let (nil, notice?):
            notice
        case let (researchNotice?, routingNotice?)
            where researchNotice == routingNotice:
            researchNotice
        case let (researchNotice?, routingNotice?):
            "\(researchNotice)\n\n\(routingNotice)"
        }
    }

    private func researchPathDecision(
        requestID: UUID,
        preparedAttempt: PreparedAttempt,
        planningRequest: RoutePlanningRequest,
        validatedIntent: ValidatedAdventureIntent,
        startCandidate: LocationCandidate,
        planningContext: ResearchLedPlanningContext
    ) async throws -> ResearchPathDecision {
        guard researchGuidedPlanningIsAvailable() else {
            return .useLegacy(context: nil, notice: nil)
        }

        let adapterResult = researchIntentAdapter.adapt(
            AdventureResearchIntentAdapterInputV1(
                validatedIntent: validatedIntent,
                resolvedStart: startCandidate
            )
        )
        try ensureActive(requestID)

        switch adapterResult {
        case let .unsupported(gaps):
            return .useLegacy(
                context: Self.makeLegacyResearchContext(
                    reason: .adapterUnsupported,
                    adapterGaps: gaps
                ),
                notice: nil
            )

        case let .clarificationRequired(intent, gaps):
            guard adapterResult.satisfiesStateInvariants,
                  let clarificationContext = ResearchClarificationContext(
                    origin: .adapter,
                    adapterGaps: gaps,
                    backendPlanningGaps: [],
                    questions: intent.unresolvedClarificationQuestions
                  )
            else {
                transitionToFailure(
                    PlannerIssue.unsupportedClarification,
                    requestID: requestID,
                    originalPrompt: preparedAttempt.originalPrompt,
                    stage: .routing,
                    preparedAttempt: preparedAttempt
                )
                return .handled
            }
            transitionToResearchClarification(
                clarificationContext,
                requestID: requestID,
                preparedAttempt: preparedAttempt
            )
            return .handled

        case let .ready(intent, gaps):
            // Clarification/profile changes can turn an initially unspecified shape into a loop.
            guard preparedAttempt.intent.parserSource == .remoteAI,
                  preparedAttempt.parserDebugInfo?.remoteSucceeded != false else {
                throw PlannerIssue.remoteIntentUnavailable
            }
            guard adapterResult.satisfiesStateInvariants else {
                return .useLegacy(
                    context: Self.makeLegacyResearchContext(
                        reason: .invalidResearchResult,
                        adapterGaps: gaps
                    ),
                    notice: Self.standardResearchFallbackNotice
                )
            }

            do {
                let result = try await withTimeout(
                    seconds: operationTimeouts.routingSeconds,
                    operationDidFinish: {
                        self.researchOperationDidFinish(requestID)
                    }
                ) {
                    SendableResearchPlanningResult(
                        value: try await self.researchPlanningCoordinator.plan(
                            intent: intent,
                            planningContext: planningContext
                        )
                    )
                }
                try ensureActive(requestID)
                return coordinatorDecision(
                    result.value,
                    requestID: requestID,
                    preparedAttempt: preparedAttempt,
                    planningRequest: planningRequest,
                    submittedIntent: intent,
                    adapterGaps: gaps
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch let failure
                as OutdoorAdventurePlanningCoordinatorFailureV1
                where failure == .invalidResult
            {
                try ensureActive(requestID)
                transitionToFailure(
                    PlannerIssue.unverifiedRoutes,
                    requestID: requestID,
                    originalPrompt:
                        preparedAttempt.originalPrompt,
                    stage: .routing,
                    preparedAttempt: preparedAttempt
                )
                return .handled
            } catch {
                try ensureActive(requestID)
                return .useLegacy(
                    context: Self.makeLegacyResearchContext(
                        reason: .coordinatorFailure(
                            Self.researchCoordinatorFailure(for: error)
                        ),
                        adapterGaps: gaps
                    ),
                    notice: Self.standardResearchFallbackNotice
                )
            }
        }
    }

    private func coordinatorDecision(
        _ result: OutdoorAdventurePlanningCoordinatorResultV1,
        requestID: UUID,
        preparedAttempt: PreparedAttempt,
        planningRequest: RoutePlanningRequest,
        submittedIntent: AdventureResearchIntentV1,
        adapterGaps: [AdventureResearchIntentAdapterGapV1]
    ) -> ResearchPathDecision {
        switch result {
        case let .clarificationRequired(context):
            guard context.state == .clarificationRequired,
                  Self.researchClarificationIntentIsBound(
                    context.normalizedIntent,
                    to: submittedIntent,
                    questions: context.clarificationQuestions
                  ),
                  let clarificationContext = ResearchClarificationContext(
                    origin: .coordinator,
                    adapterGaps: adapterGaps,
                    backendPlanningGaps: context.planningGaps,
                    questions: context.clarificationQuestions
                  )
            else {
                return .useLegacy(
                    context: Self.makeLegacyResearchContext(
                        reason: .invalidResearchResult,
                        adapterGaps: adapterGaps,
                        backendPlanningGaps: context.planningGaps
                    ),
                    notice: Self.standardResearchFallbackNotice
                )
            }
            transitionToResearchClarification(
                clarificationContext,
                requestID: requestID,
                preparedAttempt: preparedAttempt
            )
            return .handled

        case let .unsupported(context):
            guard context.state == .unsupported,
                  Self.researchIntentsAreEquivalent(
                    context.normalizedIntent,
                    submittedIntent
                  )
            else {
                return .useLegacy(
                    context: Self.makeLegacyResearchContext(
                        reason: .invalidResearchResult,
                        adapterGaps: adapterGaps,
                        backendPlanningGaps: context.planningGaps
                    ),
                    notice: Self.standardResearchFallbackNotice
                )
            }
            return .useLegacy(
                context: Self.makeLegacyResearchContext(
                    reason: .coordinatorUnsupported,
                    adapterGaps: adapterGaps,
                    backendPlanningGaps: context.planningGaps
                ),
                notice: Self.standardResearchFallbackNotice
            )

        case let .noViableRoute(context):
            guard context.state == .noViableRoute,
                  Self.researchIntentsAreEquivalent(
                    context.normalizedIntent,
                    submittedIntent
                  )
            else {
                return .useLegacy(
                    context: Self.makeLegacyResearchContext(
                        reason: .invalidResearchResult,
                        adapterGaps: adapterGaps,
                        backendPlanningGaps: context.planningGaps
                    ),
                    notice: Self.standardResearchFallbackNotice
                )
            }
            return .useLegacy(
                context: Self.makeLegacyResearchContext(
                    reason: .noViableRoute,
                    adapterGaps: adapterGaps,
                    backendPlanningGaps: context.planningGaps
                ),
                notice: Self.standardResearchFallbackNotice
            )

        case let .routed(context):
            do {
                let researchContext = try Self.validatedResearchContext(
                    outcome: .routed,
                    routedState: context,
                    planningRequest: planningRequest,
                    submittedIntent: submittedIntent,
                    adapterGaps: adapterGaps
                )
                return .suggestions(
                    context.routeSelection.alternatives.map(\.suggestion),
                    notice: nil,
                    context: researchContext
                )
            } catch {
                return .useLegacy(
                    context: Self.makeLegacyResearchContext(
                        reason: .invalidResearchResult,
                        adapterGaps: adapterGaps,
                        backendPlanningGaps: context.planningGaps,
                        selection: context.routeSelection
                    ),
                    notice: Self.standardResearchFallbackNotice
                )
            }

        case let .partial(context):
            do {
                let researchContext = try Self.validatedResearchContext(
                    outcome: .partial,
                    routedState: context,
                    planningRequest: planningRequest,
                    submittedIntent: submittedIntent,
                    adapterGaps: adapterGaps
                )
                return .suggestions(
                    context.routeSelection.alternatives.map(\.suggestion),
                    notice: "Some requested preferences could not be verified.",
                    context: researchContext
                )
            } catch {
                return .useLegacy(
                    context: Self.makeLegacyResearchContext(
                        reason: .invalidResearchResult,
                        adapterGaps: adapterGaps,
                        backendPlanningGaps: context.planningGaps,
                        selection: context.routeSelection
                    ),
                    notice: Self.standardResearchFallbackNotice
                )
            }
        }
    }

    func transitionToResearchClarification(
        _ context: ResearchClarificationContext,
        requestID: UUID,
        preparedAttempt: PreparedAttempt
    ) {
        guard context.questions.count == 1,
              let question = context.questions.first,
              question.field == .geographicAnchor,
              question.code == .locationRequired ||
                question.code == .startRequired
        else {
            transitionToFailure(
                PlannerIssue.unsupportedClarification,
                requestID: requestID,
                originalPrompt: preparedAttempt.originalPrompt,
                stage: .routing,
                preparedAttempt: preparedAttempt,
                researchClarificationContext: context
            )
            return
        }
        guard isActive(requestID) else { return }

        activeRequestID = nil
        state = .awaitingClarification(
            PendingClarification(
                id: requestID,
                originalPrompt: preparedAttempt.originalPrompt,
                intent: preparedAttempt.intent,
                validation: preparedAttempt.validation,
                parserDebugInfo: preparedAttempt.parserDebugInfo,
                question: "Which specific town, valley or trailhead should the route start from?",
                kind: .location(.startLocationQuery),
                supportingText: "Choose a precise route anchor so Wanderful does not route from an arbitrary map center.",
                locationCandidates: [],
                allowsFreeText: true,
                preparedAttempt: preparedAttempt,
                researchClarificationContext: context
            )
        )
    }

    static func validatedResearchContext(
        outcome: ResearchPlanningContext.Outcome,
        routedState: OutdoorAdventurePlanningRoutedStateV1,
        planningRequest: RoutePlanningRequest,
        submittedIntent: AdventureResearchIntentV1,
        adapterGaps: [AdventureResearchIntentAdapterGapV1]
    ) throws -> ResearchPlanningContext {
        let expectedPlanningState: OutdoorAdventurePlanningStateV1
        switch outcome {
        case .routed:
            expectedPlanningState = .routed
        case .partial:
            expectedPlanningState = .partial
        case .legacyFallback:
            throw PlannerIssue.unverifiedRoutes
        }
        guard routedState.state == expectedPlanningState,
              researchIntentsAreEquivalent(
                routedState.normalizedIntent,
                submittedIntent
              ),
              planningRequest.routeType == .loop,
              planningRequest.activityType == .hiking ||
                planningRequest.activityType == .trailRunning
        else {
            throw PlannerIssue.unverifiedRoutes
        }

        let selection = routedState.routeSelection
        switch outcome {
        case .routed:
            guard routedState.planningGaps.isEmpty,
                  selection.state == .routed,
                  selection.sourceEnvelopeState == .routed
            else {
                throw PlannerIssue.unverifiedRoutes
            }
        case .partial:
            let hasCoherentSelectionState =
                selection.state == .routed &&
                    selection.sourceEnvelopeState == .routed ||
                selection.state == .partial &&
                    selection.sourceEnvelopeState == .partial
            guard hasCoherentSelectionState,
                  !routedState.planningGaps.isEmpty ||
                    selection.state == .partial
            else {
                throw PlannerIssue.unverifiedRoutes
            }
        case .legacyFallback:
            throw PlannerIssue.unverifiedRoutes
        }

        let alternatives = selection.alternatives
        let suggestionIDs = alternatives.map(\.suggestion.id)
        guard !alternatives.isEmpty,
              Set(suggestionIDs).count == suggestionIDs.count
        else {
            throw PlannerIssue.unverifiedRoutes
        }

        var sidecars: [
            UUID: ResearchPlanningContext.AlternativeSidecar
        ] = [:]
        for alternative in alternatives {
            let route = alternative.suggestion.route
            try RouteEligibilityPolicy.validate(
                route,
                for: .productionSuccess
            )
            guard route.isVerifiedRoutedResult,
                  route.activity == planningRequest.activityType,
                  route.routeType == planningRequest.routeType,
                  route.routeType == .loop,
                  alternative.researchProvenance.activity == route.activity,
                  alternative.researchProvenance.routeType == route.routeType,
                  case let .routed(routedProvenance) = route.provenance,
                  routedProvenance.provider == .graphHopper
            else {
                throw PlannerIssue.unverifiedRoutes
            }
            sidecars[alternative.suggestion.id] =
                ResearchPlanningContext.AlternativeSidecar(
                    attemptID: alternative.attemptID,
                    routeResultID: alternative.routeResultID,
                    researchProvenance:
                        alternative.researchProvenance,
                    waypointVisits: alternative.waypointVisits,
                    highlightApproaches: alternative.highlightApproaches
                )
        }

        return ResearchPlanningContext(
            outcome: outcome,
            adapterGaps: adapterGaps,
            backendPlanningGaps: routedState.planningGaps,
            selectionState: selection.state,
            sourceEnvelopeState: selection.sourceEnvelopeState,
            rejectionCounts: selection.rejectionCounts,
            remainingLimitations: selection.remainingLimitations,
            alternativesBySuggestionID: sidecars
        )
    }

    static func researchIntentsAreEquivalent(
        _ returned: AdventureResearchIntentV1,
        _ submitted: AdventureResearchIntentV1
    ) -> Bool {
        researchIntentFieldsAreEquivalent(
            returned,
            submitted,
            comparesAnchor: true,
            comparesQuestions: true
        )
    }

    static func researchClarificationIntentIsBound(
        _ returned: AdventureResearchIntentV1,
        to submitted: AdventureResearchIntentV1,
        questions: [AdventureResearchClarificationQuestionV1]
    ) -> Bool {
        guard !questions.isEmpty,
              Set(returned.unresolvedClarificationQuestions) ==
                Set(questions),
              researchIntentFieldsAreEquivalent(
                returned,
                submitted,
                comparesAnchor: false,
                comparesQuestions: false
              )
        else {
            return false
        }

        if researchGeographicAnchorsAreEquivalent(
            returned.geographicAnchor,
            submitted.geographicAnchor
        ) {
            return true
        }
        guard case let .unresolved(requirement) =
                returned.geographicAnchor
        else {
            return false
        }
        return questions.contains {
            $0.field == .geographicAnchor &&
                Self.clarificationCode($0.code, matches: requirement)
        }
    }

    static func clarificationCode(
        _ code: AdventureResearchClarificationCodeV1,
        matches requirement: AdventureResearchAnchorRequirementV1
    ) -> Bool {
        switch (code, requirement) {
        case (.locationRequired, .locationRequired),
             (.startRequired, .startRequired),
             (.destinationRequired, .destinationRequired):
            true
        default:
            false
        }
    }

    static func researchIntentFieldsAreEquivalent(
        _ returned: AdventureResearchIntentV1,
        _ submitted: AdventureResearchIntentV1,
        comparesAnchor: Bool,
        comparesQuestions: Bool
    ) -> Bool {
        guard returned.activity == submitted.activity,
              !comparesAnchor ||
                researchGeographicAnchorsAreEquivalent(
                    returned.geographicAnchor,
                    submitted.geographicAnchor
                ),
              returned.routeType == submitted.routeType,
              returned.distanceRangeKm == submitted.distanceRangeKm,
              returned.durationRangeMinutes ==
                submitted.durationRangeMinutes,
              returned.maximumElevationGainMeters ==
                submitted.maximumElevationGainMeters,
              returned.maximumTechnicalDifficulty ==
                submitted.maximumTechnicalDifficulty,
              returned.groupContext == submitted.groupContext,
              returned.dateOrSeason == submitted.dateOrSeason,
              returned.overnightRequirements.required ==
                submitted.overnightRequirements.required,
              returned.overnightRequirements.nights ==
                submitted.overnightRequirements.nights,
              returned.transportRequirements ==
                submitted.transportRequirements
        else {
            return false
        }

        let returnedMustHaves = returned.mustHaveExperiences.sorted {
            if $0.experience.rawValue != $1.experience.rawValue {
                return $0.experience.rawValue < $1.experience.rawValue
            }
            return $0.minimumCount < $1.minimumCount
        }
        let submittedMustHaves = submitted.mustHaveExperiences.sorted {
            if $0.experience.rawValue != $1.experience.rawValue {
                return $0.experience.rawValue < $1.experience.rawValue
            }
            return $0.minimumCount < $1.minimumCount
        }

        return returnedMustHaves == submittedMustHaves &&
            Set(returned.preferredExperiences) ==
                Set(submitted.preferredExperiences) &&
            Set(returned.avoidedExperiences) ==
                Set(submitted.avoidedExperiences) &&
            Set(returned.requiredFacilities) ==
                Set(submitted.requiredFacilities) &&
            Set(
                returned.overnightRequirements
                    .allowedAccommodationTypes
            ) ==
                Set(
                    submitted.overnightRequirements
                        .allowedAccommodationTypes
                ) &&
            (!comparesQuestions ||
                Set(returned.unresolvedClarificationQuestions) ==
                    Set(submitted.unresolvedClarificationQuestions))
    }

    static func researchGeographicAnchorsAreEquivalent(
        _ returned: AdventureResearchGeographicAnchorV1,
        _ submitted: AdventureResearchGeographicAnchorV1
    ) -> Bool {
        if returned == submitted {
            return true
        }
        guard
            case let .resolved(
                returnedName,
                returnedCoordinate,
                returnedRegionEntityID
            ) = returned,
            case let .resolved(
                submittedName,
                submittedCoordinate,
                submittedRegionEntityID
            ) = submitted,
            submittedRegionEntityID == nil,
            returnedName == submittedName,
            returnedCoordinate == submittedCoordinate,
            let returnedRegionEntityID,
            reviewedResearchRegionEntityIDV1(
                for: submittedCoordinate
            ) == returnedRegionEntityID.uuidString.lowercased()
        else {
            return false
        }
        return true
    }

    private static func reviewedResearchRegionEntityIDV1(
        for coordinate: AdventureResearchCoordinateV1
    ) -> String? {
        let matches = reviewedResearchRegionsV1.filter {
            $0.contains(coordinate)
        }
        guard matches.count == 1 else {
            return nil
        }
        return matches[0].entityID
    }

    private struct ReviewedResearchRegionV1 {
        let entityID: String
        let latitudeRange: ClosedRange<Double>
        let longitudeRange: ClosedRange<Double>

        func contains(
            _ coordinate: AdventureResearchCoordinateV1
        ) -> Bool {
            latitudeRange.contains(coordinate.latitude) &&
                longitudeRange.contains(coordinate.longitude)
        }
    }

    /// Mirrors the backend's reviewed V1 rectangular operational polygons.
    private static let reviewedResearchRegionsV1 = [
        ReviewedResearchRegionV1(
            entityID: "30000000-0000-4000-8000-000000000001",
            latitudeRange: 47.00...47.45,
            longitudeRange: 10.95...11.65
        ),
        ReviewedResearchRegionV1(
            entityID: "30000000-0000-4000-8000-000000000002",
            latitudeRange: 51.45...51.98,
            longitudeRange: 10.30...11.35
        )
    ]

    static func makeLegacyResearchContext(
        reason: ResearchPlanningContext.LegacyFallbackReason,
        adapterGaps: [AdventureResearchIntentAdapterGapV1],
        backendPlanningGaps: [OutdoorAdventurePlanningGapV1] = [],
        selection: ResearchGuidedRouteSelectionV1? = nil
    ) -> ResearchPlanningContext {
        ResearchPlanningContext(
            outcome: .legacyFallback(reason),
            adapterGaps: adapterGaps,
            backendPlanningGaps: backendPlanningGaps,
            selectionState: selection?.state,
            sourceEnvelopeState: selection?.sourceEnvelopeState,
            rejectionCounts: selection?.rejectionCounts ?? [:],
            remainingLimitations: selection?.remainingLimitations ?? [],
            alternativesBySuggestionID: [:]
        )
    }

    static func researchCoordinatorFailure(
        for error: Error
    ) -> OutdoorAdventurePlanningCoordinatorFailureV1 {
        if let failure =
            error as? OutdoorAdventurePlanningCoordinatorFailureV1
        {
            return failure
        }
        if let issue = error as? PlannerIssue,
           case .timedOut = issue {
            return .timedOut
        }
        return .unavailable
    }
}


private extension PlannerViewModel {
    func runAttempt(requestID: UUID) async {
        defer { clearPlanningTask(requestID: requestID) }
        var stage: GenerationStage = .understanding
        var preparedForRetry: PreparedAttempt?

        do {
            try ensureActive(requestID)
            let preparedAttempt: PreparedAttempt
            switch state {
            case let .understanding(attempt) where attempt.id == requestID:
                guard let prepared = try await understand(attempt) else { return }
                preparedAttempt = prepared
            case let .resolvingLocations(prepared) where prepared.id == requestID:
                // Only a new end that passed validation (a fresh attempt) resumes routing.
                guard !prepared.awaitsDifferentEnd else {
                    activeRequestID = nil
                    state = .awaitingClarification(Self.differentMultiDayEndQuestion(prepared))
                    return
                }
                preparedAttempt = prepared
            default:
                return
            }

            try ensureActive(requestID)
            preparedForRetry = preparedAttempt
            state = .resolvingLocations(preparedAttempt)
            stage = .locations

            let basePlanningRequest = RoutePlanningRequest(
                validatedIntent: preparedAttempt.validatedIntent
            )
            let profileAdaptation = try? hikingProfilePlanningAdapter.adapt(
                baseRequest: basePlanningRequest,
                validatedIntent: preparedAttempt.validatedIntent,
                profile: hikingProfileProvider()
            )
            var planningRequest = profileAdaptation?.request ?? basePlanningRequest
            planningRequest.retainExplicitEndpointTargets(
                comfortWasSpecified: preparedAttempt.validatedIntent.preferenceExplicitness.comfortableOuting == .specified
            )
            planningRequest.plannedStartAt = plannedStartAt ?? RouteTripStartOptions.requestedMorning(in: preparedAttempt.originalPrompt)
            let planningIntent = preparedAttempt.validatedIntent.applying(planningRequest)
            var workingPrepared = preparedAttempt
            let startCandidate: LocationCandidate
            if let selectedStart = workingPrepared.selectedLocations[.startLocationQuery] {
                startCandidate = selectedStart
            } else if let pinnedStart {
                startCandidate = pinnedStart
                workingPrepared = workingPrepared.selecting(
                    pinnedStart,
                    for: .startLocationQuery,
                    id: requestID
                )
            } else {
                guard let resolvedStart = try await resolveLocationCandidate(
                    query: planningRequest.startQuery,
                    field: .startLocationQuery,
                    preferredCoordinate: nil,
                    preparedAttempt: workingPrepared,
                    requestID: requestID
                ) else { return }
                startCandidate = resolvedStart
                workingPrepared = workingPrepared.selecting(
                    resolvedStart,
                    for: .startLocationQuery,
                    id: requestID
                )
            }
            preparedForRetry = workingPrepared
            // Research and the tour's name need the place, not the words "Mein Standort".
            if startCandidate.provider == .deviceLocation { planningRequest.startQuery = startCandidate.name }
            let start = startCandidate.coordinate

            let end: Coordinate?
            let endCandidate: LocationCandidate?
            if let endQuery = planningRequest.endQuery, planningRequest.routeType != .loop {
                let resolvedEnd: LocationCandidate
                if let selectedEnd = workingPrepared.selectedLocations[.endLocationQuery] {
                    resolvedEnd = selectedEnd
                } else {
                    guard let candidate = try await resolveLocationCandidate(
                        query: endQuery,
                        field: .endLocationQuery,
                        preferredCoordinate: start,
                        preparedAttempt: workingPrepared,
                        requestID: requestID
                    ) else { return }
                    resolvedEnd = candidate
                    workingPrepared = workingPrepared.selecting(
                        candidate,
                        for: .endLocationQuery,
                        id: requestID
                    )
                }
                let endpointDistance = CLLocation(
                    latitude: start.latitude,
                    longitude: start.longitude
                ).distance(
                    from: CLLocation(
                        latitude: resolvedEnd.coordinate.latitude,
                        longitude: resolvedEnd.coordinate.longitude
                    )
                )
                guard endpointDistance >= 250 else {
                    if planningRequest.routeType == .multiDay {
                        askForADifferentMultiDayEnd(workingPrepared, requestID: requestID)
                        return
                    }
                    throw GeocodingServiceError.endpointsTooClose
                }
                guard !LocationResolutionPolicy.endpointsExceedRouteLimit(
                    start: start, end: resolvedEnd.coordinate
                ) else {
                    throw GeocodingServiceError.endpointsTooFar
                }
                end = resolvedEnd.coordinate
                endCandidate = resolvedEnd
            } else {
                end = nil
                endCandidate = nil
            }
            preparedForRetry = workingPrepared

            let resolved = ResolvedAttempt(
                prepared: workingPrepared,
                request: planningRequest,
                start: start,
                end: end
            )
            try ensureActive(requestID)
            state = .generatingRoutes(resolved)
            stage = .routing

            var researchPlanningContext = ResearchLedPlanningContext(
                intent: planningIntent,
                distanceFromProfile: profileAdaptation?.resolvedDefaults.comfortableOuting.source == .profileDefault,
                preferencesFromProfile: profileAdaptation?.resolvedDefaults.requestedExperiences.source == .profileDefault
            )
            if pinnedStart != nil { researchPlanningContext.startIsOpen = false }
            if researchPlanningContext.requiresConstraintClarification {
                throw PlannerIssue.invalidIntent("Please confirm your maximum distance or time, for example ‘15 km maximum’ or ‘at most 3 hours’.")
            }
            var researchSourcesUnavailable = false
            if let dynamicResearchClient {
                try dynamicResearchClient.validateConfiguration()
                guard workingPrepared.intent.parserSource == .remoteAI,
                      workingPrepared.parserDebugInfo?.remoteSucceeded != false else {
                    throw PlannerIssue.remoteIntentUnavailable
                }
                // After "Day route" / "Plan a one-day route instead" the words may still say
                // "3 Tage": tell research plainly that no places to stay are wanted.
                let researchPrompt = attemptTripLength == .dayRoute
                    ? BackendDynamicResearchPlanningClient.oneDayResearchPrompt(
                        workingPrepared.originalPrompt, language: interfaceLanguage)
                    : workingPrepared.originalPrompt
                let instructionLanguage = interfaceLanguage
                do {
                    // Includes first-install App Attest exchanges plus the 160s planning transport.
                    let result = try await withTimeout(seconds: 260) {
                        try await dynamicResearchClient.plan(prompt: researchPrompt,
                            request: planningRequest, start: start, end: end, context: researchPlanningContext,
                            language: instructionLanguage)
                    }
                    try ensureActive(requestID)
                    for suggestion in result.suggestions {
                        try RouteEligibilityPolicy.validate(suggestion.route, for: .productionSuccess)
                    }
                    activeRequestID = nil
                    var understanding = workingPrepared.intent.understanding
                    let startNote = result.start.map {
                        understanding?.suggestedStartInUse = $0.label(instructionLanguage)
                        return Self.startNote(for: $0, area: planningRequest.startQuery, areaCenter: start,
                                              understanding: understanding, wishesForest: planningRequest.desiredFeatures.contains(.forest),
                                              language: instructionLanguage)
                    }
                    state = .suggestionsReady(PlanningSuccess(originalPrompt: workingPrepared.originalPrompt,
                        suggestions: result.suggestions, notice: result.suggestion.route.dynamicResearchExplanation,
                        researchContext: nil, understanding: understanding, startNote: startNote, closerStart: result.closerStart))
                    return
                } catch where Self.personalTestFallsBackToStandardRouting(after: error) {
                    try ensureActive(requestID)
                    researchSourcesUnavailable = true
                }
            }
            let researchDecision: ResearchPathDecision = researchSourcesUnavailable
                ? .useLegacy(context: nil, notice: Self.researchSourcesUnavailableNotice)
                : try await researchPathDecision(
                requestID: requestID,
                preparedAttempt: workingPrepared,
                planningRequest: planningRequest,
                validatedIntent: planningIntent,
                startCandidate: startCandidate,
                planningContext: researchPlanningContext
            )
            let legacyResearchContext: ResearchPlanningContext?
            let legacyResearchNotice: String?
            switch researchDecision {
            case let .suggestions(suggestions, notice, context):
                try ensureActive(requestID)
                state = .preparingSuggestions(resolved)
                stage = .preparation
                activeRequestID = nil
                state = .suggestionsReady(
                    PlanningSuccess(
                        originalPrompt: preparedAttempt.originalPrompt,
                        suggestions: suggestions,
                        notice: Self.mergedPlanningNotice(
                            researchNotice: researchPlanningContext.explanation(
                                targetDistanceKm: planningRequest.targetDistanceKm,
                                actualDistanceKm: suggestions.first?.route.distanceKilometers
                            ), routingNotice: notice
                        ),
                        researchContext: context,
                        understanding: preparedAttempt.intent.understanding
                    )
                )
                launchOutdoorEvidenceFetch(for: suggestions)
                return

            case let .useLegacy(context, notice):
                if let reason = Self.researchStopReason(
                    outcome: context?.outcome,
                    routableHighlightAccessEnabled: TrailMindBackendConfiguration.routableHighlightAccessEnabled()
                ) {
                    transitionToFailure(
                        reason,
                        requestID: requestID, originalPrompt: workingPrepared.originalPrompt,
                        stage: .routing, preparedAttempt: workingPrepared
                    )
                    return
                }
                legacyResearchContext = context
                legacyResearchNotice = notice

            case .handled:
                return
            }

            if !researchPlanningContext.hardAvoidances.isEmpty {
                throw PlannerIssue.invalidIntent("This route request includes exclusions that standard routing cannot verify. Refine the request before continuing.")
            }
            let sendableRoutingResult = try await withTimeout(seconds: operationTimeouts.routingSeconds) {
                SendableRoutingResult(
                    value: try await self.routingCoordinator.routeSuggestions(
                        for: RouteIntent(
                            request: planningRequest,
                            start: start,
                            end: end,
                            parsedIntent: planningIntent
                        )
                    )
                )
            }
            try ensureActive(requestID)
            state = .preparingSuggestions(resolved)
            stage = .preparation

            let routingResult = sendableRoutingResult.value
            let constrainedSuggestions = routingResult.suggestions.filter {
                researchPlanningContext.accepts(distanceKilometers: $0.route.distanceKilometers,
                    durationHours: $0.route.durationHours)
            }
            guard !constrainedSuggestions.isEmpty else {
                transitionToNoRoutes(
                    requestID: requestID,
                    originalPrompt: workingPrepared.originalPrompt,
                    preparedAttempt: workingPrepared
                )
                return
            }

            for suggestion in constrainedSuggestions {
                try RouteEligibilityPolicy.validate(
                    suggestion.route,
                    for: .productionSuccess
                )
                guard
                    suggestion.route.activity == planningRequest.activityType,
                    suggestion.route.routeType == planningRequest.routeType
                else {
                    throw PlannerIssue.unverifiedRoutes
                }
            }

            let intentDebugMetadata = RouteIntentDebugMetadata(
                intent: preparedAttempt.validatedIntent,
                validationStatus: preparedAttempt.validation.status.rawValue,
                parserDebugInfo: preparedAttempt.parserDebugInfo,
                repaired: preparedAttempt.validation.repaired,
                repairReason: preparedAttempt.validation.repairReason,
                missingFields: preparedAttempt.validation.missingFields.map(\.rawValue),
                clarificationQuestion: preparedAttempt.validation.clarificationQuestion,
                geocodedStartLabel: startCandidate.displayName,
                geocodedEndLabel: endCandidate?.displayName,
                loopSearchOutcome: routingResult.loopSearchOutcome,
                loopSearchDiagnostics: routingResult.loopSearchDiagnostics
            )
            let preparedSuggestions = constrainedSuggestions.map { suggestion in
                let planningMetadata = suggestion.route.planningMetadata ?? planningRequest.metadata
                let routeWithSearchOutcome = suggestion.route.withPlanningMetadata(
                    planningRequest.routeType == .loop
                        ? planningMetadata.withLoopSearchOutcome(routingResult.loopSearchOutcome)
                        : planningMetadata
                )
                return RouteSuggestion(
                    id: suggestion.id,
                    route: routeWithSearchOutcome.withIntentDebugMetadata(intentDebugMetadata),
                    explanation: suggestion.explanation,
                    debugMetadata: suggestion.debugMetadata
                )
            }

            try ensureActive(requestID)
            activeRequestID = nil
            state = .suggestionsReady(
                PlanningSuccess(
                    originalPrompt: preparedAttempt.originalPrompt,
                    suggestions: preparedSuggestions,
                    notice: Self.mergedPlanningNotice(
                        researchNotice: legacyResearchNotice,
                        routingNotice: routingResult.notice
                    ),
                    researchContext: legacyResearchContext,
                    understanding: preparedAttempt.intent.understanding
                )
            )
            launchOutdoorEvidenceFetch(for: preparedSuggestions)
        } catch is CancellationError {
            return
        } catch {
            guard isActive(requestID) else { return }
            if Self.isNoRoutesError(error) {
                transitionToNoRoutes(
                    requestID: requestID,
                    originalPrompt: preparedForRetry?.originalPrompt ?? prompt,
                    preparedAttempt: preparedForRetry
                )
            } else {
                transitionToFailure(
                    error,
                    requestID: requestID,
                    originalPrompt: preparedForRetry?.originalPrompt ?? prompt,
                    stage: stage,
                    preparedAttempt: preparedForRetry
                )
            }
        }
    }

    func understand(_ attempt: PlanningAttempt) async throws -> PreparedAttempt? {
        try dynamicResearchClient?.validateConfiguration()
        // The first remote parse may include registration and session exchange.
        let parsingTimeout = dynamicResearchClient == nil ? operationTimeouts.parserSeconds : max(operationTimeouts.parserSeconds, 100)
        let reading = try await withTimeout(seconds: parsingTimeout) {
            try await self.intentParsingProvider.parseIntent(rawPrompt: attempt.originalPrompt)
        }
        let understoodIntent = pinnedStart == nil ? Self.startingNearby(reading, language: interfaceLanguage) : reading
        let pickedKind = attemptRouteType
        let tripLength = attemptTripLength
        let choice = pickedKind ?? (tripLength == .multiDay ? .multiDay : nil)
        let parsedIntent = Self.applyingStartSuggestion(to: Self.applying(
            choice, to: understoodIntent, pinnedStartName: pinnedStart?.name, readsMultiDay: tripLength == nil
        ))
        try ensureActive(attempt.id)
        let asksTripLength: Bool = if choice == nil, tripLength == nil,
            case .ask = Self.multiDayReading(for: understoodIntent) { true } else { false }
        // Only the request's own words made this a multi-day tour: keep the one-day reading,
        // so the user can plan that instead of answering the multi-day questions.
        let wordsMadeItMultiDay = pickedKind == nil && tripLength != .dayRoute
            && (parsedIntent.routeType == .multiDay || asksTripLength)
        typedMultiDayOneDayIntent = wordsMadeItMultiDay && understoodIntent.routeType != .multiDay
            ? Self.applyingStartSuggestion(to: understoodIntent) : nil
        let parserDebugInfo: IntentParserDebugInfo?
        if let debugProvider = intentParsingProvider as? any IntentParsingDebugProviding {
            parserDebugInfo = try? await withTimeout(
                seconds: min(operationTimeouts.parserSeconds, 1)
            ) {
                await debugProvider.intentParserDebugInfo()
            }
        } else {
            parserDebugInfo = nil
        }
        try ensureActive(attempt.id)
        // A provider wrapper's label does not prove a successful remote parse.
        // Keep standard planning behavior, but never promote local fallback to AI research.
        let remoteReadingFailed = parsedIntent.parserSource != .remoteAI || parserDebugInfo?.remoteSucceeded == false
        if researchGuidedPlanningIsAvailable(), parsedIntent.routeType == .loop, remoteReadingFailed {
            throw PlannerIssue.remoteIntentUnavailable
        }
        // AI research plans every route on this lane and rejects a rule-parser reading anyway;
        // stop here rather than asking about places the rule parser misread.
        if dynamicResearchClient != nil, remoteReadingFailed {
            throw PlannerIssue.remoteIntentUnavailable
        }
        let validationResult = intentValidationService.validateResult(parsedIntent)
        if asksTripLength {
            // One tap decides: "Day route" plans `parsedIntent` exactly as main would.
            activeRequestID = nil
            state = .awaitingClarification(PendingClarification(
                id: attempt.id,
                originalPrompt: attempt.originalPrompt,
                intent: parsedIntent,
                validation: ValidationSnapshot(validationResult),
                parserDebugInfo: parserDebugInfo,
                question: IntentClarificationQuestion.tripLength,
                kind: .tripLength,
                supportingText: nil,
                locationCandidates: [],
                allowsFreeText: false,
                preparedAttempt: nil
            ))
            return nil
        }

        return try preparedAttempt(
            from: validationResult,
            parsedIntent: parsedIntent,
            parserDebugInfo: parserDebugInfo,
            requestID: attempt.id,
            originalPrompt: attempt.originalPrompt
        )
    }

    func resolveLocationCandidate(
        query: String,
        field: IntentMissingField,
        preferredCoordinate: Coordinate?,
        preparedAttempt: PreparedAttempt,
        requestID: UUID
    ) async throws -> LocationCandidate? {
        let context = LocationQueryContext(
            originalQuery: query,
            originalPrompt: preparedAttempt.originalPrompt,
            routeType: preparedAttempt.validatedIntent.routeType,
            activityType: preparedAttempt.validatedIntent.activityType,
            requestedField: field,
            preferredCoordinate: preferredCoordinate,
            explicitlyRequestsNearby: Self.explicitlyRequestsNearby(preparedAttempt.originalPrompt),
            requiresAccessibleStart: preparedAttempt.validatedIntent.understanding?.companions.contains {
                $0 == .stroller || $0 == .wheelchair
            } == true
        )
        // The first "from here" waits for the person to answer the location permission.
        let startsAtThePhone = field == .startLocationQuery && CurrentLocationAwareResolver.refersToCurrentLocation(query)
        var resolution = try await withTimeout(
            seconds: startsAtThePhone ? operationTimeouts.currentLocationSeconds : operationTimeouts.geocodingSeconds
        ) {
            try await self.locationResolver.resolve(context)
        }
        try ensureActive(requestID)
        let understanding = preparedAttempt.intent.understanding
        if let own = field == .startLocationQuery ? understanding?.suggestedStartInUse : understanding?.suggestedEndInUse, Self.sameText(own, query) {
            resolution = try await settleSuggestion(resolution, for: context, in: preparedAttempt.intent.regionQuery)
            try ensureActive(requestID)
        }
        if field == .startLocationQuery, !startsAtThePhone, Self.isOnlyAnArea(resolution, query: query),
           rereadRequest(preparedAttempt, naming: query) { return nil }

        switch resolution {
        case let .resolved(candidate):
            guard candidate.semanticKind.isUsableRouteAnchor else {
                let clarification = LocationClarification(
                    query: query,
                    question: field == .endLocationQuery
                        ? "Which specific place should be the destination?"
                        : "Where should the hike start?",
                    supportingText: "Enter a nearby town, valley or trailhead so Wanderful does not route from an arbitrary map center.",
                    candidates: [candidate],
                    allowsFreeText: true
                )
                transitionToLocationClarification(
                    clarification,
                    field: field,
                    preparedAttempt: preparedAttempt,
                    requestID: requestID
                )
                return nil
            }
            return candidate

        case let .needsClarification(clarification):
            transitionToLocationClarification(
                clarification,
                field: field,
                preparedAttempt: preparedAttempt,
                requestID: requestID
            )
            return nil

        case let .noResults(query):
            throw GeocodingServiceError.noResults(query: query)

        case .unavailable:
            throw GeocodingServiceError.unavailable
        }
    }

    /// An area is no place to start from. When the user answered the start question with one
    /// ("Harz"), the request is read once more with that area added, so the intent step suggests
    /// the start itself instead of the app asking a second time. A request that starts "ab" the
    /// area is read as one inside it. Returns false when there is nothing left to reword, so
    /// this never repeats.
    func rereadRequest(_ prepared: PreparedAttempt, naming area: String) -> Bool {
        guard prepared.intent.parserSource == .remoteAI, pinnedStart == nil,
              let prompt = Self.prompt(prepared.originalPrompt, naming: area) else { return false }
        let attempt = PlanningAttempt(id: attemptIDProvider(), originalPrompt: prompt)
        state = .understanding(attempt)
        launchAttempt(id: attempt.id)
        return true
    }

    func transitionToLocationClarification(
        _ clarification: LocationClarification,
        field: IntentMissingField,
        preparedAttempt: PreparedAttempt,
        requestID: UUID
    ) {
        guard isActive(requestID) else { return }
        activeRequestID = nil
        state = .awaitingClarification(
            PendingClarification(
                id: requestID,
                originalPrompt: preparedAttempt.originalPrompt,
                intent: preparedAttempt.intent,
                validation: preparedAttempt.validation,
                parserDebugInfo: preparedAttempt.parserDebugInfo,
                question: clarification.question,
                kind: .location(field),
                supportingText: clarification.supportingText,
                locationCandidates: clarification.candidates,
                allowsFreeText: clarification.allowsFreeText,
                preparedAttempt: preparedAttempt,
                germanQuestion: clarification.germanQuestion,
                germanSupportingText: clarification.germanSupportingText
            )
        )
    }

    static func explicitlyRequestsNearby(_ prompt: String) -> Bool {
        let normalized = LocationLanguageContext.normalizedWords(prompt)
        return ["near me", "close to me", "in meiner nahe", "bei mir", "um mich herum"]
            .contains(where: normalized.contains)
    }

    func continueAfterValidation(
        _ validationResult: IntentValidationResult,
        parsedIntent: AdventureIntent,
        parserDebugInfo: IntentParserDebugInfo?,
        requestID: UUID,
        originalPrompt: String,
        selectedLocations: [IntentMissingField: LocationCandidate] = [:]
    ) throws {
        guard let prepared = try preparedAttempt(
            from: validationResult,
            parsedIntent: parsedIntent,
            parserDebugInfo: parserDebugInfo,
            requestID: requestID,
            originalPrompt: originalPrompt,
            selectedLocations: selectedLocations
        ) else { return }

        state = .resolvingLocations(prepared)
        launchAttempt(id: requestID)
    }

    func preparedAttempt(
        from validationResult: IntentValidationResult,
        parsedIntent: AdventureIntent,
        parserDebugInfo: IntentParserDebugInfo?,
        requestID: UUID,
        originalPrompt: String,
        selectedLocations: [IntentMissingField: LocationCandidate] = [:]
    ) throws -> PreparedAttempt? {
        let snapshot = ValidationSnapshot(validationResult)
        if let validatedIntent = validationResult.validatedIntent {
            return PreparedAttempt(
                id: requestID,
                originalPrompt: originalPrompt,
                intent: validationResult.intentForRouting ?? parsedIntent,
                validatedIntent: validatedIntent,
                validation: snapshot,
                parserDebugInfo: parserDebugInfo,
                selectedLocations: selectedLocations
            )
        }

        if validationResult.status == .needsClarification {
            let pendingIntent = validationResult.intentForRouting ?? parsedIntent
            guard let kind = Self.clarificationKind(for: validationResult) else {
                throw PlannerIssue.unsupportedClarification
            }
            activeRequestID = nil
            state = .awaitingClarification(
                PendingClarification(
                    id: requestID,
                    originalPrompt: originalPrompt,
                    intent: pendingIntent,
                    validation: snapshot,
                    parserDebugInfo: parserDebugInfo,
                    question: validationResult.clarificationQuestion
                        ?? validationResult.validationError?.localizedDescription
                        ?? IntentClarificationQuestion.vagueArea,
                    kind: kind,
                    supportingText: pendingIntent.routeType == .multiDay
                        ? IntentClarificationQuestion.multiDaySupportingText
                        : nil,
                    locationCandidates: [],
                    allowsFreeText: true,
                    preparedAttempt: nil,
                    retainedSelections: selectedLocations
                )
            )
            return nil
        }

        throw PlannerIssue.invalidIntent(
            validationResult.validationError?.localizedDescription
                ?? "Wanderful couldn’t understand enough of that request to plan it truthfully."
        )
    }

    func transitionToNoRoutes(
        requestID: UUID,
        originalPrompt: String,
        preparedAttempt: PreparedAttempt?
    ) {
        guard isActive(requestID) else { return }
        activeRequestID = nil
        state = .noRoutes(
            PlanningRecovery(
                originalPrompt: originalPrompt,
                message: "Wanderful couldn’t find a valid mapped route for this request. Try a nearby trailhead, a different distance, or edit the request.",
                stage: .routing,
                kind: .routing,
                preparedAttempt: preparedAttempt
            )
        )
    }

    func transitionToFailure(
        _ error: Error,
        requestID: UUID?,
        originalPrompt: String,
        stage: GenerationStage,
        preparedAttempt: PreparedAttempt?,
        researchClarificationContext:
            ResearchClarificationContext? = nil
    ) {
        if let requestID, !isActive(requestID) { return }
        activeRequestID = nil
#if DEBUG
        generationDebugError = String(reflecting: error)
#endif
        state = .recoverableError(
            PlanningRecovery(
                originalPrompt: originalPrompt,
                message: Self.userMessage(for: error),
                stage: stage,
                kind: Self.recoveryKind(for: error, stage: stage),
                preparedAttempt: preparedAttempt,
                researchClarificationContext:
                    researchClarificationContext,
                researchFailureReason: error as? ResearchPlanningContext.LegacyFallbackReason,
                messageIsLocalized: error is DynamicResearchServiceFailure
            )
        )
    }

    func clearPlanningTask(requestID: UUID) {
        guard planningTaskID == requestID else { return }
        planningTask = nil
        planningTaskID = nil
    }

    func ensureActive(_ requestID: UUID) throws {
        try Task.checkCancellation()
        guard isActive(requestID) else { throw CancellationError() }
        guard allowsOnlinePlanning() else {
            onlinePlanningConsentDidChange()
            throw CancellationError()
        }
    }

    func isActive(_ requestID: UUID) -> Bool {
        activeRequestID == requestID
    }

    func withTimeout<T: Sendable>(
        seconds: TimeInterval,
        operationDidFinish:
            @escaping @MainActor @Sendable () -> Void = {},
        operation: @escaping @MainActor @Sendable () async throws -> T
    ) async throws -> T {
        let race = TimeoutRace<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                race.install(
                    continuation: continuation,
                    seconds: seconds,
                    operationDidFinish: operationDidFinish,
                    operation: operation
                )
            }
        } onCancel: {
            Task { @MainActor in
                race.cancel()
            }
        }
    }
}

private extension AdventureIntent {
    /// The same request with other endpoints (a missing one is asked for by validation).
    func with(start: String?, end: String?) -> AdventureIntent {
        AdventureIntent(
            rawPrompt: rawPrompt,
            parserSource: parserSource,
            confidence: confidence,
            activityType: activityType,
            routeType: routeType,
            startLocationQuery: start,
            endLocationQuery: end,
            regionQuery: regionQuery,
            targetDistanceKm: targetDistanceKm,
            targetDurationMinutes: targetDurationMinutes,
            difficulty: difficulty,
            desiredFeatures: desiredFeatures,
            avoidFeatures: avoidFeatures,
            mustHaveResearchExperiences: mustHaveResearchExperiences,
            preferredResearchExperiences: preferredResearchExperiences,
            maximumElevationGainMeters: maximumElevationGainMeters,
            transportMode: transportMode,
            preferenceExplicitness: preferenceExplicitness,
            understanding: understanding
        )
    }
}
