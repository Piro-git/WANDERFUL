import Foundation
import Observation

/// The packing list of one tour or outing while it is on screen. Every change is saved at once.
@Observable
final class PackingList {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    enum Failure: Equatable { case unreadable, notSaved }
    enum Extras: Equatable { case idle, loading, added(Int), failed }

    private(set) var input: PreparationInput
    private(set) var state: PreparationState
    private(set) var isLoaded = false
    private(set) var failure: Failure?
    /// What the traveller added on earlier trips.
    private(set) var recent: [String] = []
    /// Packed since the screen opened: these stay in place, so a mistaken tap is easy to undo.
    private(set) var packedNow: Set<String> = []
    private(set) var extras: Extras = .idle

    private let store: PreparationStore
    private let suggest: (PreparationInput, PreparationStay) async throws -> PreparationEnrichment
    private var request: Task<Void, Never>?

    init(input: PreparationInput, store: PreparationStore = PreparationStore(),
         suggest: @escaping (PreparationInput, PreparationStay) async throws -> PreparationEnrichment = { try await PreparationPersonalizationClient().suggestions(input: $0, stay: $1) }) {
        self.input = input
        self.store = store
        self.suggest = suggest
        state = PreparationState(routeID: input.routeID)
    }

    func load(_ input: PreparationInput) {
        guard !isLoaded || input != self.input else { return }
        if input.routeID != self.input.routeID { packedNow = [] }
        self.input = input
        do {
            state = try store.load(input)
            failure = nil
        } catch {
            // Nothing may be written over a list that could not be read.
            state = PreparationState(routeID: input.routeID)
            failure = .unreadable
        }
        recent = store.recentAdditions()
        isLoaded = true
    }

    // MARK: Reading

    var isBlocked: Bool { !isLoaded || failure == .unreadable }
    var items: [PreparationItem] { state.items(for: input) }
    var active: [PreparationItem] { items.filter { state.status($0.id) != .excluded } }
    var excluded: [PreparationItem] { items.filter { state.status($0.id) == .excluded } }
    var progress: (packed: Int, total: Int) { state.progress(items: items) }
    var isComplete: Bool { !isBlocked && progress.total > 0 && progress.packed == progress.total }
    var checks: [DepartureCheck] { DepartureCheck.allCases.filter { $0.applies(stay: state.stay) } }
    var recentSuggestions: [String] {
        let present = Set(state.customItems.map { $0.label.lowercased() })
        return recent.filter { !present.contains($0.lowercased()) }
    }

    func isPacked(_ id: String) -> Bool { state.status(id) == .packed }
    /// Packed on an earlier visit.
    func isStowed(_ id: String) -> Bool { isPacked(id) && !packedNow.contains(id) }

    // MARK: Changing

    func toggle(_ id: String) {
        guard !isBlocked else { return }
        let packs = !isPacked(id)
        state.statuses[id] = packs ? .packed : .unpacked
        if packs { packedNow.insert(id) } else { packedNow.remove(id) }
        save()
    }

    func exclude(_ id: String) {
        guard !isBlocked else { return }
        state.statuses[id] = .excluded
        packedNow.remove(id)
        save()
    }

    func restore(_ id: String) {
        guard !isBlocked else { return }
        state.statuses[id] = .unpacked
        save()
    }

    func setStay(_ stay: PreparationStay) {
        guard !isBlocked, stay != state.stay else { return }
        cancelExtras()
        state.stay = stay
        state = PreparationCatalogue.reconcile(state, input: input)
        // The change is what brings the new things in, so there is nothing to announce.
        state.revisionNotice = false
        save()
    }

    func setWater(_ litres: Double) {
        guard !isBlocked else { return }
        state.waterLitres = min(max(litres, 0.5), 10)
        save()
    }

    func acknowledgeRevision() {
        guard !isBlocked else { return }
        state.revisionNotice = false
        save()
    }

    func add(_ label: String) {
        guard !isBlocked else { return }
        let count = state.customItems.count
        state.add(label)
        guard state.customItems.count > count, save() else { return }
        remember(label)
    }

    func rename(_ id: String, to label: String) {
        let label = String(label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        guard !isBlocked, !label.isEmpty, let index = state.customItems.firstIndex(where: { $0.id == id }), state.customItems[index].label != label else { return }
        let old = state.customItems[index].label
        state.customItems[index].label = label
        guard save() else { return }
        remember(label, replacing: old)
    }

    func delete(_ id: String) {
        guard !isBlocked else { return }
        state.customItems.removeAll { $0.id == id }
        state.statuses.removeValue(forKey: id)
        packedNow.remove(id)
        save()
    }

    private func remember(_ label: String, replacing old: String? = nil) {
        store.remember(label, replacing: old)
        recent = store.recentAdditions()
    }

    @discardableResult
    private func save() -> Bool {
        do { try store.save(state); failure = nil; return true } catch { failure = .notSaved; return false }
    }

    // MARK: Extras from the AI

    /// Asks once. The answer only picks from reviewed options and needs the traveller's permission.
    func requestExtras(isAllowed: @escaping () -> Bool = { OnlinePlanningConsent.isGranted() }) {
        guard !isBlocked, request == nil, isAllowed() else { return }
        let input = input, stay = state.stay
        extras = .loading
        request = Task {
            let result = await Result { try await suggest(input, stay) }
            guard !Task.isCancelled else { return }
            request = nil
            guard isAllowed(), stay == state.stay, input == self.input else { extras = .idle; return }
            switch result {
            case let .success(enrichment):
                state.enrichment = enrichment
                state = PreparationCatalogue.reconcile(state, input: input)
                state.revisionNotice = false
                extras = .added(enrichment.items.count)
                save()
            case .failure: extras = .failed
            }
        }
    }

    func cancelExtras() {
        request?.cancel()
        request = nil
        extras = .idle
    }
}

private extension Result where Failure == any Error {
    init(_ body: () async throws -> Success) async {
        do { self = .success(try await body()) } catch { self = .failure(error) }
    }
}
