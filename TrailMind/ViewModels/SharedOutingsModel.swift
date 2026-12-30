import Foundation
import Observation

/// Keeps shared outings in step with the server. The phone's copy comes first: changes show
/// at once, and what could not be sent goes out the next time there is a connection.
@Observable
final class SharedOutingsModel {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    enum Notice: Equatable { case signedOut, offline, notSaved, ended }

    /// What to say about an outing. Nothing while all is well.
    private(set) var notices: [UUID: Notice] = [:]
    /// A link somebody just followed.
    var followed: FollowedLink?

    struct FollowedLink: Identifiable, Hashable { let token: String; var id: String { token } }

    let account: AccountStore
    let authenticator: AppleAccountAuthenticator
    private let service: any SharedOutingServing
    private let outings: OutingsModel
    private let savedRoutes: SavedRoutesModel
    private let defaults: UserDefaults
    private let ownLook: () -> BuddyLook
    private let quiet: Duration

    @ObservationIgnored private var running: Set<UUID> = []
    @ObservationIgnored private var waiting: Set<UUID> = []
    /// Tours of friends this version of the app cannot open.
    private(set) var unreadableRoutes: Set<UUID> = []
    @ObservationIgnored private var packedPaths: [UUID: [GeoPoint]] = [:]
    @ObservationIgnored private var lastRefresh: ContinuousClock.Instant?

    private static let nameKey = "wanderful.outings.ownName"

    init(service: any SharedOutingServing, account: AccountStore, authenticator: AppleAccountAuthenticator, outings: OutingsModel, savedRoutes: SavedRoutesModel,
         ownLook: @escaping () -> BuddyLook, defaults: UserDefaults = .standard, quiet: Duration = .milliseconds(700)) {
        self.service = service
        self.account = account
        self.authenticator = authenticator
        self.outings = outings
        self.savedRoutes = savedRoutes
        self.ownLook = ownLook
        self.defaults = defaults
        self.quiet = quiet
        outings.onChange = { [weak self] id in self?.changed(id) }
    }

    /// Nil unless this build offers accounts and shared outings.
    static func make(outings: OutingsModel, savedRoutes: SavedRoutesModel, ownLook: @escaping () -> BuddyLook, bundle: Bundle = .main) -> SharedOutingsModel? {
        guard isEnabled(info: bundle.infoDictionary ?? [:]), let account = WanderfulAccountAccess.make(bundle: bundle),
              let baseURL = WanderfulAccountAccess.baseURL(bundle: bundle) else { return nil }
        return SharedOutingsModel(service: BackendSharedOutingService(baseURL: baseURL), account: account.store, authenticator: account.authenticator,
                                  outings: outings, savedRoutes: savedRoutes, ownLook: ownLook)
    }

    /// Whether this build offers it, for screens that describe data handling.
    static var isAvailable: Bool { isEnabled(info: Bundle.main.infoDictionary ?? [:]) && WanderfulAccountAccess.isAvailable }

    nonisolated static func isEnabled(info: [String: Any]) -> Bool { info["WANDERFUL_SHARED_OUTINGS_ENABLED"] as? String == "true" }

    /// How this person was called last time.
    var suggestedName: String { defaults.string(forKey: Self.nameKey) ?? "" }

    func hasAccount() async -> Bool { await account.session != nil }

    func signIn(with credential: AppleAccountCredential) async throws {
        try await account.signIn(with: credential)
        lastRefresh = nil
        await refresh()
    }

    // MARK: Keeping up

    /// Everything this account takes part in. Unless somebody asked for it, a second look within a few seconds is skipped.
    func refresh(isAsked: Bool = false) async {
        outings.loadIfNeeded()
        let shared = outings.outings.filter { $0.sharing != nil }
        guard let token = await account.session?.token else {
            for outing in shared { notices[outing.id] = .signedOut }
            return
        }
        guard isAsked || lastRefresh.map({ $0.duration(to: .now) > .seconds(8) }) ?? true else { return }
        lastRefresh = .now
        do {
            let remotes = try await service.list(token)
            for remote in remotes where !running.contains(remote.id) { take(remote) }
            let known = Set(remotes.map(\.id))
            for outing in shared where !known.contains(outing.id) && !running.contains(outing.id) { end(outing.id) }
            for remote in remotes { await sync(remote.id, onlyIfNeeded: true) }
        } catch { for outing in shared { note(error, for: outing.id) } }
    }

    /// Looks for news again and again while the outing is on the screen.
    func follow(_ id: UUID) async {
        while !Task.isCancelled, outings.outing(id)?.sharing != nil {
            await sync(id)
            try? await Task.sleep(for: .seconds(20))
        }
    }

