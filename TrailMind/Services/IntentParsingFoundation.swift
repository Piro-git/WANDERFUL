import Foundation

protocol IntentParsingProvider: Sendable {
    var parserSource: IntentParserSource { get }

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent
}

protocol IntentParsingDebugProviding: Sendable {
    func intentParserDebugInfo() async -> IntentParserDebugInfo?
}

enum IntentParserMode: String, CaseIterable, Sendable {
    case localOnly
    case remoteWithLocalFallback

    var debugLabel: String {
        switch self {
        case .localOnly:
            "local only"
        case .remoteWithLocalFallback:
            "remote with local fallback"
        }
    }
}

struct IntentParserDebugInfo: Hashable, Sendable {
    let remoteAttempted: Bool
    let remoteSucceeded: Bool
    let remoteFailureReason: String?
    let remoteStatusCode: Int?
    let remoteValidationError: String?
    let backendBaseURL: String?
    let parserMode: IntentParserMode

    static func localOnly(backendBaseURL: String? = nil) -> IntentParserDebugInfo {
        IntentParserDebugInfo(
            remoteAttempted: false,
            remoteSucceeded: false,
            remoteFailureReason: nil,
            remoteStatusCode: nil,
            remoteValidationError: nil,
            backendBaseURL: backendBaseURL,
            parserMode: .localOnly
        )
    }

    func with(
        remoteAttempted: Bool? = nil,
        remoteSucceeded: Bool? = nil,
        remoteFailureReason: String? = nil,
        remoteStatusCode: Int? = nil,
        remoteValidationError: String? = nil,
        backendBaseURL: String? = nil,
        parserMode: IntentParserMode? = nil
    ) -> IntentParserDebugInfo {
        IntentParserDebugInfo(
            remoteAttempted: remoteAttempted ?? self.remoteAttempted,
            remoteSucceeded: remoteSucceeded ?? self.remoteSucceeded,
            remoteFailureReason: remoteFailureReason ?? self.remoteFailureReason,
            remoteStatusCode: remoteStatusCode ?? self.remoteStatusCode,
            remoteValidationError: remoteValidationError ?? self.remoteValidationError,
            backendBaseURL: backendBaseURL ?? self.backendBaseURL,
            parserMode: parserMode ?? self.parserMode
        )
    }
}

actor IntentParserDebugRecorder {
    private var info: IntentParserDebugInfo?

    init(info: IntentParserDebugInfo? = nil) {
        self.info = info
    }

    func set(_ info: IntentParserDebugInfo) {
        self.info = info
    }

    func snapshot() -> IntentParserDebugInfo? {
        info
    }
}

struct LocalIntentParsingProvider: IntentParsingProvider, IntentParsingDebugProviding {
    let parserSource: IntentParserSource = .localRuleBased
    private let parserMode: IntentParserMode
    private let parser: RoutePromptParser

    init(parser: RoutePromptParser = RoutePromptParser(), parserMode: IntentParserMode = .localOnly) {
        self.parserMode = parserMode
        self.parser = parser
    }

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        let parsedPrompt = try parser.parse(rawPrompt)
        return AdventureIntent(
            rawPrompt: rawPrompt,
            parsedPrompt: parsedPrompt,
            parserSource: parserSource,
            preferenceExplicitness: parser.hikingPreferenceExplicitness(in: rawPrompt)
        )
    }

    func intentParserDebugInfo() async -> IntentParserDebugInfo? {
        .localOnly().with(parserMode: parserMode)
    }
}

struct RemoteAIIntentParsingProvider: IntentParsingProvider, IntentParsingDebugProviding {
    enum ProviderError: LocalizedError, Equatable {
        case notConfigured
        case invalidURL
        case invalidResponse
        case invalidJSON
        case httpError(Int)

        var errorDescription: String? {
            switch self {
            case .notConfigured:
                "Remote AI intent parsing is not configured yet."
            case .invalidURL:
                "Remote AI intent backend URL is invalid."
            case .invalidResponse:
                "Remote AI intent backend returned an invalid response."
            case .invalidJSON:
                "Remote AI intent backend returned invalid JSON."
            case let .httpError(statusCode):
                "Remote AI intent backend failed with HTTP \(statusCode)."
            }
        }
    }

    nonisolated static let infoPlistBaseURLKey = "INTENT_BACKEND_BASE_URL"
    private static let timeoutSeconds: TimeInterval = 60
    private static let weightedCost = 3

    let parserSource: IntentParserSource = .remoteAI
    private let baseURL: URL?
    private let userLocationHint: String?
    private let authorizer: any RouteSessionAuthorizing
    private let dataLoader: @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private let debugRecorder: IntentParserDebugRecorder

    init(
        baseURL: URL? = RemoteAIIntentParsingProvider.defaultBaseURL(),
        userLocationHint: String? = nil,
        debugRecorder: IntentParserDebugRecorder = IntentParserDebugRecorder(),
        authorizer: (any RouteSessionAuthorizing)? = nil,
        dataLoader: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = { request in
            try await BoundedRouteHTTPTransport(session: .shared, limits: .standard, rejectsRedirects: true).data(for: request)
        }
    ) {
        self.baseURL = baseURL
        self.userLocationHint = userLocationHint
        self.debugRecorder = debugRecorder
        self.authorizer = authorizer ?? TrailMindBackendSecurity.makeSessionAuthorizer(baseURL: baseURL)
        self.dataLoader = dataLoader
    }

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        let debugBaseURL = Self.debugBaseURLString(baseURL)
        await debugRecorder.set(
            IntentParserDebugInfo(
                remoteAttempted: false,
                remoteSucceeded: false,
                remoteFailureReason: nil,
                remoteStatusCode: nil,
                remoteValidationError: nil,
                backendBaseURL: debugBaseURL,
                parserMode: .remoteWithLocalFallback
            )
        )
        guard let endpoint = endpointURL(baseURL: baseURL) else {
            await debugRecorder.set(
                IntentParserDebugInfo(
                    remoteAttempted: false,
                    remoteSucceeded: false,
                    remoteFailureReason: ProviderError.notConfigured.debugReason,
                    remoteStatusCode: nil,
                    remoteValidationError: nil,
                    backendBaseURL: debugBaseURL,
                    parserMode: .remoteWithLocalFallback
                )
            )
            throw ProviderError.notConfigured
        }

