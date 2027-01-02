import Foundation
import Observation

/// Changing a finished route: one change at a time, every state can be brought back.
@Observable
final class RouteEditorModel {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    struct Step: Sendable {
        let route: TrailRoute
        let points: [RouteEditPoint]
        /// Where it runs somewhere else than the route the change began with, and what it replaced there.
        var changed: [Part] = []
        var replaced: [Part] = []
        /// The days of a longer hike, and where each could end instead.
        let stages: [HikingStage]
        let dayMoves: [Int: DayMoves]

        init(route: TrailRoute, points: [RouteEditPoint], changed: [Part] = [], replaced: [Part] = []) {
            self.route = route
            self.points = points
            self.changed = changed
            self.replaced = replaced
            stages = HikingStage.of(route)
            dayMoves = route.dayMoves
        }
    }

    struct Part: Identifiable, Sendable {
        let id = UUID()
        let points: [GeoPoint]
    }

    /// What came out of a change.
    struct Remark: Identifiable, Equatable {
        enum Kind: Equatable {
            case done(RouteEditCommand?, lost: [String], gained: [String])
            case refused(RouteEditKept, RouteEditCommand?)
            case failed(OutdoorAdventurePlanningClientFailure)
            case offline
        }
        let id = UUID()
        let kind: Kind
        /// The second half of a sentence that could not be done.
        var left: RouteEditLeftover?

        var isGood: Bool { if case .done = kind { true } else { false } }
    }

    private(set) var steps: [Step]
    private(set) var index = 0
    private(set) var isWorking = false
    private(set) var remark: Remark?
    /// The points as they were put, while the way to them is being looked for.
    private(set) var pending: RouteEditDraft?
    /// Set when a change waits for the permission to plan online.
    var needsPermission = false

    private let client: (any RouteEditServing)?
    private let isAllowed: @Sendable () -> Bool
    private var waiting: RouteEditChange?
    private var task: Task<Void, Never>?
    private(set) var language: AppLanguage

    init(route: TrailRoute, client: (any RouteEditServing)?, language: AppLanguage,
         isAllowed: @escaping @Sendable () -> Bool = { OnlinePlanningConsent.isGranted() }) {
        steps = [Step(route: route, points: RouteEditDraft.points(of: route))]
        self.client = client
        self.language = language
        self.isAllowed = isAllowed
    }

    var step: Step { steps[index] }
    var original: TrailRoute { steps[0].route }
    var route: TrailRoute { steps[index].route }
    var points: [RouteEditPoint] { pending?.points ?? steps[index].points }
    var hasChanges: Bool { index > 0 }
    var canUndo: Bool { index > 0 && !isWorking }
    var canRedo: Bool { index < steps.count - 1 && !isWorking }
    var isLoop: Bool { RouteEditing.isLoop(original) }
    var stages: [HikingStage] { steps[index].stages }
    /// The route before the latest change.
    var previous: Step { steps[max(0, index - 1)] }
    /// Everything between the two ends, in walking order.
    var wayPoints: [RouteEditPoint] { Array(points.dropFirst().dropLast()) }
    /// The same without the nights.
    var innerPoints: [RouteEditPoint] { points.filter { $0.kind == .stop || $0.kind == .via } }

    // MARK: Changes

    func command(_ command: RouteEditCommand) { run(.command(command)) }

    func say(_ words: String) {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        run(.words(words))
    }

    func move(_ id: String, to coordinate: DynamicResearchCoordinate) {
        let points = steps[index].points
        guard let draft = RouteEditDraft.moving(id, to: coordinate, in: points, isLoop: isLoop, path: route.path) else {
            if points.contains(where: { $0.id == id && $0.kind == .night }) { refuse(.dayOrder) }
            return
        }
        run(.points(draft))
    }

    /// One day ends at another place on the way. The line stays, so nothing has to be asked.
    func endDay(_ day: Int, at choice: DayEndChoice) {
        guard !isWorking, !choice.isCurrent else { return }
        let present = steps[index], route = present.route.endingDay(day, at: choice)
        steps = Array(steps.prefix(index + 1)) + [Step(route: route, points: RouteEditDraft.placingNights(of: route, among: present.points),
                                                      changed: present.changed, replaced: present.replaced)]
        index = steps.count - 1
        remark = Remark(kind: .done(nil, lost: [], gained: []))
    }

    /// The next place at which the day gets shorter or longer.
    func makeDay(_ day: Int, longer: Bool) {
        guard let moves = step.dayMoves[day], let choice = longer ? moves.longer : moves.shorter else { return }
        endDay(moves.night, at: choice)
    }

    /// Asks for the same way once more, this time with the villages and lodgings at its day ends.
    func lookForPlacesToStay() { run(.points(RouteEditDraft(points: steps[index].points))) }