    /// Somebody adjusted a saved tour here. In a shared outing the others get the new path.
    func routeAdjusted(_ route: UUID) {
        guard let outing = outings.outing(with: route), outing.sharing != nil else { return }
        outings.change(outing.id) { $0.sharing?.unsentRoutes.insert(route) }
    }

    /// Sends what is new here and takes over what is new there.
    func sync(_ id: UUID, onlyIfNeeded: Bool = false) async {
        guard !running.contains(id) else { waiting.insert(id); return }
        running.insert(id)
        defer { running.remove(id) }
        var isDue = !onlyIfNeeded
        repeat {
            waiting.remove(id)
            await run(id, asksAnyway: isDue)
            isDue = true
        } while waiting.contains(id)
    }

    private func changed(_ id: UUID) {
        Task {
            // Several taps in a row travel together.
            try? await Task.sleep(for: quiet)
            await sync(id)
        }
    }

    private func run(_ id: UUID, asksAnyway: Bool) async {
        guard outings.outing(id)?.sharing != nil else { return }
        guard let token = await account.session?.token else { notices[id] = .signedOut; return }
        await savedRoutes.loadIfNeeded()
        do {
            var asks = asksAnyway
            var last: SharedOutingStep?
            while let step = await nextStep(for: id) {
                let isNews = !step.changes.isEmpty || step.me != nil
                // The same step twice means that the server keeps saying no.
                guard isNews || asks, step != last else { break }
                asks = false
                last = step
                take(try await service.sync(id, sending: step, token: token), after: step)
                guard isNews else { break }
            }
            notices[id] = nil
            try await fetchRoutes(for: id, token: token)
        } catch { note(error, for: id) }
    }

    /// Small changes first and together, then each new tour with its route.
    private func nextStep(for id: UUID) async -> SharedOutingStep? {
        guard let outing = outings.outing(id), let sharing = outing.sharing else { return nil }
        let look = ownLook()
        let me = look == sharing.ownLook ? nil : OutingMember(id: outing.ownID, name: sharing.ownName, look: look)
        let known = Set(sharing.confirmed.tours.map(\.id))
        let changes = OutingChange.changes(from: sharing.confirmed, to: outing.contents)
        let plain = changes.filter { $0.tour.map(known.contains) ?? true }
        guard plain.isEmpty, me == nil else { return SharedOutingStep(changes: Array(plain.prefix(100)), me: me) }
        for var tour in outing.tours where !known.contains(tour.id) || sharing.unsentRoutes.contains(tour.id) {
            guard let route = savedRoute(tour.id), let packed = await SharedRouteCodec.pack(route) else { continue }
            let summary = SharedOutingStep.Summary(title: String(route.title.prefix(120)), distanceMeters: Int(route.distanceKilometers * 1_000),
                                                   durationSeconds: Int(route.durationHours * 3_600), ascentMeters: max(0, route.elevationGainMeters))
            packedPaths[tour.id] = route.path
            let own = changes.filter { $0.tour == tour.id }
            tour.votes = []
            return SharedOutingStep(changes: own.isEmpty ? [.putTour(tour)] : own, summaries: [tour.id: summary], routes: [tour.id: packed])
        }
        return SharedOutingStep()
    }

    /// The server's state counts. What changed here since `sent` left comes on top.
    private func take(_ remote: SharedOuting, after step: SharedOutingStep = SharedOutingStep()) {
        var outing = outings.outing(remote.id) ?? Outing(id: remote.id, title: remote.contents.title, ownID: remote.me.id)
        // Answers can overtake each other.
        if let known = outing.sharing, known.revision > remote.revision { return }
        let later = outing.sharing.map { OutingChange.changes(from: $0.confirmed.applying(step.changes), to: outing.contents) } ?? []
        // The same person on another phone, or somebody who was here before without an account.
        if outing.ownID != remote.me.id { outing = Outing(id: remote.id, title: remote.contents.title, ownID: remote.me.id) }
        var sharing = remote.sharing
        sharing.ownRoutes = outing.sharing?.ownRoutes ?? [:]
        sharing.unsentRoutes = outing.sharing?.unsentRoutes.filter { sharing.latestRoutes[$0] != nil } ?? []
        for tour in step.routes.keys {
            sharing.ownRoutes[tour] = sharing.latestRoutes[tour]
            // Adjusted once more while it was on its way: the newer path still has to go.
            if savedRoute(tour)?.path == packedPaths[tour] { sharing.unsentRoutes.remove(tour) } else { sharing.unsentRoutes.insert(tour) }
        }
        outing.contents = remote.contents.applying(later)
        outing.sharing = sharing
        if outings.outing(remote.id)?.contents != outing.contents { outing.updatedAt = .now }
        outings.take(outing)
    }

