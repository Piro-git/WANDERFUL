import SwiftUI

/// The way as a list: everything the map does by dragging, without dragging a map.
struct RouteStopListView: View {
    let model: RouteEditorModel
    let photos: [String: UIImage]

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dismiss) private var dismiss

    private var words: RouteEditorWords { RouteEditorWords(language: languageController.language) }
    private func text(_ english: String, _ german: String) -> String { words.text(english, german) }

    var body: some View {
        let points = model.points
        NavigationStack {
            List {
                Section {
                    if let start = points.first { row(start) }
                    ForEach(model.wayPoints) { point in
                        row(point)
                            .deleteDisabled(model.isWorking || point.kind == .night)
                            .moveDisabled(model.isWorking || point.kind == .night)
                            .accessibilityIdentifier("editor.list.\(point.id)")
                    }
                    .onDelete { offsets in
                        guard let index = offsets.first, model.wayPoints.indices.contains(index) else { return }
                        model.remove(model.wayPoints[index].id)
                    }
                    .onMove { from, to in
                        guard let index = from.first else { return }
                        model.reorder(from: index, to: to > index ? to - 1 : to)
                    }
                    if let end = points.last { row(end) }
                } footer: {
                    footer
                }
                if !offers.isEmpty {
                    Section(text("Close to your way", "Nah an deinem Weg")) {
                        ForEach(offers) { place in offer(place) }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(theme.meadowPage)
            .navigationTitle(text("Your way", "Dein Weg"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("Done", "Fertig")) { dismiss() }.accessibilityIdentifier("editor.list.done")
                }
            }
        }
        .roomyDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("editor.list")
    }

    private var offers: [DynamicResearchStop] {
        let taken = Set(model.points.map(\.id))
        return model.route.nearbyHighlights.filter { !taken.contains($0.id) }
    }

    @ViewBuilder private var footer: some View {
        if model.isWorking {
            HStack(spacing: 8) { ProgressView(); Text(words.searching.title) }.font(.subheadline)
        } else if let remark = model.remark {
            Text(words.speech(remark, before: model.previous, after: model.step).all).font(.subheadline.weight(.medium)).foregroundStyle(remark.isGood ? theme.meadowText : theme.changeText)
        } else if !model.stages.isEmpty {
            Text(text("A moon stands where a day ends. Tap it on the map to choose another place.", "Ein Mond steht dort, wo ein Tag endet. Tipp ihn auf der Karte an, um einen anderen Ort zu wählen."))
        } else if model.innerPoints.isEmpty {
            Text(text("No stops yet. Hold the map to set a point.", "Noch keine Stopps. Halte die Karte gedrückt, um einen Punkt zu setzen."))
        }
    }

    private func row(_ point: RouteEditPoint) -> some View {
        HStack(spacing: 12) {
            Group {
                switch point.kind {
                case .start: BuddyMapMarker(size: 38)
                case .end: StopMapMarker(category: WaypointKind.finish.rawValue, size: 32)
                case .stop: StopMapMarker(category: point.category ?? "", photo: photos[point.id], size: 32)
                case .via: OwnPointMarker(tint: theme.selection)
                case .night: NightMapMarker(size: 32)
                }
            }
            .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(words.pointName(point)).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
                Text(detail(point)).font(.subheadline).foregroundStyle(theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(_ point: RouteEditPoint) -> String {
        switch point.kind {
        case .start: text("Start", "Start")
        case .end: text("Finish", "Ziel")
        case .stop, .via: words.position(RouteGeometry.kilometers(to: point.lineIndex, on: model.route.path))
        case .night: text("End of day \(point.endsDay ?? 1)", "Ende von Tag \(point.endsDay ?? 1)") + ", "
            + words.position(RouteGeometry.kilometers(to: point.lineIndex, on: model.route.path))
        }
    }

    private func offer(_ place: DynamicResearchStop) -> some View {
        let nearest = RouteDetailInsights.nearestPoint(to: place.coordinate, on: model.route.path)
        return Button { model.add(place) } label: {
            HStack(spacing: 12) {
                StopMapMarker(category: place.category, size: 32).frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text(place.name).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
                    if let nearest { Text(words.beside(nearest.offsetMeters) + ", " + words.position(nearest.kilometers)).font(.subheadline).foregroundStyle(theme.inkSecondary) }
                }
                Spacer(minLength: 0)
                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(theme.selection)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(model.isWorking)
        .accessibilityHint(text("Leads the way there.", "Führt den Weg dorthin."))
        .accessibilityIdentifier("editor.list.offer.\(place.id)")
    }
}