    /// A new point of one's own. `grabbed` is the place on the line it was pulled from.
    func add(at coordinate: DynamicResearchCoordinate, grabbed: DynamicResearchCoordinate? = nil) {
        guard innerPoints.count(where: { $0.kind == .via }) < RouteEditing.maximumOwnPoints, points.count < RouteEditing.maximumPoints else { return refuse(.tooManyPoints) }
        let position = RouteEditDraft.index(of: grabbed ?? coordinate, on: route.path)
        guard let draft = RouteEditDraft.adding(.own(at: coordinate, lineIndex: position), to: steps[index].points) else { return }
        run(.points(draft))
    }

    /// A place beside the way becomes a stop.
    func add(_ place: DynamicResearchStop) {
        guard innerPoints.count(where: { $0.kind == .stop }) < RouteEditing.maximumStops, points.count < RouteEditing.maximumPoints else { return refuse(.tooManyPoints) }
        let position = RouteEditDraft.index(of: place.routeCoordinate, on: route.path)
        let point = RouteEditPoint(id: place.id, kind: .stop, coordinate: place.coordinate, lineIndex: position, name: place.name, category: place.category)
        guard let draft = RouteEditDraft.adding(point, to: steps[index].points) else { return refuse(.alreadyThere) }
        run(.points(draft))
    }

    func remove(_ id: String) {
        guard let draft = RouteEditDraft.removing(id, from: steps[index].points) else { return }
        run(.points(draft))
    }

    /// Positions count only the points between both ends.
    func reorder(from: Int, to: Int) {
        guard let draft = RouteEditDraft.reordering(from: from + 1, to: to + 1, in: steps[index].points, path: route.path) else { return }
        run(.points(draft))
    }

    func undo() { guard canUndo else { return }; index -= 1; remark = nil }
    func redo() { guard canRedo else { return }; index += 1; remark = nil }

    /// Stops the search. The present route stays.
    func cancel() {
        task?.cancel()
        task = nil
        waiting = nil
        pending = nil
        isWorking = false
    }

    func continueAfterPermission() {
        needsPermission = false
        guard let change = waiting, isAllowed() else { return declinePermission() }
        waiting = nil
        run(change)
    }

    /// The permission sheet was closed without an answer.
    func declinePermissionIfWaiting() { if waiting != nil { declinePermission() } }

    func declinePermission() {
        needsPermission = false
        waiting = nil
        pending = nil
    }

    // MARK: Asking

    private func refuse(_ refusal: RouteEditRefusal) {
        remark = Remark(kind: .refused(RouteEditKept(refusal: refusal), nil))
    }

    private func run(_ change: RouteEditChange) {
        guard !isWorking else { return }
        remark = nil
        if case let .points(draft) = change { pending = draft }
        guard isAllowed() else {
            waiting = change
            needsPermission = true
            return
        }
        guard let client else {
            pending = nil
            remark = Remark(kind: .failed(.unavailable))
            return
        }
        isWorking = true
        let present = steps[index], language = language
        task = Task { [weak self] in
            let outcome: Result<RouteEditResult, Error>
            do { outcome = .success(try await client.edit(present.route, points: present.points, change: change, language: language)) }
            catch { outcome = .failure(error) }
            guard let self, !Task.isCancelled else { return }
            finish(outcome, change: change, before: present)
        }
    }

    private func finish(_ outcome: Result<RouteEditResult, Error>, change: RouteEditChange, before: Step) {
        task = nil
        isWorking = false
        pending = nil
        switch outcome {
        case let .success(result):
            steps = Array(steps.prefix(index + 1)) + [Step(route: result.route, points: result.points,
                changed: RouteGeometry.parts(of: result.route.path, awayFrom: original.path).map { Part(points: $0) },
                replaced: RouteGeometry.parts(of: original.path, awayFrom: result.route.path).map { Part(points: $0) })]
            index = steps.count - 1
            let old = before.route.dynamicResearchStops, new = result.route.dynamicResearchStops
            let command: RouteEditCommand? = if case let .command(command) = change { command } else { nil }
            remark = Remark(kind: .done(command, lost: old.filter { stop in !new.contains { $0.id == stop.id } }.map(\.name),
                                        gained: new.filter { stop in !old.contains { $0.id == stop.id } }.map(\.name)), left: result.left)
        case let .failure(error as RouteEditKept):
            let command: RouteEditCommand? = if case let .command(command) = change { command } else { nil }
            remark = Remark(kind: .refused(error, command))
        case let .failure(error as OutdoorAdventurePlanningClientFailure):
            remark = Remark(kind: .failed(error))
        case .failure(is CancellationError):
            break
        case .failure(is URLError):
            remark = Remark(kind: .offline)
        case .failure:
            remark = Remark(kind: .failed(.unavailable))
        }
    }
}