        let payload = RemoteIntentRequest(
            prompt: rawPrompt,
            locale: Self.locale(for: rawPrompt),
            userLocationHint: userLocationHint
        )
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.timeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpShouldHandleCookies = false
        request.httpBody = try JSONEncoder().encode(payload)

        await debugRecorder.set(
            IntentParserDebugInfo(
                remoteAttempted: true,
                remoteSucceeded: false,
                remoteFailureReason: nil,
                remoteStatusCode: nil,
                remoteValidationError: nil,
                backendBaseURL: debugBaseURL,
                parserMode: .remoteWithLocalFallback
            )
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await loadAuthorized(request: request, mayRefresh: true)
        } catch {
            #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
            await OwnerCampaignRuntime.shared.recordIntentFailure(.intentError(error))
            #endif
            await debugRecorder.set(
                IntentParserDebugInfo(
                    remoteAttempted: true,
                    remoteSucceeded: false,
                    remoteFailureReason: Self.debugReason(for: error),
                    remoteStatusCode: nil,
                    remoteValidationError: nil,
                    backendBaseURL: debugBaseURL,
                    parserMode: .remoteWithLocalFallback
                )
            )
            throw error
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            await debugRecorder.set(
                IntentParserDebugInfo(
                    remoteAttempted: true,
                    remoteSucceeded: false,
                    remoteFailureReason: ProviderError.invalidResponse.debugReason,
                    remoteStatusCode: nil,
                    remoteValidationError: nil,
                    backendBaseURL: debugBaseURL,
                    parserMode: .remoteWithLocalFallback
                )
            )
            throw ProviderError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
            await OwnerCampaignRuntime.shared.recordIntentFailure(.init(category: .httpStatus, httpStatus: httpResponse.statusCode))
            #endif
            await debugRecorder.set(
                IntentParserDebugInfo(
                    remoteAttempted: true,
                    remoteSucceeded: false,
                    remoteFailureReason: ProviderError.httpError(httpResponse.statusCode).debugReason,
                    remoteStatusCode: httpResponse.statusCode,
                    remoteValidationError: nil,
                    backendBaseURL: debugBaseURL,
                    parserMode: .remoteWithLocalFallback
                )
            )
            throw ProviderError.httpError(httpResponse.statusCode)
        }

        let responseIntent: RemoteAdventureIntentResponse
        do {
            responseIntent = try JSONDecoder().decode(RemoteAdventureIntentResponse.self, from: data)
        } catch {
            #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
            await OwnerCampaignRuntime.shared.recordIntentFailure(.intentError(error, httpStatus: httpResponse.statusCode))
            #endif
            await debugRecorder.set(
                IntentParserDebugInfo(
                    remoteAttempted: true,
                    remoteSucceeded: false,
                    remoteFailureReason: ProviderError.invalidJSON.debugReason,
                    remoteStatusCode: httpResponse.statusCode,
                    remoteValidationError: nil,
                    backendBaseURL: debugBaseURL,
                    parserMode: .remoteWithLocalFallback
                )
            )
            throw ProviderError.invalidJSON
        }

