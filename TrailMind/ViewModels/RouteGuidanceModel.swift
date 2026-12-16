import Foundation
import Observation

enum RouteGuidanceLocationStatus: Equatable, Sendable {
    case locating
    case onRoute
    case checkRoute
}

enum RouteGuidancePauseReason: Equatable, Sendable {
    case user
    case appBackgrounded
}

enum RouteGuidanceBlockReason: Equatable, Sendable {
    case routeUnavailable
    case permissionDenied
    case permissionRestricted
    case preciseLocationRequired
    case locationServicesDisabled
}

enum RouteGuidancePhase: Equatable, Sendable {
    case starting
    case guiding
    case paused(RouteGuidancePauseReason)
    case completed
    case ended
    case blocked(RouteGuidanceBlockReason)
    case failed(message: String)
}

@MainActor
@Observable
final class RouteGuidanceModel {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    let route: TrailRoute
    let policy: RouteGuidancePolicy
    let eligibility: RouteGuidanceEligibility

    private(set) var phase: RouteGuidancePhase = .starting
    private(set) var latestLocation: RouteLocationSample?
    private(set) var snapshot: RouteGuidanceSnapshot?
    private(set) var isLocationDelayed = false
    private var hasCurrentLocation = false
    private var isInBackground = false
    private var startGeneration = UUID()

    @ObservationIgnored private let locationService:
        any RouteLocationProviding
    @ObservationIgnored private let clock: any RouteGuidanceClock
    @ObservationIgnored private let screenAwakeController:
        any RouteScreenAwakeControlling
    @ObservationIgnored private var engine: RouteGuidanceEngine?
    @ObservationIgnored private var stalenessMonitor =
        RouteLocationStalenessMonitor()
    @ObservationIgnored private var temporalGate = RouteLocationTemporalGate()
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var noUpdateTask: Task<Void, Never>?

    init(
        route: TrailRoute,
        dependencies: RouteGuidanceDependencies = .live,
        policy: RouteGuidancePolicy = .v1
    ) {
        self.route = route
        self.policy = policy
        eligibility = RouteGuidanceEligibility(route: route)
        locationService = dependencies.makeLocationService(route.activity)
        clock = dependencies.makeClock()
        screenAwakeController = dependencies.makeScreenAwakeController()
        if let plan = RouteGuidancePlan(route: route, policy: policy) {
            engine = RouteGuidanceEngine(plan: plan, policy: policy)
        }
    }

    var interfaceLanguage: AppLanguage = .english

    var isActivelyGuiding: Bool { phase == .guiding }

    /// A retained snapshot from before Pause/Retry must not confirm a new session.
    private var hasReliableCurrentLocation: Bool {
        guard hasCurrentLocation,
              let location = latestLocation,
              location.hasUsableCoordinate,
              location.horizontalAccuracyMeters <= policy.maximumReliableHorizontalAccuracyMeters,
              !isLocationDelayed
        else { return false }
        return true
    }

    var locationStatus: RouteGuidanceLocationStatus {
        guard hasReliableCurrentLocation, let snapshot else { return .locating }
        if case .offRoute = snapshot.adherence { return .checkRoute }
        // Hysteresis delays the warning, but must not affirm a distant first fix.
        return snapshot.projection.distanceFromRouteMeters <= policy.offRouteEntryDistanceMeters
            ? .onRoute : .checkRoute
    }

    var remainingDistanceLabel: String {
        let meters = snapshot?.metrics.remainingVerifiedDistanceMeters ?? route.distanceKilometers * 1_000
        return Self.conservativeDistanceLabel(meters: meters, language: interfaceLanguage)
    }

    var remainingTimeLabel: String {
        let seconds = snapshot?.metrics.estimatedRemainingSeconds ?? route.durationHours * 3_600
        return Self.conservativeTimeLabel(seconds: seconds, language: interfaceLanguage)
    }

    var progressLabel: String {
        let percent = Int(((snapshot?.metrics.progressFraction ?? 0) * 100).rounded(.down))
        return "\(min(max(percent, 0), 100))%"
    }

