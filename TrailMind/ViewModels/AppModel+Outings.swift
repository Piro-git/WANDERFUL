import Foundation

/// Where saved routes and outings meet. The route itself stays with the saved routes;
/// an outing only remembers which one goes on which day.
extension AppModel {
    func savedRoute(_ id: UUID) -> TrailRoute? { savedRoutes.snapshots.first { $0.id == id }?.route }

    func hasSavedTours(outside outing: Outing) -> Bool {
        savedRoutes.snapshots.contains { snapshot in !outing.tours.contains { $0.id == snapshot.id } }
    }

    /// Saves the route when needed and puts it on a day of the outing.
    func put(_ route: TrailRoute, into outing: UUID, day: Int) async -> Bool {
        outings.loadIfNeeded()
        if !savedRoutes.isSaved(route) { await savedRoutes.save(route) }
        guard savedRoutes.isSaved(route), outings.outing(outing) != nil else { return false }
        outings.add(route, to: outing, day: day)
        return outings.outing(with: route.id)?.id == outing
    }

    /// Writes a changed tour where it is already saved, and passes it on to friends.
    func updateSavedTour(_ route: TrailRoute) async {
        guard savedRoutes.isSaved(route) else { return }
        await savedRoutes.updateSaved(route)
        sharedOutings?.routeAdjusted(route.id)
    }

    /// Saves a tour that was taken. Taken again after a change, it replaces the saved one, whose date stays.
    func keep(_ route: TrailRoute, start: Date?) async {
        await savedRoutes.loadIfNeeded()
        let saved = savedRoute(route.id)
        guard saved?.path != route.path || saved?.stagesID != route.stagesID else { return }
        var route = route
        route.plannedStartAt = saved?.plannedStartAt ?? route.plannedStartAt ?? start
        if saved == nil { await savedRoutes.save(route) } else { await updateSavedTour(route) }
    }

    /// A route that is no longer saved leaves its outing as well.
    func removeSaved(_ id: UUID) async {
        await savedRoutes.remove(routeID: id)
        if savedRoute(id) == nil { takeOut(id) }
    }

    /// In a shared outing the tour belongs to everybody. It stays there, and the route comes back with the next look.
    private func takeOut(_ route: UUID) {
        if outings.outing(with: route)?.sharing == nil { outings.remove(route: route) }
    }

    func toggleSaved(_ route: TrailRoute) async {
        let wasSaved = savedRoutes.isSaved(route)
        await savedRoutes.toggle(route)
        if wasSaved, !savedRoutes.isSaved(route) { takeOut(route.id) }
    }

    func removeAllSaved() async {
        let ids = savedRoutes.snapshots.map(\.id)
        await savedRoutes.removeAll()
        guard savedRoutes.snapshots.isEmpty else { return }
        ids.forEach(takeOut)
    }

    // MARK: Packing

    /// The packing list of a route: its own, or the shared one of the outing it belongs to.
    func packingInput(for route: TrailRoute) -> PreparationInput {
        guard let outing = outings.outing(with: route.id) else { return route.preparationInput }
        return packingInput(for: outing) ?? route.preparationInput
    }

    /// One list for all tours of an outing, made for the longest one. Nil without a tour.
    func packingInput(for outing: Outing) -> PreparationInput? {
        let tours = packedTours(of: outing).map(\.preparationInput)
        guard let first = tours.first else { return nil }
        let main = tours.first { $0.isHiking } ?? first
        return PreparationInput(routeID: outing.id, isHiking: main.isHiking,
                                distanceKM: tours.map(\.distanceKM).max() ?? 0, durationHours: tours.map(\.durationHours).max() ?? 0,
                                activity: main.activity, ascentMeters: tours.map(\.ascentMeters).max() ?? 0)
    }

    /// The settled tours, or every suggestion while nothing is settled.
    func packedTours(of outing: Outing) -> [TrailRoute] {
        let settled = outing.tours.filter { $0.isFixed || !outing.isTogether }
        return (settled.isEmpty ? outing.tours : settled).compactMap { savedRoute($0.id) }
    }
}

extension TrailRoute {
    var preparationInput: PreparationInput {
        .init(routeID: id, isHiking: activity == .hiking, distanceKM: distanceKilometers, durationHours: durationHours,
              activity: preparationActivity, ascentMeters: Double(elevationGainMeters))
    }

    private var preparationActivity: PreparationActivity {
        switch activity {
        case .hiking: .hiking
        case .trailRunning: .trailRunning
        case .biking: .biking
        }
    }
}

extension PreparationState {
    func items(for input: PreparationInput) -> [PreparationItem] {
        PreparationCatalogue.items(for: input, stay: stay) + (enrichment?.items ?? []) + customItems
    }
}

extension PreparationStore {
    /// How much of a list is in the pack. Nil when it cannot be read.
    func progress(for input: PreparationInput) -> (packed: Int, total: Int)? {
        guard let state = try? load(input) else { return nil }
        return state.progress(items: state.items(for: input))
    }
}