        do {
            let intent = try responseIntent.adventureIntent(fallbackRawPrompt: rawPrompt)
            await debugRecorder.set(
                IntentParserDebugInfo(
                    remoteAttempted: true,
                    remoteSucceeded: true,
                    remoteFailureReason: nil,
                    remoteStatusCode: httpResponse.statusCode,
                    remoteValidationError: nil,
                    backendBaseURL: debugBaseURL,
                    parserMode: .remoteWithLocalFallback
                )
            )
            return intent
        } catch {
            #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
            await OwnerCampaignRuntime.shared.recordIntentFailure(.intentError(error, httpStatus: httpResponse.statusCode))
            #endif
            await debugRecorder.set(
                IntentParserDebugInfo(
                    remoteAttempted: true,
                    remoteSucceeded: false,
                    remoteFailureReason: Self.debugReason(for: error),
                    remoteStatusCode: httpResponse.statusCode,
                    remoteValidationError: nil,
                    backendBaseURL: debugBaseURL,
                    parserMode: .remoteWithLocalFallback
                )
            )
            throw error
        }
    }

    func intentParserDebugInfo() async -> IntentParserDebugInfo? {
        await debugRecorder.snapshot()
    }

    private func loadAuthorized(
        request baseRequest: URLRequest,
        mayRefresh: Bool
    ) async throws -> (Data, URLResponse) {
        let authorization = try await authorizer.authorization(cost: Self.weightedCost)
        var request = baseRequest
        request.setValue(
            "TrailMindRouteSession \(authorization.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(authorization.requestID.uuidString, forHTTPHeaderField: "X-TrailMind-Request-ID")
        let result = try await dataLoader(request)
        if mayRefresh,
           let response = result.1 as? HTTPURLResponse,
           response.statusCode == 401,
           let envelope = try? JSONDecoder().decode(IntentAuthorizationErrorEnvelope.self, from: result.0),
           Self.isRefreshableSessionError(envelope.error.code)
        {
            await authorizer.invalidate(token: authorization.token)
            return try await loadAuthorized(request: baseRequest, mayRefresh: false)
        }
        return result
    }

    private nonisolated static func isRefreshableSessionError(_ code: String) -> Bool {
        code == "route_session_expired"
    }

    private func endpointURL(baseURL: URL?) -> URL? {
        guard let baseURL else { return nil }
        #if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
        return baseURL.appendingPathComponent(OwnerResearchTransportPaths.intent)
        #else
        return baseURL.appending(path: "api").appending(path: "parse-intent")
        #endif
    }

    private nonisolated static func defaultBaseURL(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        #if DEBUG && (WANDERFUL_PRIVATE_OWNER || WANDERFUL_PRIVATE_RESEARCH_OWNER)
        return OwnerAccessConfiguration.load(bundle: bundle)?.baseURL
        #else
        #if DEBUG && WANDERFUL_OWNER_PHONE_TEST
        if let owner = OwnerPhoneTestConfiguration.load(bundle: bundle) { return owner.baseURL }
        #endif
        if let configuration = WanderfulAppConfigurationSnapshot.configuration,
           configuration.environment != .local {
            return configuration.backend.configuredValue?.baseURL
        }
        #if DEBUG
        if let environmentValue = environment[infoPlistBaseURLKey],
           let url = usableURL(environmentValue) {
            return url
        }
        if let plistValue = bundle.object(forInfoDictionaryKey: infoPlistBaseURLKey) as? String,
           let url = usableURL(plistValue) {
            return url
        }
        return URL(string: "http://127.0.0.1:3000")
        #else
        _ = environment
        return TrailMindBackendConfiguration.baseURL(bundle: bundle)
        #endif
        #endif
    }

    private nonisolated static func usableURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("$("),
              let url = URL(string: trimmed),
              let scheme = url.scheme,
              scheme == "http" || scheme == "https"
        else {
            return nil
        }
        return url
    }

    private nonisolated static func debugBaseURLString(_ url: URL?) -> String? {
        guard let url else { return nil }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.user = nil
        components?.password = nil
        components?.query = nil
        components?.fragment = nil
        return components?.url?.absoluteString ?? url.absoluteString
    }

    private nonisolated static func debugReason(for error: Error) -> String {
        if let providerError = error as? ProviderError {
            return providerError.debugReason
        }
        if let urlError = error as? URLError {
            return "network: \(urlError.debugReason)"
        }
        return String(describing: type(of: error))
    }

    private static func locale(for prompt: String) -> String {
        let normalized = prompt.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "de_DE")
        )
        if ["ä", "ö", "ü", "ß"].contains(where: prompt.contains)
            || ["wanderung", "rundtour", "rundwanderung", "um ", "bei ", "nach ", "zuruck", "zurück"].contains(where: normalized.contains) {
            return "de"
        }
        return "en"
    }
}

private struct IntentAuthorizationErrorEnvelope: Decodable {
    struct Body: Decodable {
        let code: String
    }

    let error: Body
}

private extension RemoteAIIntentParsingProvider.ProviderError {
    var debugReason: String {
        switch self {
        case .notConfigured:
            "notConfigured"
        case .invalidURL:
            "invalidURL"
        case .invalidResponse:
            "invalidResponse"
        case .invalidJSON:
            "invalidJSON"
        case let .httpError(statusCode):
            "http \(statusCode)"
        }
    }
}

struct RemoteWithLocalFallbackIntentParsingProvider: IntentParsingProvider, IntentParsingDebugProviding {
    let parserSource: IntentParserSource = .remoteAI
    private let remoteProvider: any IntentParsingProvider
    private let localProvider: LocalIntentParsingProvider
    private let validationService: IntentValidationService
    private let debugRecorder: IntentParserDebugRecorder

    init(
        remoteProvider: any IntentParsingProvider = RemoteAIIntentParsingProvider(),
        localProvider: LocalIntentParsingProvider = LocalIntentParsingProvider(parserMode: .remoteWithLocalFallback),
        validationService: IntentValidationService = IntentValidationService(),
        debugRecorder: IntentParserDebugRecorder = IntentParserDebugRecorder()
    ) {
        self.remoteProvider = remoteProvider
        self.localProvider = localProvider
        self.validationService = validationService
        self.debugRecorder = debugRecorder
    }