    /// Uses only the validated instruction projections, never a text heuristic.
    /// Continue/start instructions and already-reached turns cannot produce a zero-distance banner.
    var nextManeuver: RouteGuidanceInstruction? {
        guard let snapshot, let engine else { return nil }
        return engine.plan.instructions.first { instruction in
            guard instruction.distanceAlongRouteMeters - snapshot.metrics.distanceAlongRouteMeters > 0,
                  let sign = route.routeInstructions.first(where: { $0.id == instruction.id })?.sign else { return false }
            return [-8, -7, -3, -2, -1, 1, 2, 3, 4, 5, 6, -6, 7, 8, -98].contains(sign)
        }
    }

    var displayedInstruction: RouteGuidanceInstruction? { nextManeuver ?? snapshot?.nextInstruction }

    var nextInstructionDistanceLabel: String? {
        guard let nextManeuver, let snapshot else { return nil }
        let distance = nextManeuver.distanceAlongRouteMeters - snapshot.metrics.distanceAlongRouteMeters
        guard distance.isFinite, distance > 0 else { return nil }
        return Self.conservativeDistanceLabel(meters: distance, language: interfaceLanguage)
    }

    var mapAccessibilitySummary: String {
        guard let snapshot else {
            return "Waiting for a precise location update."
        }
        switch snapshot.adherence {
        case .onRoute:
            return "Position is near the mapped route. Progress \(progressLabel). Remaining distance \(remainingDistanceLabel)."
        case let .offRoute(distanceMeters):
            return "Position may be off route, approximately \(Self.conservativeDistanceLabel(meters: distanceMeters, language: interfaceLanguage)) from the mapped line. Progress is paused."
        }
    }

    func start() async {
        guard engine != nil, eligibility.isEligible else {
            phase = .blocked(.routeUnavailable)
            return
        }
        guard phase == .starting || isRetryablePhase else { return }
        phase = .starting
        let generation = UUID()
        startGeneration = generation
        let authorization: RouteLocationAuthorization
        if locationService.authorization == .notDetermined {
            authorization = await locationService.requestWhenInUseAuthorization()
        } else {
            authorization = locationService.authorization
        }
        guard !Task.isCancelled, startGeneration == generation, phase == .starting else { return }
        guard !isInBackground else {
            phase = .paused(.appBackgrounded)
            return
        }
        handleAuthorization(authorization)
    }

    func pause() {
        guard phase == .guiding else { return }
        phase = .paused(.user)
        stopMonitoring()
    }

    func resume() {
        guard case .paused = phase else { return }
        handleAuthorization(locationService.authorization)
    }

    func end() {
        guard phase != .ended else { return }
        stopMonitoring()
        phase = .ended
    }

    func retry() async {
        guard isRetryablePhase else { return }
        await start()
    }

    func appDidEnterBackground() {
        isInBackground = true
        // Keep the existing Core Location session alive. Only screen ownership changes.
        screenAwakeController.setGuidanceActive(false)
    }

    func appDidBecomeActive() async {
        isInBackground = false
        if phase == .guiding {
            if locationService.authorization != .authorized {
                stopMonitoring()
                handleAuthorization(locationService.authorization)
            } else {
                isLocationDelayed = stalenessMonitor.isDelayed(at: clock.now(), timeoutSeconds: policy.noUpdateTimeoutSeconds)
                screenAwakeController.setGuidanceActive(true)
            }
        }
        guard case let .blocked(reason) = phase else { return }
        switch reason {
        case .permissionDenied, .permissionRestricted,
             .preciseLocationRequired, .locationServicesDisabled:
            await retry()
        case .routeUnavailable:
            return
        }
    }

    func shutdown() {
        end()
    }

    private var isRetryablePhase: Bool {
        switch phase {
        case .failed, .blocked:
            true
        case .starting, .guiding, .paused, .completed, .ended:
            false
        }
    }

    private func handleAuthorization(_ authorization: RouteLocationAuthorization) {
        switch authorization {
        case .authorized:
            beginMonitoring()
        case .notDetermined:
            phase = .failed(message: "Location permission was not completed. Try again when you’re ready.")
        case .reducedAccuracy:
            phase = .blocked(.preciseLocationRequired)
        case .denied:
            phase = .blocked(.permissionDenied)
        case .restricted:
            phase = .blocked(.permissionRestricted)
        case .servicesDisabled:
            phase = .blocked(.locationServicesDisabled)
        }
    }

