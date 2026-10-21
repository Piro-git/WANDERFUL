#if DEBUG && WANDERFUL_PRIVATE_RESEARCH_OWNER
import CryptoKit
import Foundation
import SwiftUI

/// No listener, signature-return API or alternate authentication. The only network
/// work is initiated explicitly by the ordinary PlannerViewModel after a fresh permit.
nonisolated struct OwnerNativeRouteObservation: Sendable {
    let verified: Bool
    let licensedPhotoCount: Int
    let distanceMeters: Double
    let durationSeconds: Double
}

/// Closed diagnostic values only; error descriptions, URLs, headers and response
/// content never enter the native failure receipt.
nonisolated struct OwnerNativeFailureDiagnostic: Sendable, Equatable {
    enum Category: String, Sendable {
        case transportTimeout = "transport_timeout"
        case responseBinding = "response_binding"
        case intentReceipt = "intent_receipt"
        case httpStatus = "http_status"
        case other
    }
    let category: Category
    let urlErrorCode: Int?
    let httpStatus: Int?

    init(category: Category, urlErrorCode: Int? = nil, httpStatus: Int? = nil) {
        self.category = category
        self.urlErrorCode = urlErrorCode
        self.httpStatus = httpStatus.flatMap { (100...599).contains($0) ? $0 : nil }
    }

    static func intentError(_ error: Error, httpStatus: Int? = nil) -> Self {
        let urlError = error as? URLError
        return Self(category: urlError?.code == .timedOut ? .transportTimeout : .other,
                    urlErrorCode: urlError?.code.rawValue, httpStatus: httpStatus)
    }
}