    /// Tours of friends are saved here as well, so they open, navigate and pack like any other.
    private func fetchRoutes(for id: UUID, token: String) async throws {
        for tour in outings.outing(id)?.tours.map(\.id) ?? [] {
            guard let sharing = outings.outing(id)?.sharing, let latest = sharing.latestRoutes[tour],
                  !sharing.unsentRoutes.contains(tour), !unreadableRoutes.contains(tour) else { continue }
            let isSaved = savedRoute(tour) != nil
            guard !isSaved || sharing.ownRoutes[tour, default: 0] < latest else { continue }
            if let route = await SharedRouteCodec.unpack(try await service.route(tour, in: id, token: token)), route.id == tour {
                if isSaved { await savedRoutes.updateSaved(route) } else { await savedRoutes.save(route) }
            }
            guard savedRoute(tour) != nil, var outing = outings.outing(id) else { unreadableRoutes.insert(tour); continue }
            outing.sharing?.ownRoutes[tour] = latest
            outings.take(outing)
        }
    }

    private func savedRoute(_ id: UUID) -> TrailRoute? { savedRoutes.snapshots.first { $0.id == id }?.route }

    /// The outing goes on without the others. Everything in it stays here.
    private func end(_ id: UUID) {
        guard var outing = outings.outing(id) else { return }
        outing.sharing = nil
        outings.take(outing)
        notices[id] = .ended
    }

    private func note(_ error: Error, for id: UUID) {
        switch error as? SharedOutingError {
        case .signedOut: notices[id] = .signedOut
        case .gone: end(id)
        case .offline: notices[id] = .offline
        case _ where error is CancellationError: break
        default: notices[id] = .notSaved
        }
    }

    func dismissNotice(for id: UUID) { notices[id] = nil }

    // MARK: Together

    /// Puts an outing on the server and returns the link for friends.
    func share(_ id: UUID, as name: String) async throws -> URL {
        let name = Outing.clean(name, limit: OutingMember.nameLimit)
        let token = try await token()
        guard let outing = outings.outing(id), !name.isEmpty else { throw SharedOutingError.gone }
        defaults.set(name, forKey: Self.nameKey)
        if outing.sharing == nil {
            running.insert(id)
            defer { running.remove(id) }
            let remote = try await service.create(outing, me: OutingMember(id: outing.ownID, name: name, look: ownLook()), token: token)
            guard remote.me.id == outing.ownID, var current = outings.outing(id) else { throw SharedOutingError.unavailable }
            // Tours, guests and things are now simply changes that still have to be sent.
            current.sharing = remote.sharing
            outings.take(current)
        }
        await sync(id)
        return try await link(for: id)
    }

    func link(for id: UUID, _ action: SharedOutingLinkAction = .current) async throws -> URL {
        guard let link = try await changeLink(for: id, action), let url = OutingLink.url(link) else { throw SharedOutingError.linkEnded }
        return url
    }

    func endLink(for id: UUID) async throws { _ = try await changeLink(for: id, .off) }

    private func changeLink(for id: UUID, _ action: SharedOutingLinkAction) async throws -> String? {
        let link = try await service.invitation(id, action: action, token: try await token())
        if var outing = outings.outing(id), outing.sharing != nil, outing.sharing?.isInviting != (link != nil) {
            outing.sharing?.isInviting = link != nil
            outings.take(outing)
        }
        return link
    }

    /// A member goes; the tours stay saved on this phone.
    func leave(_ id: UUID) async throws {
        do { try await service.leave(id, token: try await token()) } catch SharedOutingError.gone {}
        notices[id] = nil
        outings.delete(id)
    }

    /// The owner ends it for everybody. Everybody keeps a copy.
    func stop(_ id: UUID) async throws {
        do { try await service.delete(id, token: try await token()) } catch SharedOutingError.gone {}
        end(id)
        notices[id] = nil
    }

    // MARK: Invitations

    /// True when the link leads to an outing.
    func open(_ url: URL) -> Bool {
        guard let token = OutingLink.token(in: url) else { return false }
        followed = FollowedLink(token: token)
        return true
    }

    func invited(_ link: String) async throws -> InvitedOuting {
        guard let token = await account.session?.token else { return try await service.invited(link, token: nil) }
        do { return try await service.invited(link, token: token) }
        catch SharedOutingError.signedOut { return try await service.invited(link, token: nil) }
    }

    func join(_ link: String, name: String, as guest: UUID?) async throws -> UUID {
        let name = Outing.clean(name, limit: OutingMember.nameLimit)
        let token = try await token()
        let remote = try await service.join(link, name: name, look: ownLook(), as: guest, token: token)
        defaults.set(name, forKey: Self.nameKey)
        outings.loadIfNeeded()
        take(remote)
        notices[remote.id] = nil
        Task { await sync(remote.id) }
        return remote.id
    }

    private func token() async throws -> String {
        guard let token = await account.session?.token else { throw SharedOutingError.signedOut }
        return token
    }
}