    func parseIntent(rawPrompt: String) async throws -> AdventureIntent {
        await debugRecorder.set(
            IntentParserDebugInfo(
                remoteAttempted: true,
                remoteSucceeded: false,
                remoteFailureReason: nil,
                remoteStatusCode: nil,
                remoteValidationError: nil,
                backendBaseURL: nil,
                parserMode: .remoteWithLocalFallback
            )
        )
        do {
            let remoteIntent = try await remoteIntentRetryingOnce(rawPrompt: rawPrompt)
            let remoteValidation = validationService.validateResult(remoteIntent)
            let baseInfo = await remoteDebugInfo(
                fallbackFailureReason: nil,
                remoteSucceeded: true
            )
            switch remoteValidation.status {
            case .valid, .repaired:
                await debugRecorder.set(baseInfo)
                return remoteValidation.intentForRouting ?? remoteIntent
            case .needsClarification, .invalid:
                await debugRecorder.set(
                    baseInfo.with(
                        remoteValidationError: Self.validationDebugReason(remoteValidation)
                    )
                )
                return await remoteIntentFilledFromLocalParse(
                    rawPrompt: rawPrompt,
                    remoteIntent: remoteValidation.intentForRouting ?? remoteIntent
                )
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            await debugRecorder.set(
                await remoteDebugInfo(
                    fallbackFailureReason: Self.failureDebugReason(error),
                    remoteSucceeded: false
                )
            )
            return try await localProvider.parseIntent(rawPrompt: rawPrompt)
        }
    }

    func intentParserDebugInfo() async -> IntentParserDebugInfo? {
        await debugRecorder.snapshot()
    }

    /// One quick second attempt covers a dropped connection or a busy provider.
    private func remoteIntentRetryingOnce(rawPrompt: String) async throws -> AdventureIntent {
        do {
            return try await remoteProvider.parseIntent(rawPrompt: rawPrompt)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return try await remoteProvider.parseIntent(rawPrompt: rawPrompt)
        }
    }

    /// The AI's reading stays authoritative. The rule parser only fills a location the AI left
    /// empty, and only with a value that reads as a place; everything else stays the AI's.
    /// A still-missing field becomes a clarification question about exactly that field.
    private func remoteIntentFilledFromLocalParse(
        rawPrompt: String,
        remoteIntent: AdventureIntent
    ) async -> AdventureIntent {
        guard let local = try? await localProvider.parseIntent(rawPrompt: rawPrompt) else { return remoteIntent }
        func missing(_ value: String?) -> Bool { value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true }
        func usable(_ value: String?) -> String? { LocationQueryPlausibility.isPlausible(value) ? value : nil }
        var start = remoteIntent.startLocationQuery
        var end = remoteIntent.endLocationQuery
        if missing(start) { start = usable(local.startLocationQuery) ?? start }
        if missing(end), remoteIntent.routeType != .loop, local.routeType != .loop {
            end = usable(local.endLocationQuery) ?? end
        }
        guard start != remoteIntent.startLocationQuery || end != remoteIntent.endLocationQuery else { return remoteIntent }
        return AdventureIntent(
            rawPrompt: remoteIntent.rawPrompt,
            parserSource: remoteIntent.parserSource,
            confidence: remoteIntent.confidence,
            activityType: remoteIntent.activityType,
            routeType: remoteIntent.routeType,
            startLocationQuery: start,
            endLocationQuery: end,
            regionQuery: remoteIntent.regionQuery,
            targetDistanceKm: remoteIntent.targetDistanceKm,
            targetDurationMinutes: remoteIntent.targetDurationMinutes,
            difficulty: remoteIntent.difficulty,
            desiredFeatures: remoteIntent.desiredFeatures,
            avoidFeatures: remoteIntent.avoidFeatures,
            mustHaveResearchExperiences: remoteIntent.mustHaveResearchExperiences,
            transportMode: remoteIntent.transportMode,
            preferenceExplicitness: remoteIntent.preferenceExplicitness,
            understanding: remoteIntent.understanding
        )
    }

    private func remoteDebugInfo(
        fallbackFailureReason: String?,
        remoteSucceeded: Bool
    ) async -> IntentParserDebugInfo {
        if let debugProvider = remoteProvider as? any IntentParsingDebugProviding,
           let remoteInfo = await debugProvider.intentParserDebugInfo() {
            return remoteInfo.with(
                remoteAttempted: remoteInfo.remoteAttempted || fallbackFailureReason == nil,
                remoteSucceeded: remoteSucceeded && remoteInfo.remoteSucceeded,
                remoteFailureReason: fallbackFailureReason ?? remoteInfo.remoteFailureReason,
                parserMode: .remoteWithLocalFallback
            )
        }

        return IntentParserDebugInfo(
            remoteAttempted: true,
            remoteSucceeded: remoteSucceeded,
            remoteFailureReason: fallbackFailureReason,
            remoteStatusCode: nil,
            remoteValidationError: nil,
            backendBaseURL: nil,
            parserMode: .remoteWithLocalFallback
        )
    }

    private static func failureDebugReason(_ error: Error) -> String {
        if let providerError = error as? RemoteAIIntentParsingProvider.ProviderError {
            return providerError.debugReason
        }
        if let urlError = error as? URLError {
            return "network: \(urlError.debugReason)"
        }
        return String(describing: type(of: error))
    }

    private static func validationDebugReason(_ result: IntentValidationResult) -> String {
        let missingFields = result.missingFields.map(\.rawValue).joined(separator: ", ")
        if !missingFields.isEmpty {
            return "missing fields: \(missingFields)"
        }
        if let clarificationQuestion = result.clarificationQuestion {
            return clarificationQuestion
        }
        if let validationError = result.validationError {
            return validationError.localizedDescription
        }
        return result.status.rawValue
    }
}

private extension URLError {
    var debugReason: String {
        switch code {
        case .timedOut:
            "timedOut"
        case .cannotFindHost:
            "cannotFindHost"
        case .cannotConnectToHost:
            "cannotConnectToHost"
        case .networkConnectionLost:
            "networkConnectionLost"
        case .notConnectedToInternet:
            "notConnectedToInternet"
        case .badServerResponse:
            "badServerResponse"
        default:
            "code \(code.rawValue)"
        }
    }
}

enum IntentParsingProviderFactory {
    static func makeDefaultProvider(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        remoteIntentEnabled: Bool = TrailMindBackendConfiguration.remoteIntentEnabled()
    ) -> any IntentParsingProvider {
        guard remoteIntentEnabled else { return LocalIntentParsingProvider() }
        // Shipping environments use the real service. A fallback cannot satisfy
        // the research contract's proof of successful remote intent extraction.
        #if DEBUG
        if WanderfulAppConfigurationSnapshot.configuration?.environment != .local {
            return RemoteAIIntentParsingProvider()
        }
        switch debugParserMode(environment: environment) {
        case .localOnly:
            return LocalIntentParsingProvider()
        case .remoteWithLocalFallback:
            return RemoteWithLocalFallbackIntentParsingProvider()
        }
        #else
        _ = environment
        return RemoteAIIntentParsingProvider()
        #endif
    }

    #if DEBUG
    private static func debugParserMode(environment: [String: String]) -> IntentParserMode {
        let value = environment["TRAILMIND_INTENT_PARSER_MODE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch value {
        case "local", "localonly", "local_only":
            return .localOnly
        default:
            return .remoteWithLocalFallback
        }
    }
    #endif
}

private struct RemoteIntentRequest: Encodable {
    let prompt: String
    let locale: String
    let userLocationHint: String?