    private func beginMonitoring() {
        guard engine != nil else {
            phase = .blocked(.routeUnavailable)
            return
        }
        stopMonitoring()
        phase = .guiding
        isLocationDelayed = false
        let monitoringBeganAt = clock.now()
        temporalGate.beginMonitoring(at: monitoringBeganAt)
        stalenessMonitor.recordUpdate(at: monitoringBeganAt)
        screenAwakeController.setGuidanceActive(true)
        restartNoUpdateTimer()

        let stream = locationService.locationUpdates()
        updatesTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await sample in stream {
                    try Task.checkCancellation()
                    receive(sample)
                }
                guard !Task.isCancelled, phase == .guiding else { return }
                failLocationUpdates(
                    message: "Location updates stopped. Check Location Services and try again."
                )
            } catch is CancellationError {
                return
            } catch let error as RouteLocationServiceError {
                guard !Task.isCancelled else { return }
                handleLocationServiceError(error)
            } catch {
                guard !Task.isCancelled else { return }
                failLocationUpdates(
                    message: "Your location is temporarily unavailable. Try again in an open area."
                )
            }
        }
    }

    private func receive(_ sample: RouteLocationSample) {
        guard phase == .guiding, sample.hasUsableCoordinate else { return }
        let receivedAt = clock.now()
        guard temporalGate.accept(
            timestamp: sample.timestamp,
            receivedAt: receivedAt,
            policy: policy
        ) else { return }
        hasCurrentLocation = true
        latestLocation = sample
        stalenessMonitor.recordUpdate(at: receivedAt)
        isLocationDelayed = false
        restartNoUpdateTimer()

        guard var engine else { return }
        let nextSnapshot = engine.process(sample)
        self.engine = engine
        guard let nextSnapshot else { return }
        snapshot = nextSnapshot
        if nextSnapshot.isComplete {
            stopMonitoring()
            phase = .completed
        }
    }

    private func restartNoUpdateTimer() {
        noUpdateTask?.cancel()
        noUpdateTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await clock.sleep(seconds: policy.noUpdateTimeoutSeconds)
                try Task.checkCancellation()
                guard phase == .guiding else { return }
                isLocationDelayed = stalenessMonitor.isDelayed(
                    at: clock.now(),
                    timeoutSeconds: policy.noUpdateTimeoutSeconds
                )
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }
    }

    private func stopMonitoring() {
        startGeneration = UUID()
        hasCurrentLocation = false
        temporalGate.endMonitoring()
        updatesTask?.cancel()
        updatesTask = nil
        noUpdateTask?.cancel()
        noUpdateTask = nil
        locationService.stopUpdatingLocation()
        screenAwakeController.setGuidanceActive(false)
        isLocationDelayed = false
    }

    private func handleLocationServiceError(_ error: RouteLocationServiceError) {
        stopMonitoring()
        switch error {
        case .permissionDenied:
            phase = .blocked(.permissionDenied)
        case .permissionRestricted:
            phase = .blocked(.permissionRestricted)
        case .preciseLocationRequired:
            phase = .blocked(.preciseLocationRequired)
        case .servicesDisabled:
            phase = .blocked(.locationServicesDisabled)
        case .backgroundModeUnavailable:
            phase = .failed(message: error.localizedDescription)
        case .unavailable:
            phase = .failed(
                message: "Your location is temporarily unavailable. Try again in an open area."
            )
        }
    }

    private func failLocationUpdates(message: String) {
        stopMonitoring()
        phase = .failed(message: message)
    }

    static func conservativeDistanceLabel(meters: Double, language: AppLanguage = .english) -> String {
        RouteDisplayFormat.guidanceDistance(meters: meters, language: language)
    }

    static func conservativeTimeLabel(seconds: Double, language: AppLanguage = .english) -> String {
        RouteDisplayFormat.duration(seconds: ceil(seconds / 300) * 300, language: language)
    }
}