actor OwnerCampaignRuntime {
    static let shared = OwnerCampaignRuntime()
    private var binding: OwnerCampaignBinding?
    private var httpClaimed = false
    private var deadline: Date?
    private var startedAt: Date?
    private var serverPlanElapsedMs: Double?
    private var requestBodies: [String: Data] = [:]
    private var serverPlanSHA256: String?
    private var issuedIntentSHA256: String?
    private var planAccepted = false
    private enum FailureOperation: String { case auth, intent, plan }
    private var failureDiagnostic: OwnerNativeFailureDiagnostic?
    private var failureOperation: FailureOperation?
    private let suppliedMetadata: [String: String]?
    private let suppliedDirectory: URL?
    private let suppliedArguments: [String]?
    private let suppliedResearchConfiguration: Bool?
    private let now: @Sendable () -> Date

    // Immutable dependencies allow fixture tests without changing shared/live state.
    init(metadata: [String: String]? = nil, directory: URL? = nil, arguments: [String]? = nil,
         researchConfigurationAllowed: Bool? = nil, now: @escaping @Sendable () -> Date = { .now }) {
        suppliedMetadata = metadata; suppliedDirectory = directory; suppliedArguments = arguments
        suppliedResearchConfiguration = researchConfigurationAllowed; self.now = now
    }

    private func metadataValue(_ key: String) -> String? {
        if let suppliedMetadata { return suppliedMetadata[key] }
        return Bundle.main.object(forInfoDictionaryKey: key) as? String
    }

    private var arguments: [String] { suppliedArguments ?? ProcessInfo.processInfo.arguments }

    private func evidenceDirectory() throws -> URL {
        if let suppliedDirectory { return suppliedDirectory }
        return try Self.directory()
    }

    nonisolated static func isConfigured(bundle: Bundle = .main) -> Bool {
        !(bundle.object(forInfoDictionaryKey: "WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256") as? String ?? "").isEmpty
    }

    nonisolated static func directory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: false).appendingPathComponent("WanderfulCampaign", isDirectory: true)
    }

    private func load() throws -> OwnerCampaignBinding? {
        guard !(metadataValue("WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256") ?? "").isEmpty else { return nil }
        if let binding {
            guard now() < binding.expiresAt else { throw OwnerCampaignBinding.Failure.expired }
            return binding
        }
        let keys = ["WANDERFUL_OWNER_CAMPAIGN_PACKAGE_SHA256", "WANDERFUL_OWNER_CAMPAIGN_STAGE",
                    "WANDERFUL_OWNER_CAMPAIGN_APPROVAL_SHA256", "WANDERFUL_NATIVE_SOURCE_COMMIT",
                    "CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion", "TRAILMIND_APP_ENVIRONMENT",
                    "WANDERFUL_OWNER_ACCESS_ORIGIN", "WANDERFUL_OWNER_ACCESS_EXPIRES_AT"]
        let metadata = Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            metadataValue(key).map { (key, $0) }
        })
        let data = try Self.readBounded(evidenceDirectory().appendingPathComponent("package.json"), maximum: 32_768)
        let value = try OwnerCampaignBinding(package: data, metadata: metadata, now: now())
        binding = value
        return value
    }

    func validateConfiguration() throws { _ = try load() }

    func validateKey(_ keyID: String) throws {
        if let binding = try load(), keyID != binding.keyID { throw OwnerCampaignBinding.Failure.invalidBinding }
    }

    private func checkDeadline() throws {
        if let deadline, now() >= deadline { throw OwnerCampaignBinding.Failure.expired }
    }

    func claimHTTPPermit() throws -> OwnerCampaignBinding {
        guard !httpClaimed, let binding = try load(), binding.stage == "http",
              arguments.contains("--wanderful-native-http-probe"),
              metadataValue("WANDERFUL_NATIVE_HTTP_PROBE_ENABLED") == "true",
              suppliedResearchConfiguration ?? (OwnerAccessConfiguration.loadForResearch(configuration: WanderfulAppConfigurationSnapshot.configuration) != nil),
              let pin = metadataValue("WANDERFUL_NATIVE_HTTP_PROBE_PERMIT_SHA256"),
              OwnerCampaignBinding.isHex(pin) else { throw OwnerCampaignBinding.Failure.invalidBinding }
        let directory = try evidenceDirectory(), permitURL = directory.appendingPathComponent("http-permit.json")
        let permit = try Self.readBounded(permitURL, maximum: 2_048)
        try binding.validateHTTPActivation(arguments: arguments, metadata: [
            "WANDERFUL_NATIVE_HTTP_PROBE_ENABLED": "true", "WANDERFUL_NATIVE_HTTP_PROBE_PERMIT_SHA256": pin], permit: permit, now: now())
        // Exclusive durable claim precedes key access and every HTTP request.
        // Relaunch/failure never deletes it, extends a grant or buys another try.
        let marker = directory.appendingPathComponent(binding.campaignID + ".http.claimed")
        try Data(binding.manifestSHA256.utf8).write(to: marker, options: [.withoutOverwriting, .completeFileProtection])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: marker.path)
        try FileManager.default.removeItem(at: permitURL)
        httpClaimed = true
        startedAt = now()
        deadline = min(binding.expiresAt, now().addingTimeInterval(180))
        return binding
    }

    func beforeSend(_ request: URLRequest) throws {
        guard let binding = try load() else { return }
        try checkDeadline()
        guard binding.stage != "http" || httpClaimed else { throw OwnerCampaignBinding.Failure.invalidBinding }
        try binding.validateRequest(request, now: now())
        let path = request.url!.path
        guard path.hasPrefix("/api/private-owner/") else { return } // Never persist auth bodies/headers.
        let name = path.hasSuffix("parse-intent") ? "intent" : "plan"
        // A permitted pre-provider session refresh starts a fresh attempt;
        // a prior rejected response must not mark a later success as failed.
        failureDiagnostic = nil
        failureOperation = nil
        let body = request.httpBody!
        if let prior = requestBodies[name] {
            guard prior == body else { throw OwnerCampaignBinding.Failure.invalidRequest }
            return // Existing explicit pre-provider session-expiry renewal only; server CAS is authoritative.
        }
        try write(body, name: name + "-request.json", binding: binding)
        requestBodies[name] = body
    }

    func recordIntentFailure(_ diagnostic: OwnerNativeFailureDiagnostic) {
        guard binding != nil, failureDiagnostic == nil else { return }
        failureDiagnostic = diagnostic
        failureOperation = .intent
    }

    private func recordResponseFailure(_ category: OwnerNativeFailureDiagnostic.Category,
                                       request: URLRequest, status: Int) {
        failureDiagnostic = .init(category: category, httpStatus: status)
        switch request.url?.path {
        case "/api/private-owner/parse-intent": failureOperation = .intent
        case "/api/private-owner/llm-plan-route": failureOperation = .plan
        default: failureOperation = .auth
        }
    }

    func afterResponse(_ request: URLRequest, response: HTTPURLResponse, data: Data) throws {
        guard let binding = try load() else { return }
        try checkDeadline()
        do {
            try binding.validateResponse(response, request: request, now: now())
        } catch {
            recordResponseFailure(.responseBinding, request: request, status: response.statusCode)
            throw error
        }
        guard response.statusCode == 200 else {
            recordResponseFailure(.httpStatus, request: request, status: response.statusCode)
            return
        }
        guard request.url!.path.hasPrefix("/api/private-owner/") else { return }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            recordResponseFailure(.other, request: request, status: response.statusCode)
            throw OwnerCampaignBinding.Failure.invalidResponse
        }
        if request.url!.path.hasSuffix("parse-intent") {
            guard let receipt = object["campaignIntentReceipt"] as? [String: Any], receipt["schemaVersion"] as? Int == 1,
                  receipt["stage"] as? String == binding.stage,
                  let hash = receipt["intentResultSHA256"] as? String, OwnerCampaignBinding.isHex(hash) else {
                recordResponseFailure(.intentReceipt, request: request, status: response.statusCode)
                throw OwnerCampaignBinding.Failure.invalidResponse
            }
            issuedIntentSHA256 = hash
        } else {
            guard issuedIntentSHA256 != nil,
                  let receipt = object["campaignReceipt"] as? [String: Any], receipt["schemaVersion"] as? Int == 1,
                  receipt["stage"] as? String == binding.stage, receipt["pass"] as? Bool == true,
                  receipt["unknown"] as? Bool == false, receipt["httpStatus"] as? Int == 200,
                  let elapsed = receipt["elapsedMs"] as? Double, elapsed >= 0, elapsed < 120_000,
                  let hash = receipt["planSHA256"] as? String, OwnerCampaignBinding.isHex(hash),
                  let acceptance = receipt["acceptance"] as? [String: Any],
                  ["sourceAndGeometryValidated", "hasLicensedPlacePhoto", "remoteIntent", "planWithinNativeDeadline", "photoReachabilityVerified"].allSatisfy({ acceptance[$0] as? Bool == true }) else {
                recordResponseFailure(.other, request: request, status: response.statusCode)
                throw OwnerCampaignBinding.Failure.invalidResponse
            }
            serverPlanSHA256 = hash; serverPlanElapsedMs = elapsed; planAccepted = true
        }
        // Deliberately closed evidence: no response prose, URL query, credential or auth material.
        try write(try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "stage": binding.stage,
            "manifestSHA256": binding.manifestSHA256, "backendCommit": binding.backendCommit,
            "backendTree": binding.backendTree, "responseHeadersVerified": true,
            "backendPlanElapsedMs": serverPlanElapsedMs as Any? ?? NSNull(), "issuedIntentSHA256": issuedIntentSHA256 as Any? ?? NSNull(),
            "serverCanonicalPlanSHA256": serverPlanSHA256 as Any? ?? NSNull(), "planAccepted": planAccepted], options: [.sortedKeys]),
            name: request.url!.path.hasSuffix("parse-intent") ? "intent-receipt.json" : "plan-receipt.json", binding: binding)
    }

    func finish(outcome: String, observation: OwnerNativeRouteObservation?) throws -> Bool {
        guard let binding = try load() else { throw OwnerCampaignBinding.Failure.invalidBinding }
        let success = outcome == "routed" && planAccepted && observation?.verified == true &&
            (observation?.licensedPhotoCount ?? 0) > 0 && now() < binding.expiresAt &&
            now() < (deadline ?? binding.expiresAt)
        let receipt: [String: Any] = ["schemaVersion": 1, "kind": "normal_native_HTTP_probe_not_phone_acceptance",
            "stage": binding.stage, "finishedAtUnixSeconds": now().timeIntervalSince1970,
            "elapsedMs": startedAt.map { now().timeIntervalSince($0) * 1_000 } as Any? ?? NSNull(),
            "outcome": success ? "routed" : outcome == "routed" ? "failed" : outcome,
            "nativeDecodedRoute": success, "backendClaimedAcceptance": planAccepted,
            "canonicalPlanHashRequiresNodeReview": true, "manifestSHA256": binding.manifestSHA256,
            "packageSHA256": binding.manifestFileSHA256, "nativeCommit": binding.nativeCommit,
            "backendCommit": binding.backendCommit, "backendTree": binding.backendTree,
            "issuedIntentSHA256": issuedIntentSHA256 as Any? ?? NSNull(),
            "serverCanonicalPlanSHA256": serverPlanSHA256 as Any? ?? NSNull(),
            "intentRawBodySHA256": requestBodies["intent"].map(OwnerCampaignBinding.sha256) as Any? ?? NSNull(),
            "planRawBodySHA256": requestBodies["plan"].map(OwnerCampaignBinding.sha256) as Any? ?? NSNull(),
            "distanceMeters": observation?.distanceMeters as Any? ?? NSNull(),
            "durationSeconds": observation?.durationSeconds as Any? ?? NSNull(),
            "licensedPhotoCount": observation?.licensedPhotoCount ?? 0,
            "failureCategory": failureDiagnostic?.category.rawValue as Any? ?? NSNull(),
            "failureOperation": failureOperation?.rawValue as Any? ?? NSNull(),
            "urlErrorCode": failureDiagnostic?.urlErrorCode as Any? ?? NSNull(),
            "httpStatus": failureDiagnostic?.httpStatus as Any? ?? NSNull(),
            "phoneVisualAcceptance": false, "savePackingAcceptance": false]
        try write(try JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]), name: "native-result.json", binding: binding)
        return success
    }

    private nonisolated static func readBounded(_ url: URL, maximum: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maximum + 1) ?? Data()
        guard !data.isEmpty, data.count <= maximum else { throw OwnerCampaignBinding.Failure.invalidBinding }
        return data
    }

    private func write(_ data: Data, name: String, binding: OwnerCampaignBinding) throws {
        let destination = try evidenceDirectory().appendingPathComponent(binding.campaignID + "-" + binding.stage, isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700, .protectionKey: FileProtectionType.complete])
        try data.write(to: destination.appendingPathComponent(name), options: [.withoutOverwriting, .completeFileProtection])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.appendingPathComponent(name).path)
    }
}