    enum CodingKeys: String, CodingKey {
        case prompt
        case locale
        case userLocationHint
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(prompt, forKey: .prompt)
        try container.encode(locale, forKey: .locale)
        if let userLocationHint {
            try container.encode(userLocationHint, forKey: .userLocationHint)
        } else {
            try container.encodeNil(forKey: .userLocationHint)
        }
    }
}

private struct RemoteAdventureIntentResponse: Decodable {
    let activityType: String?
    let routeType: String?
    let startLocationQuery: String?
    let endLocationQuery: String?
    let regionQuery: String?
    let targetDistanceKm: Double?
    let targetDurationMinutes: Double?
    let difficulty: String?
    let desiredFeatures: [String]
    let avoidFeatures: [String]
    // Optional so a backend that predates these fields still decodes.
    let mustHaveExperiences: [String]?
    let preferredExperiences: [String]?
    let maxElevationGainMeters: Double?
    let transportMode: String?
    let rawPrompt: String?
    let parserSource: String?
    let confidence: Double?
    let understanding: RemoteUnderstanding?
    // Optional: older backends return neither; unknown bike types are skipped, never guessed.
    let bikeType: String?
    let bikeAssist: Bool?
    // Optional: present only on multi-day readings; older backends never send it.
    let durationDays: LenientNumber?
    // Optional, multi-day readings only: endpoints that are also a named trail ("Rennsteig").
    // The legacy fields keep main's reading; only the multi-day flow treats these as no place.
    let trailEndpoints: LenientTexts?
    // Optional: present only when the user named an area but no start; older backends never send it.
    let startSuggestion: LenientStartSuggestion?

    /// A suggestion that must never fail the whole reading: anything malformed reads as absent.
    struct LenientStartSuggestion: Decodable {
        let value: IntentUnderstanding.StartSuggestion?

        private struct Payload: Decodable {
            let startLocationQuery: String
            let endLocationQuery: String?
            let reason: String?
        }

        init(from decoder: Decoder) throws {
            guard let payload = try? decoder.singleValueContainer().decode(Payload.self),
                  let start = RemoteUnderstanding.place(payload.startLocationQuery) else {
                value = nil
                return
            }
            let end = payload.endLocationQuery.flatMap(RemoteUnderstanding.place)
            value = IntentUnderstanding.StartSuggestion(
                start: start,
                end: end.flatMap { $0.caseInsensitiveCompare(start) == .orderedSame ? nil : $0 },
                reason: payload.reason.flatMap { RemoteUnderstanding.text($0, maximumLength: 160) }
            )
        }
    }

    /// A value that must never fail the whole reading: anything but a number reads as absent.
    struct LenientNumber: Decodable {
        let value: Double?

        init(from decoder: Decoder) throws {
            value = try? decoder.singleValueContainer().decode(Double.self)
        }
    }

    /// A list of texts that must never fail the whole reading: anything else reads as empty.
    struct LenientTexts: Decodable {
        let values: [String]

        init(from decoder: Decoder) throws {
            values = (try? decoder.singleValueContainer().decode([String].self)) ?? []
        }
    }

    /// Optional so older backends without the understanding step stay compatible.
    struct RemoteUnderstanding: Decodable {
        let summary: String?
        let mustVisitPlaces: [String]?
        let companions: [String]?
        let wishes: [String]?
        let wishKinds: [String]?
        let requiredWishKinds: [String]?
        let namedTrails: [String]?
        let maximumDistanceKm: Double?
        let maximumDurationMinutes: Double?
        let maximumElevationGainMeters: Double?

        func intentUnderstanding(bikeType: IntentUnderstanding.BikeType? = nil, bikeAssist: Bool? = nil,
                                 requestedDays: Int? = nil, routeShapeUnstated: Bool = false,
                                 trailEndpoints: [String]? = nil,
                                 startSuggestion: IntentUnderstanding.StartSuggestion? = nil) -> IntentUnderstanding {
            IntentUnderstanding(
                summary: Self.text(summary, maximumLength: 200),
                mustVisitPlaces: Self.texts(mustVisitPlaces, count: 3, maximumLength: 80),
                companions: Self.unique((companions ?? []).compactMap(IntentUnderstanding.Companion.init(rawValue:))),
                wishes: Self.texts(wishes, count: 6, maximumLength: 60),
                // Unknown kinds from a newer backend are skipped, never guessed.
                wishKinds: Array(Self.unique((wishKinds ?? []).compactMap(WishKind.init(rawValue:))).prefix(8)),
                requiredWishKinds: Self.unique((requiredWishKinds ?? []).compactMap(WishKind.init(rawValue:))),
                namedTrails: Self.texts(namedTrails, count: 3, maximumLength: 80),
                maximumDistanceKm: Self.bounded(maximumDistanceKm, 0.5...100),
                maximumDurationMinutes: Self.bounded(maximumDurationMinutes, 10...1_440),
                maximumElevationGainMeters: Self.bounded(maximumElevationGainMeters, 10...5_000),
                bikeType: bikeType,
                bikeAssist: bikeAssist,
                requestedDays: requestedDays,
                routeShapeUnstated: routeShapeUnstated,
                trailEndpoints: Self.texts(trailEndpoints, count: 2, maximumLength: 80),
                startSuggestion: startSuggestion
            )
        }

        /// A suggested place name: cleaned like every other text, at most 160 characters.
        static func place(_ value: String) -> String? {
            text(value, maximumLength: 160)
        }

        static func text(_ value: String?, maximumLength: Int) -> String? {
            guard let value else { return nil }
            let cleaned = value.components(separatedBy: .controlCharacters).joined(separator: " ")
                .replacingOccurrences(of: "[<>]", with: " ", options: .regularExpression)
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return cleaned.isEmpty || cleaned.count > maximumLength ? nil : cleaned
        }

        private static func texts(_ values: [String]?, count: Int, maximumLength: Int) -> [String] {
            var seen = Set<String>()
            return (values ?? []).compactMap { text($0, maximumLength: maximumLength) }
                .filter { seen.insert($0.lowercased()).inserted }
                .prefix(count).map { $0 }
        }

        private static func unique<Value: Hashable>(_ values: [Value]) -> [Value] {
            var seen = Set<Value>()
            return values.filter { seen.insert($0).inserted }
        }

        private static func bounded(_ value: Double?, _ range: ClosedRange<Double>) -> Double? {
            guard let value, value.isFinite, range.contains(value) else { return nil }
            return value
        }
    }

    func adventureIntent(fallbackRawPrompt: String) throws -> AdventureIntent {
        guard parserSource == "remoteAI" else {
            throw RemoteAIIntentParsingProvider.ProviderError.invalidResponse
        }

        let activity = try activityTypeValue()
        let biking = activity == .biking
        let desiredFeatures = desiredFeatures.compactMap(Self.desiredFeatureValue)
        var explicitness = RoutePromptParser().hikingPreferenceExplicitness(in: fallbackRawPrompt)
        // The word lists miss wishes such as "an der Ilmenau entlang". Once the planner read
        // one from the words, the saved profile must not replace it.
        if explicitness.requestedExperiences == .omitted, !desiredFeatures.isEmpty {
            explicitness.requestedExperiences = .specified
        }
        return AdventureIntent(
            rawPrompt: rawPrompt ?? fallbackRawPrompt,
            parserSource: .remoteAI,
            confidence: confidence,
            activityType: activity,
            routeType: try routeTypeValue(fallbackRawPrompt: fallbackRawPrompt),
            startLocationQuery: cleanOptional(startLocationQuery),
            endLocationQuery: cleanOptional(endLocationQuery),
            regionQuery: cleanOptional(regionQuery),
            targetDistanceKm: targetDistanceKm,
            targetDurationMinutes: targetDurationMinutes.map { Int($0.rounded()) },
            difficulty: difficultyValue(),
            desiredFeatures: desiredFeatures,
            avoidFeatures: avoidFeatures.compactMap(Self.avoidFeatureValue),
            mustHaveResearchExperiences: (mustHaveExperiences ?? [])
                .compactMap(Self.researchExperienceValue)
                .map(MustHaveResearchExperienceConstraint.init(experience:)),
            preferredResearchExperiences: (preferredExperiences ?? [])
                .compactMap(Self.researchExperienceValue),
            maximumElevationGainMeters: maxElevationGainMeters.flatMap {
                $0.isFinite && (0...20_000).contains($0)
                    ? Int($0.rounded())
                    : nil
            },
            transportMode: transportModeValue(),
            preferenceExplicitness: explicitness,
            understanding: understandingValue(biking: biking)
        )
    }

    private func understandingValue(biking: Bool) -> IntentUnderstanding? {
        // Bounds and wholeness are checked on the Double first: Int(1e100) would trap.
        let requestedDays = MultiDayPromptReading.wholeDays(durationDays?.value)
        let suggestion = startSuggestion?.value
        // A day count or a suggested start alone still has to reach the planner, even without
        // an understanding step.
        let remote = understanding ?? (requestedDays == nil && suggestion == nil ? nil : RemoteUnderstanding(
            summary: nil, mustVisitPlaces: nil, companions: nil, wishes: nil, wishKinds: nil,
            requiredWishKinds: nil, namedTrails: nil, maximumDistanceKm: nil,
            maximumDurationMinutes: nil, maximumElevationGainMeters: nil
        ))
        return remote?.intentUnderstanding(
            bikeType: biking ? bikeType.flatMap(IntentUnderstanding.BikeType.init(rawValue:)) : nil,
            bikeAssist: biking ? bikeAssist : nil,
            requestedDays: requestedDays,
            routeShapeUnstated: routeType == nil,
            trailEndpoints: trailEndpoints?.values,
            startSuggestion: suggestion
        )
    }

    private func activityTypeValue() throws -> ActivityType {
        switch activityType {
        case "hiking":
            return .hiking
        case "trailRunning":
            return .trailRunning
        case "biking":
            return .biking
        case nil:
            // Not naming an activity is normal ("something nice near Ilsenburg"). Hiking is the
            // default outing; preference explicitness still lets a saved profile choose.
            return .hiking
        default:
            throw RemoteAIIntentParsingProvider.ProviderError.invalidResponse
        }
    }

    private func routeTypeValue(fallbackRawPrompt: String) throws -> TrailRouteType {
        switch routeType {
        case "loop":
            return .loop
        case "pointToPoint":
            return .pointToPoint
        case nil:
            if hasText(endLocationQuery), hasText(startLocationQuery) {
                return .pointToPoint
            }
            // Without a usable shape the request becomes a loop; validation then asks for the
            // missing place instead of failing the whole request.
            return .loop
        default:
            throw RemoteAIIntentParsingProvider.ProviderError.invalidResponse
        }
    }

    private func difficultyValue() -> RouteDifficulty? {
        switch difficulty {
        case "easy":
            .easy
        case "moderate":
            .moderate
        case "hard":
            .challenging
        default:
            nil
        }
    }

    private func transportModeValue() -> TransportMode? {
        switch transportMode {
        case "walking":
            .walking
        case "cycling":
            .cycling
        default:
            nil
        }
    }

    private static func desiredFeatureValue(_ value: String) -> DesiredFeature? {
        switch value {
        case "viewpoint":
            .viewpoint
        case "forest":
            .forest
        case "water":
            .water
        case "quiet":
            .quiet
        case "sunset":
            .sunset
        default:
            nil
        }
    }

    private static func researchExperienceValue(
        _ value: String
    ) -> ResearchExperience? {
        switch value {
        case "viewpoint":
            .viewpoint
        case "waterfall":
            .waterfall
        case "peak":
            .peak
        case "lake":
            .lake
        case "alpineHut":
            .alpineHut
        default:
            nil
        }
    }

    private static func avoidFeatureValue(_ value: String) -> AvoidFeature? {
        switch value {
        case "majorRoads":
            .majorRoads
        case "steepClimbs":
            .steepClimbs
        case "repeatedPath":
            .repeatedPath
        default:
            nil
        }
    }