struct OwnerNativeHTTPProbeView: View {
    let planner: PlannerViewModel
    let appModel: AppModel
    @State private var status = "Private acceptance is inactive."
    @State private var started = false
    @State private var presentsPlannerUI = false

    static var shouldWithholdRouteUI: Bool {
        shouldWithholdRouteUI(arguments: ProcessInfo.processInfo.arguments)
    }

    static func shouldWithholdRouteUI(arguments: [String]) -> Bool {
        // Campaign metadata gates network access, never the normal UI or saved routes.
        arguments.contains("--wanderful-native-http-probe")
    }

    var body: some View {
        if presentsPlannerUI {
            // Show the actual existing planner state: accepted suggestions,
            // an honest recovery/clarification, or Home before planning started.
            AppShellView(planner: planner)
        } else {
            VStack(spacing: 16) {
                Image(systemName: "lock.shield").font(.largeTitle)
                Text(status).multilineTextAlignment(.center)
            }.padding(32).task { await runOnce() }
        }
    }

    @MainActor private func runOnce() async {
        guard !started else { return }; started = true
        guard ProcessInfo.processInfo.arguments.contains("--wanderful-native-http-probe") else { return }
        var acceptedRoute = false
        defer {
            // A decoded suggestion alone is not technical acceptance. Preserve
            // the normal error/clarification states and never generate on exit.
            if !acceptedRoute, case .suggestionsReady = planner.state {
                planner.transitionToFailure(OutdoorAdventurePlanningClientFailure.invalidResponse,
                    requestID: nil, originalPrompt: planner.prompt, stage: .preparation, preparedAttempt: nil)
            }
            presentsPlannerUI = true
        }
        do {
            let binding = try await OwnerCampaignRuntime.shared.claimHTTPPermit()
            let key = try await OwnerAccessKeychainSigner(requiresExistingKey: true).publicKey()
            try await OwnerCampaignRuntime.shared.validateKey(OwnerAccessProof.keyID(for: key))
            await appModel.loadHikingProfileStateIfNeeded()
            planner.interfaceLanguage = binding.locale == "de" ? .german : .english
            status = "Private acceptance is running."
            let timer = Task { @MainActor in
                do { try await Task.sleep(for: .seconds(180)); planner.cancelGeneration() } catch { }
            }
            defer { timer.cancel() }
            planner.startPlanning(prompt: binding.prompt)
            await planner.generate()
            let outcome: String
            switch planner.state {
            case .suggestionsReady: outcome = "routed"
            case .awaitingClarification: outcome = "clarification"
            case .cancelled: outcome = "cancelled"
            default: outcome = "failed"
            }
            let observation = planner.suggestions.first.map { suggestion in
                OwnerNativeRouteObservation(verified: suggestion.route.isVerifiedRoutedResult,
                    licensedPhotoCount: suggestion.route.dynamicResearchStops.filter { $0.photo != nil }.count,
                    distanceMeters: suggestion.route.distanceKilometers * 1_000,
                    durationSeconds: suggestion.route.durationHours * 3_600)
            }
            let accepted = try await OwnerCampaignRuntime.shared.finish(outcome: outcome, observation: observation)
            status = accepted ? "Private result recorded. Phone acceptance awaits review." : "Private acceptance stopped: " + outcome + "."
            acceptedRoute = accepted
        } catch {
            planner.cancelGeneration()
            _ = try? await OwnerCampaignRuntime.shared.finish(outcome: "failed", observation: nil)
            status = "Private acceptance stopped. Review the local evidence before continuing."
        }
    }
}
#endif