    private func cleanOptional(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func hasText(_ value: String?) -> Bool {
        guard let value else { return false }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum IntentValidationError: LocalizedError, Equatable {
    case missingLoopStartOrRegion
    case missingPointToPointStart
    case missingPointToPointEnd
    case ambiguousRouteType
    case vagueHikingRequest
    case unreasonableDistance(Double)

    var errorDescription: String? {
        switch self {
        case .missingLoopStartOrRegion:
            IntentClarificationQuestion.missingLocation
        case .missingPointToPointStart:
            IntentClarificationQuestion.missingLocation
        case .missingPointToPointEnd:
            IntentClarificationQuestion.missingEnd
        case .ambiguousRouteType:
            IntentClarificationQuestion.ambiguousRouteType
        case .vagueHikingRequest:
            IntentClarificationQuestion.vagueArea
        case .unreasonableDistance:
            "Choose a realistic distance for this route."
        }
    }
}

enum IntentValidationStatus: String, Hashable, Sendable {
    case valid
    case repaired
    case needsClarification
    case invalid
}

enum IntentMissingField: String, Hashable, Sendable {
    case routeType
    case startLocationQuery
    case endLocationQuery
    case regionQuery
}

enum IntentClarificationQuestion {
    nonisolated static let missingLocation = "Where should the route start?"
    nonisolated static let missingEnd = "Where do you want to go?"
    nonisolated static let ambiguousRouteType = "Should this be a loop or a route to a destination?"
    nonisolated static let vagueArea = "Which area should I plan around?"
    nonisolated static let multiDayStart = "Where should the multi-day tour start?"
    nonisolated static let multiDayEnd = "Where should the multi-day tour end?"
    /// Shown under a multi-day question, so the user sees how the request is being read.
    nonisolated static let multiDaySupportingText = "Multi-day tours run from the start to a different destination. Places to stay are shown only where they are mapped."
    /// Asked once when a request may span several days but also reads like one day.
    nonisolated static let tripLength = "Multi-day tour or day route?"
    /// Shown when the end given for a multi-day tour is the start's place again.
    nonisolated static let multiDaySameEnd = "The destination has to be a different place from the start. Choose another destination."
}

struct IntentValidationResult: Sendable {
    let status: IntentValidationStatus
    let intentForRouting: AdventureIntent?
    let validatedIntent: ValidatedAdventureIntent?
    let repaired: Bool
    let repairReason: String?
    let missingFields: [IntentMissingField]
    let clarificationReason: String?
    let clarificationQuestion: String?
    let validationError: IntentValidationError?
}

struct IntentRepairService: Sendable {
    struct Result: Hashable, Sendable {
        let intent: AdventureIntent
        let repaired: Bool
        let repairReason: String?
    }

    func repair(_ intent: AdventureIntent) -> Result {
        var repairedIntent = intent
        var reasons: [String] = []

        // A wish or sentence fragment in a location field is dropped before anything else,
        // so the app asks where to go instead of searching the map for "Wasserfall sehen …".
        let start = plausible(intent.startLocationQuery)
        let end = plausible(intent.endLocationQuery)
        let region = plausible(intent.regionQuery)
        if start != intent.startLocationQuery || end != intent.endLocationQuery || region != intent.regionQuery {
            repairedIntent = copy(
                intent,
                routeType: intent.routeType,
                startLocationQuery: start,
                endLocationQuery: end,
                regionQuery: region
            )
            reasons.append("Dropped a location query that reads as a wish or sentence, not a place.")
        }

        if repairedIntent.routeType == .loop,
           !hasText(repairedIntent.startLocationQuery),
           hasText(repairedIntent.regionQuery) {
            repairedIntent = copy(
                repairedIntent,
                routeType: .loop,
                startLocationQuery: repairedIntent.regionQuery,
                endLocationQuery: nil,
                regionQuery: repairedIntent.regionQuery
            )
            reasons.append("Used regionQuery as startLocationQuery for loop routing.")
        }

        if repairedIntent.routeType == .pointToPoint,
           !hasText(repairedIntent.endLocationQuery),
           IntentPromptHeuristics.indicatesLoop(
                repairedIntent.rawPrompt,
                hasLocation: hasText(repairedIntent.startLocationQuery) || hasText(repairedIntent.regionQuery)
           ),
           hasText(repairedIntent.startLocationQuery) || hasText(repairedIntent.regionQuery) {
            repairedIntent = copy(
                repairedIntent,
                routeType: .loop,
                startLocationQuery: repairedIntent.startLocationQuery ?? repairedIntent.regionQuery,
                endLocationQuery: nil,
                regionQuery: repairedIntent.regionQuery
            )
            reasons.append("Repaired pointToPoint intent without an end location to loop based on loop wording.")
        }

        return Result(
            intent: repairedIntent,
            repaired: !reasons.isEmpty,
            repairReason: reasons.isEmpty ? nil : reasons.joined(separator: " ")
        )
    }

    private func plausible(_ query: String?) -> String? {
        guard hasText(query) else { return query }
        return LocationQueryPlausibility.isPlausible(query) ? query : nil
    }

    private func copy(
        _ intent: AdventureIntent,
        routeType: TrailRouteType,
        startLocationQuery: String?,
        endLocationQuery: String?,
        regionQuery: String?
    ) -> AdventureIntent {
        AdventureIntent(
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
            preferenceExplicitness: intent.preferenceExplicitness,
            understanding: intent.understanding
        )
    }

    private func hasText(_ value: String?) -> Bool {
        guard let value else { return false }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum IntentPromptHeuristics {
    static func indicatesLoop(_ prompt: String, hasLocation: Bool) -> Bool {
        let normalized = normalized(prompt)
        if ["rundwanderung", "rundweg", "rundtour", "round trip", "loop"].contains(where: normalized.contains) {
            return true
        }

        guard hasLocation else { return false }
        return matches(#"\b(?:around|near|bei|um)\s+[\p{L}\p{N}]"#, in: normalized)
    }

    static func isVagueHikingRequest(_ prompt: String) -> Bool {
        let normalized = normalized(prompt)
        let hasActivity = ["hike", "wanderung", "wandern", "route", "tour", "trailrun", "lauf"].contains(where: normalized.contains)
        let hasLocationCue = matches(#"\b(?:in|im|bei|near|around|um|from|von|nach|to|zum|zur)\s+[\p{L}\p{N}]"#, in: normalized)
        return hasActivity && !hasLocationCue
    }

    static func indicatesPointToPoint(_ prompt: String) -> Bool {
        matches(#"\b(?:from|von)\s+.+\b(?:to|nach|zum|zur)\b"#, in: normalized(prompt))
            || matches(#"\b(?:nach|to|zum|zur)\s+[\p{L}\p{N}]"#, in: normalized(prompt))
    }

    private static func normalized(_ prompt: String) -> String {
        prompt.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "de_DE")
        )
    }

    private static func matches(_ pattern: String, in value: String) -> Bool {
        value.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

struct IntentValidationService: Sendable {
    private let repairService: IntentRepairService

    init(repairService: IntentRepairService = IntentRepairService()) {
        self.repairService = repairService
    }

    func validateResult(_ intent: AdventureIntent) -> IntentValidationResult {
        let repair = repairService.repair(intent)
        let repairedIntent = repair.intent

        if let distance = repairedIntent.targetDistanceKm,
           distance <= 0 || distance > 300 {
            return IntentValidationResult(
                status: .invalid,
                intentForRouting: repair.repaired ? repairedIntent : intent,
                validatedIntent: nil,
                repaired: repair.repaired,
                repairReason: repair.repairReason,
                missingFields: [],
                clarificationReason: "unreasonableDistance",
                clarificationQuestion: nil,
                validationError: .unreasonableDistance(distance)
            )
        }

        let missingFields = missingFields(for: repairedIntent)
        guard missingFields.isEmpty else {
            let issue = clarificationIssue(for: repairedIntent, missingFields: missingFields)
            return IntentValidationResult(
                status: .needsClarification,
                intentForRouting: repair.repaired ? repairedIntent : intent,
                validatedIntent: nil,
                repaired: repair.repaired,
                repairReason: repair.repairReason,
                missingFields: missingFields,
                clarificationReason: issue.reason,
                clarificationQuestion: issue.question,
                validationError: issue.error
            )
        }

        let validated = ValidatedAdventureIntent(intent: repairedIntent)
        return IntentValidationResult(
            status: repair.repaired ? .repaired : .valid,
            intentForRouting: repairedIntent,
            validatedIntent: validated,
            repaired: repair.repaired,
            repairReason: repair.repairReason,
            missingFields: [],
            clarificationReason: nil,
            clarificationQuestion: nil,
            validationError: nil
        )
    }

    func validate(_ intent: AdventureIntent) throws -> ValidatedAdventureIntent {
        let result = validateResult(intent)
        if let validatedIntent = result.validatedIntent {
            return validatedIntent
        }

        throw result.validationError ?? IntentValidationError.vagueHikingRequest
    }

    private func missingFields(for intent: AdventureIntent) -> [IntentMissingField] {
        var missingFields: [IntentMissingField] = []

        switch intent.routeType {
        case .loop:
            if !hasText(intent.startLocationQuery) && !hasText(intent.regionQuery) {
                missingFields.append(.startLocationQuery)
                missingFields.append(.regionQuery)
            }
        case .pointToPoint:
            if !hasText(intent.startLocationQuery) {
                missingFields.append(.startLocationQuery)
            }
            if !hasText(intent.endLocationQuery) {
                missingFields.append(.endLocationQuery)
            }
        case .multiDay:
            if !hasText(intent.startLocationQuery) {
                missingFields.append(.startLocationQuery)
            }
            if !hasText(intent.endLocationQuery) {
                missingFields.append(.endLocationQuery)
            }
        }

        return missingFields
    }

    private func clarificationIssue(
        for intent: AdventureIntent,
        missingFields: [IntentMissingField]
    ) -> (reason: String, question: String, error: IntentValidationError) {
        let missingStart = missingFields.contains(.startLocationQuery)
        let missingRegion = missingFields.contains(.regionQuery)
        let missingEnd = missingFields.contains(.endLocationQuery)

        // One question per missing place, worded so the user sees the request is read as
        // a multi-day tour (start first, as the clarification order asks for it first).
        if intent.routeType == .multiDay, missingStart || missingEnd {
            return missingStart
                ? ("missingMultiDayStart", IntentClarificationQuestion.multiDayStart, .missingPointToPointStart)
                : ("missingMultiDayEnd", IntentClarificationQuestion.multiDayEnd, .missingPointToPointEnd)
        }

        if missingStart, missingEnd {
            return (
                "vagueHikingRequest",
                IntentClarificationQuestion.vagueArea,
                .vagueHikingRequest
            )
        }

        if intent.routeType == .loop, missingStart, missingRegion {
            let question = IntentPromptHeuristics.isVagueHikingRequest(intent.rawPrompt)
                ? IntentClarificationQuestion.vagueArea
                : IntentClarificationQuestion.missingLocation
            return (
                "missingLoopStartOrRegion",
                question,
                .missingLoopStartOrRegion
            )
        }

        if missingEnd {
            return (
                "missingPointToPointEnd",
                IntentClarificationQuestion.missingEnd,
                .missingPointToPointEnd
            )
        }

        return (
            "missingPointToPointStart",
            IntentClarificationQuestion.missingLocation,
            .missingPointToPointStart
        )
    }

    private func hasText(_ value: String?) -> Bool {
        guard let value else { return false }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
