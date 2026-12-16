import SwiftUI

/// Route adapter stays outside the planning models and engine.
private extension TrailRoute {
    var preparationInput: PreparationInput {
        .init(routeID: id, isHiking: activity == .hiking, distanceKM: distanceKilometers, durationHours: durationHours,
              activity: preparationActivity, ascentMeters: Double(elevationGainMeters))
    }
    var preparationActivity: PreparationActivity {
        switch activity {
        case .hiking: .hiking
        case .trailRunning: .trailRunning
        case .biking: .biking
        }
    }
    func preparationItems(_ state: PreparationState) -> [PreparationItem] {
        PreparationCatalogue.items(for: preparationInput, stay: state.stay) + (state.enrichment?.items ?? []) + state.customItems
    }
}

/// The route detail's packing tile: sage green that deepens as items get packed,
/// with a check once everything is in the bag. Opens the packing sheet.
struct HikePreparationTile: View {
    let route: TrailRoute
    let title: String
    var wide = false
    var context: PreparationRouteContext? = nil
    @State private var selected: TrailRoute?
    @State private var progress: (packed: Int, total: Int)?
    @State private var loadFailed = false

    private var fraction: Double {
        guard let progress, progress.total > 0 else { return 0 }
        return min(1, Double(progress.packed) / Double(progress.total))
    }
    private var isComplete: Bool { (progress?.total ?? 0) > 0 && fraction >= 1 }

    var body: some View {
        Button { selected = route } label: {
            Group {
                if wide {
                    HStack(spacing: 14) {
                        backpack
                        VStack(alignment: .leading, spacing: 6) { labels; bar }
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).accessibilityHidden(true)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top) {
                            Text(title.uppercased()).font(.caption2.weight(.heavy)).tracking(0.6)
                            Spacer(minLength: 4)
                            backpack
                        }
                        Spacer(minLength: 2)
                        status
                        bar
                    }
                }
            }
            .foregroundStyle(isComplete ? .white : WanderfulSticker.ink)
            .frame(maxWidth: .infinity, minHeight: wide ? nil : 112, alignment: .topLeading)
            .padding(13)
            .wanderfulSticker(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sheet(item: $selected, onDismiss: refresh) { selectedRoute in
            HikePreparationView(route: selectedRoute, context: context)
        }
        .task(id: route) { refresh() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route.preparation")
    }

    /// Sage at the start, forest green when everything is packed.
    private var colors: [Color] {
        let start = (r: 0.89, g: 0.96, b: 0.92), end = (r: 0.18, g: 0.43, b: 0.30)
        let t = isComplete ? 1 : fraction * 0.45
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        let top = Color(red: mix(start.r, end.r), green: mix(start.g, end.g), blue: mix(start.b, end.b))
        let bottom = Color(red: mix(0.75, end.r - 0.04), green: mix(0.89, end.g - 0.06), blue: mix(0.80, end.b - 0.04))
        return [top, bottom]
    }

    private var backpack: some View {
        Image(systemName: isComplete ? "checkmark.circle.fill" : "backpack.fill")
            .font(.title2.weight(.semibold))
            .foregroundStyle(isComplete ? .white : WanderfulSticker.forest)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var labels: some View {
        Text(title.uppercased()).font(.caption2.weight(.heavy)).tracking(0.6)
        status
    }

    @ViewBuilder private var status: some View {
        Group {
            if loadFailed { Text("Open to review your saved list.") }
            else if let progress, progress.total > 0 { Text("\(progress.packed) of \(progress.total) packed") }
            else { Text("Your list & departure checks") }
        }
        .font(.system(.subheadline, design: .rounded, weight: .heavy))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var bar: some View {
        Capsule()
            .fill(WanderfulSticker.ink.opacity(0.14))
            .frame(height: 8)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(isComplete ? WanderfulSticker.sun : WanderfulSticker.forest)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }

    private func refresh() {
        guard let state = try? PreparationStore().load(route.preparationInput) else {
            loadFailed = true
            return
        }
        loadFailed = false
        progress = state.progress(items: route.preparationItems(state))
    }
}

/// The packing sheet. Route-specific items come first, the rest is sorted by where
/// it goes, and departure checks are kept apart from equipment.
struct HikePreparationView: View {
    let route: TrailRoute
    var context: PreparationRouteContext? = nil
    private let offersOnlineSuggestions: Bool
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var state: PreparationState
    @State private var loaded = false
    @AppStorage(OnlinePlanningConsent.storageKey) private var consentVersion = 0
    @State private var showsPackingPermission = false
    @State private var enrichmentTask: Task<Void, Never>?
    @State private var enrichmentMessage: String?
    @State private var blocked = false
    @State private var error: String?
    @State private var editor: PreparationItem?
    @State private var draft = ""
    @State private var filter: PackingFilter = .open
    /// Ticked in this visit: stays in place so a mistaken tap is easy to undo.
    @State private var packedThisVisit: Set<String> = []
    @State private var expandedID: String?
    @State private var recentAdditions: [String] = []
    private let store = PreparationStore()

    init(route: TrailRoute, context: PreparationRouteContext? = nil,
         offersOnlineSuggestions: Bool = TrailMindBackendConfiguration.researchGuidedPlanningEnabled()) {
        self.route = route
        self.context = context
        self.offersOnlineSuggestions = offersOnlineSuggestions
        _state = State(initialValue: PreparationState(routeID: route.id))
    }

    private var copy: RouteLocalizedCopy { RouteLocalizedCopy(route: route, language: languageController.language) }
    private var input: PreparationInput { route.preparationInput }
    private var items: [PreparationItem] { route.preparationItems(state) }
    private var activeItems: [PreparationItem] { items.filter { state.status($0.id) != .excluded } }
    private var progress: (packed: Int, total: Int) { state.progress(items: items) }
    private var isComplete: Bool { progress.total > 0 && progress.packed == progress.total }
    private var waterLitres: Double {
        state.waterLitres ?? PreparationHighlight.estimatedWaterLitres(
            durationHours: route.durationHours, ascentMeters: Double(route.elevationGainMeters),
            maximumC: context?.weather?.maximumC)
    }
    private var highlights: [PreparationHighlight] {
        PreparationHighlight.highlights(context: context, input: input,
                                        available: Set(activeItems.map(\.id)), waterLitres: waterLitres)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if let error { banner(error) }
                    if context != nil && context?.plannedStart == nil { startTimeHint }
                    if route.activity == .hiking { tripStyle }
                    if state.revisionNotice { revisionNotice }
                    if filter != .packed && !highlights.isEmpty { highlightSection }
                    if progress.total > 0 { filterControl }
                    itemSections
                    additions
                    if offersOnlineSuggestions && route.activity == .hiking && route.isVerifiedRoutedResult { personalization }
                    departureChecks
                    aboutThisList
                }
                .padding(.horizontal, TrailSpacing.page)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .disabled(!loaded || blocked)
                .tint(WanderfulSticker.forest)
            }
            .background(LinearGradient(colors: [theme.valleyTop, theme.valleyBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { if isComplete { doneButton } }
            .navigationTitle(copy.text("Pack & prepare", "Packen & vorbereiten"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(theme.valleyTop, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Text(copy.text("Done", "Fertig")).fontWeight(.semibold).foregroundStyle(WanderfulSticker.ink)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(WanderfulSticker.sun)
                }
            }
            .task {
                do { state = try store.load(input) }
                catch { blocked = true; self.error = copy.text("Your saved list could not be read. It has been kept unchanged. Close and try again after updating the app.", "Deine gespeicherte Liste konnte nicht gelesen werden. Sie bleibt unverändert. Schließe sie und versuche es nach einem App-Update erneut.") }
                recentAdditions = store.recentAdditions()
                loaded = true
            }
            .sheet(isPresented: $showsPackingPermission) {
                OnlinePlanningPermissionSheet(purpose: .packing, onAllow: requestPackingSuggestions)
            }
            .onChange(of: consentVersion) { _, version in
                if !OnlinePlanningConsent.isGranted(storedVersion: version) { cancelPackingSuggestions() }
            }
            .onDisappear(perform: cancelPackingSuggestions)
            .alert(editor?.id == "new" ? copy.text("Add an item", "Etwas hinzufügen") : copy.text("Edit item", "Eintrag bearbeiten"),
                   isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } })) {
                TextField(copy.text("Item name", "Name"), text: $draft)
                Button(copy.text("Save", "Sichern")) { saveItem() }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let editor, editor.id != "new" {
                    Button(copy.text("Delete", "Löschen"), role: .destructive) {
                        state.customItems.removeAll { $0.id == editor.id }; state.statuses.removeValue(forKey: editor.id); persist(); self.editor = nil
                    }
                }
                Button(copy.text("Cancel", "Abbrechen"), role: .cancel) { editor = nil }
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 12) {
            if isComplete {
                VStack(spacing: 6) {
                    WanderfulMascot().frame(width: 64, height: 76)
                    Text(copy.text("Everything's packed!", "Alles im Rucksack!"))
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                    Text(copy.text("\(progress.packed) of \(progress.total) packed", "\(progress.packed) von \(progress.total) eingepackt"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(WanderfulSticker.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(16)
                .wanderfulSticker(WanderfulSticker.cream)
            } else {
                let stacked = dynamicTypeSize.isAccessibilitySize
                let headerLayout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
                headerLayout {
                    WanderfulMascot().frame(width: 52, height: 62)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(route.title)
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                            .fixedSize(horizontal: false, vertical: true)
                        WrappingChipLayout(spacing: 10) {
                            if let start = context?.plannedStart { fact(.calendar, startLabel(start)) }
                            fact(WanderfulIcon(activity: route.activity), copy.distance)
                            fact(.clock, copy.duration)
                            fact(.ascent, copy.climb)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .wanderfulSticker(WanderfulSticker.cream)
                // Stickers keep their light palette in dark mode, so the icons must too.
                .environment(\.colorScheme, .light)
                if progress.total > 0 { progressCard }
            }
        }
        .foregroundStyle(WanderfulSticker.ink)
    }

    private func fact(_ icon: WanderfulIcon, _ text: String) -> some View {
        HStack(spacing: 4) {
            WanderfulIconImage(icon, size: 16, relativeTo: .caption)
            Text(text).font(.caption.weight(.heavy)).foregroundStyle(WanderfulSticker.inkSecondary)
        }
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            let progressLayout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())
            progressLayout {
                Text(copy.text("\(progress.packed) of \(progress.total) packed", "\(progress.packed) von \(progress.total) eingepackt"))
                    .fixedSize(horizontal: false, vertical: true)
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                Text(copy.text("\(progress.total - progress.packed) to go", "noch \(progress.total - progress.packed)"))
                    .foregroundStyle(WanderfulSticker.forest)
            }
            .font(.system(.subheadline, design: .rounded, weight: .heavy))
            .monospacedDigit()
            Capsule()
                .fill(.white)
                .frame(height: 12)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule().fill(WanderfulSticker.leaf)
                            .frame(width: proxy.size.width * Double(progress.packed) / Double(max(1, progress.total)))
                    }
                }
                .clipShape(Capsule())
                .overlay { Capsule().strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
        }
        .padding(12)
        .wanderfulSticker(WanderfulSticker.cream)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.text("Packing progress", "Packfortschritt"))
        .accessibilityValue(copy.text("\(progress.packed) of \(progress.total) packed", "\(progress.packed) von \(progress.total) eingepackt"))
    }

    private var startTimeHint: some View {
        Label {
            Text(copy.text("Choose a start time under Weather to add the forecast and daylight to this list.",
                           "Wähle unter „Wetter“ eine Startzeit – dann berücksichtigt die Liste Vorhersage und Tageslicht."))
                .fixedSize(horizontal: false, vertical: true)
        } icon: { Image(systemName: "clock.badge.questionmark") }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .valleyGroup()
    }

    private func banner(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(WanderfulSticker.ink)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .wanderfulSticker(WanderfulSticker.sand)
    }

    private var tripStyle: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(copy.text("Your plan", "Dein Plan")).font(.system(.subheadline, design: .rounded, weight: .heavy))
                Spacer(minLength: 8)
                Picker(copy.text("Trip style", "Art der Tour"), selection: $state.stay) {
                    ForEach(PreparationStay.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("preparation.stay")
                .onChange(of: state.stay) { _, _ in
                    cancelPackingSuggestions()
                    state = PreparationCatalogue.reconcile(state, input: input)
                    persist()
                }
            }
            if route.days.count > 1 && state.stay == .day {
                Text(copy.text("This route has multiple days. Choose an overnight style if you plan to stay out.",
                               "Diese Route dauert mehrere Tage. Wähle eine Übernachtung, wenn du draußen bleibst."))
                    .font(.footnote).foregroundStyle(WanderfulSticker.inkSecondary)
            }
        }
        .foregroundStyle(WanderfulSticker.ink)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .wanderfulSticker(WanderfulSticker.cream)
    }

    private var revisionNotice: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill").accessibilityHidden(true)
            Text(copy.text("New for your plan – take a fresh look below.", "Neu für deinen Plan – schau unten nochmal drüber."))
                .font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(copy.text("Got it", "Verstanden")) { state.revisionNotice = false; persist() }
                .font(.subheadline.weight(.heavy)).frame(minHeight: 44)
        }
        .foregroundStyle(WanderfulSticker.ink)
        .padding(.horizontal, 12)
        .wanderfulSticker(WanderfulSticker.sun)
    }

    // MARK: Route highlights

    private var highlightSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(copy.text("Important for this route", "Wichtig für diese Route"), trailing: nil)
            ForEach(highlights) { highlight in
                if let item = activeItems.first(where: { $0.id == highlight.itemID }) {
                    highlightCard(highlight, item: item)
                }
            }
            if let source = context?.weatherSource {
                RouteWeatherAttribution(source: source)
            }
        }
    }

    private func highlightCard(_ highlight: PreparationHighlight, item: PreparationItem) -> some View {
        let packed = state.status(item.id) == .packed
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            if stacked {
                HStack {
                    highlightIcon(highlight)
                    Spacer()
                    PackCheckButton(item: item, packed: packed, copy: copy) { toggle(item) }
                }
            } else {
                highlightIcon(highlight)
            }
            highlightText(highlight, item: item, packed: packed)
            if !stacked {
                Spacer(minLength: 0)
                PackCheckButton(item: item, packed: packed, copy: copy) { toggle(item) }
            }
        }
        .foregroundStyle(WanderfulSticker.ink)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .wanderfulSticker(fill(highlight))
    }

    private func highlightIcon(_ highlight: PreparationHighlight) -> some View {
        Image(systemName: symbol(highlight))
            .font(.title3.weight(.bold))
            .foregroundStyle(WanderfulSticker.ink)
            .frame(width: 40, height: 40)
            .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
            .accessibilityHidden(true)
    }

    private func highlightText(_ highlight: PreparationHighlight, item: PreparationItem, packed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title(highlight, item: item))
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .strikethrough(packed)
            Text(reason(highlight))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(WanderfulSticker.inkSecondary)
            Text(source(highlight).uppercased())
                .font(.caption2.weight(.heavy))
                .tracking(0.4)
                .foregroundStyle(WanderfulSticker.forest)
            if case .water = highlight { waterStepper }
            Button(copy.text("Not needed", "Brauche ich nicht")) { exclude(item) }
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("preparation.exclude." + item.id)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var waterStepper: some View {
        Stepper(value: Binding(get: { waterLitres }, set: { state.waterLitres = $0; persist() }), in: 0.5...10, step: 0.5) {
            Text(copy.text("Your amount", "Deine Menge") + " · " + litres(waterLitres))
                .font(.footnote.weight(.bold))
        }
        .accessibilityValue(litres(waterLitres))
        .padding(.top, 4)
    }

    private func symbol(_ highlight: PreparationHighlight) -> String {
        switch highlight {
        case .dark: "flashlight.on.fill"
        case let .weather(weather):
            weather.maximumPrecipitationMmPerHour >= PreparationRouteContext.rainMmPerHour ? "cloud.rain.fill"
                : weather.maximumWindKmh >= PreparationRouteContext.windKmh ? "wind" : "thermometer.snowflake"
        case .heat: "sun.max.fill"
        case .water: "drop.fill"
        }
    }

    private func fill(_ highlight: PreparationHighlight) -> Color {
        switch highlight {
        case .dark: WanderfulSticker.sun
        case .weather: WanderfulSticker.mint
        case .heat: WanderfulSticker.sand
        case .water: WanderfulSticker.cream
        }
    }

    private func title(_ highlight: PreparationHighlight, item: PreparationItem) -> String {
        let label = item.localizedLabel(locale: locale)
        if case .water = highlight { return label + " · " + copy.text("about ", "ca. ") + litres(waterLitres) }
        return label
    }

    private func reason(_ highlight: PreparationHighlight) -> String {
        switch highlight {
        case let .dark(arrival, dark):
            return copy.text("Arrival around \(time(arrival)), dark from \(time(dark)).",
                             "Ankunft ca. \(time(arrival)), dunkel ab \(time(dark)).")
        case let .weather(weather):
            var parts = ["\(Int(weather.minimumC.rounded()))–\(Int(weather.maximumC.rounded())) °C"]
            if weather.maximumWindKmh >= PreparationRouteContext.windKmh {
                let wind = Int(weather.maximumWindKmh.rounded())
                parts.append(copy.text("wind up to \(wind) km/h", "Wind bis \(wind) km/h"))
            }
            if let km = weather.rainFromKm, let location = copy.packingRainLocation(kilometers: km) {
                parts.append(location)
            } else if weather.maximumPrecipitationMmPerHour >= PreparationRouteContext.rainMmPerHour {
                parts.append(copy.text("rain possible", "Regen möglich"))
            }
            return parts.joined(separator: ", ") + "."
        case let .heat(maximumC):
            let value = Int(maximumC.rounded())
            return copy.text("Up to \(value) °C along the route.", "Bis \(value) °C entlang der Route.")
        case .water:
            return copy.text("Estimate for \(copy.duration) and \(copy.climb) of climbing. Refills along the way are not checked.",
                             "Richtwert für \(copy.duration) und \(copy.climb) Anstieg. Nachfüllen unterwegs ist nicht geprüft.")
        }
    }

    private func source(_ highlight: PreparationHighlight) -> String {
        switch highlight {
        case .dark: return copy.text("Daylight · your start time", "Tageslicht · deine Startzeit")
        case .weather, .heat:
            guard let checked = context?.weather?.checkedAt else { return copy.text("Forecast", "Vorhersage") }
            return copy.text("Forecast · checked \(time(checked))", "Vorhersage · Stand \(time(checked))")
        case .water:
            return state.waterLitres == nil ? copy.text("Estimate · adjust it to you", "Richtwert · passe ihn an")
                : copy.text("Your amount", "Deine Menge")
        }
    }

    // MARK: Item list

    private var filterControl: some View {
        let open = activeItems.filter { state.status($0.id) != .packed }.count
        return HStack(spacing: 4) {
            filterButton(.open, copy.text("Open \(open)", "Offen \(open)"))
            filterButton(.packed, copy.text("Packed \(progress.packed)", "Eingepackt \(progress.packed)"))
            filterButton(.all, copy.text("All", "Alle"))
        }
        .padding(4)
        .background(.white.opacity(0.16), in: Capsule())
    }

    private func filterButton(_ value: PackingFilter, _ title: String) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { filter = value; packedThisVisit = [] }
        } label: {
            Text(title)
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(filter == value ? WanderfulSticker.ink : .white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if filter == value {
                        Capsule().fill(WanderfulSticker.cream).overlay { Capsule().strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(filter == value ? .isSelected : [])
        .accessibilityIdentifier("preparation.filter.\(value)")
    }

    private func isVisible(_ item: PreparationItem) -> Bool {
        let packed = state.status(item.id) == .packed
        switch filter {
        case .open: return !packed || packedThisVisit.contains(item.id)
        case .packed: return packed
        case .all: return true
        }
    }

    @ViewBuilder private var itemSections: some View {
        let promoted = filter == .packed ? Set<String>() : Set(highlights.map(\.itemID))
        ForEach(PreparationPlacement.allCases, id: \.self) { placement in
            let inPlacement = activeItems.filter { $0.placement == placement && !promoted.contains($0.id) }
            let visible = inPlacement.filter(isVisible)
            if !visible.isEmpty {
                let open = inPlacement.filter { state.status($0.id) != .packed }.count
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(placementTitle(placement), trailing: filter == .packed ? nil : copy.text("\(open) open", "\(open) offen"))
                    VStack(spacing: 0) {
                        ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { rowDivider }
                            row(item)
                            if item.id == "water" {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(reason(.water(litres: waterLitres)))
                                        .font(.footnote)
                                    waterStepper
                                }
                                .foregroundStyle(WanderfulSticker.ink)
                                .padding(.horizontal, 12)
                                .padding(.bottom, 8)
                            }
                        }
                    }
                    .wanderfulSticker(WanderfulSticker.cream)
                }
            }
        }
        if filter == .open, progress.packed > 0, !isComplete {
            let hidden = activeItems.filter { state.status($0.id) == .packed && !packedThisVisit.contains($0.id) && !promoted.contains($0.id) }.count
            if hidden > 0 {
                Button { withAnimation(reduceMotion ? nil : .snappy) { filter = .packed; packedThisVisit = [] } } label: {
                    HStack(spacing: 10) {
                        PackCheck(packed: true)
                        Text(copy.text("Packed · \(hidden)", "Im Rucksack · \(hidden)"))
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                    }
                    .foregroundStyle(WanderfulSticker.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 52)
                    .opacity(0.75)
                    .wanderfulSticker(WanderfulSticker.cream)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("preparation.showPacked")
            }
        }
        if filter == .packed && progress.packed == 0 {
            Text(copy.text("Nothing packed yet.", "Noch nichts eingepackt."))
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
        }
        let excluded = items.filter { state.status($0.id) == .excluded }
        if !excluded.isEmpty {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(excluded) { item in
                        Button {
                            state.statuses[item.id] = .unpacked; persist()
                        } label: {
                            Label(copy.text("Restore \(item.localizedLabel(locale: locale))", "\(item.localizedLabel(locale: locale)) wiederherstellen"),
                                  systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                    }
                }
                .font(.subheadline.weight(.semibold))
            } label: {
                Text(copy.text("Not needed · \(excluded.count)", "Brauche ich nicht · \(excluded.count)"))
                    .font(.subheadline.weight(.heavy))
            }
            .foregroundStyle(.white)
            .tint(.white)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .valleyGroup()
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(WanderfulSticker.ink.opacity(0.12))
            .frame(height: 1.5)
            .padding(.horizontal, 12)
    }

    private func row(_ item: PreparationItem) -> some View {
        PackRow(item: item, packed: state.status(item.id) == .packed, tag: tag(for: item),
                isExpanded: expandedID == item.id, copy: copy,
                toggle: { toggle(item) },
                expand: { withAnimation(reduceMotion ? nil : .snappy) { expandedID = expandedID == item.id ? nil : item.id } },
                exclude: { exclude(item) },
                edit: item.id.hasPrefix("custom.") ? { editor = item; draft = item.label } : nil)
    }

    private func tag(for item: PreparationItem) -> String? {
        if item.id.hasPrefix("ai.") { return copy.text("AI", "KI") }
        return nil
    }

    private func placementTitle(_ placement: PreparationPlacement) -> String {
        switch placement {
        case .wear: copy.text("Wear", "Anziehen")
        case .pack: copy.text("In your pack", "In den Rucksack")
        case .overnight: copy.text("Overnight", "Übernachtung")
        case .personal: copy.text("Your additions", "Deine Extras")
        }
    }

    private func sectionTitle(_ title: String, trailing: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(.system(.footnote, design: .rounded, weight: .bold)).opacity(0.85)
            }
        }
        .foregroundStyle(.white)
        .padding(.top, 6)
    }

    // MARK: Additions

    private var additions: some View {
        let present = Set(state.customItems.map { $0.label.lowercased() })
        let suggestions = recentAdditions.filter { !present.contains($0.lowercased()) }
        return VStack(alignment: .leading, spacing: 8) {
            Text(suggestions.isEmpty ? copy.text("Anything else?", "Noch etwas?") : copy.text("From your recent trips", "Von deinen letzten Touren"))
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
            WrappingChipLayout(spacing: 8) {
                ForEach(suggestions, id: \.self) { label in
                    chip("+ " + label) { addItem(label) }
                        .accessibilityLabel(copy.text("Add \(label)", "\(label) hinzufügen"))
                }
                chip(copy.text("+ Add your own", "+ Eigenes hinzufügen")) {
                    draft = ""; editor = .init(id: "new", label: "", reason: "", group: .personal, source: nil)
                }
                .accessibilityIdentifier("preparation.addOwn")
            }
        }
        .foregroundStyle(WanderfulSticker.ink)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .wanderfulSticker(WanderfulSticker.cream)
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .foregroundStyle(WanderfulSticker.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(.white, in: Capsule())
                .overlay { Capsule().strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
                .padding(.vertical, 4)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var personalization: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(copy.text("A little more personal", "Etwas persönlicher"))
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
            Text(OnlinePlanningConsentCopy(language: languageController.language).packingDisclosure)
                .font(.footnote).foregroundStyle(WanderfulSticker.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if OnlinePlanningConsent.isGranted() {
                    requestPackingSuggestions()
                } else {
                    showsPackingPermission = true
                }
            } label: {
                Label(enrichmentTask != nil ? copy.text("Getting suggestions…", "Vorschläge werden geladen…") : copy.text("Suggest extras with AI", "Extras mit KI vorschlagen"),
                      systemImage: "sparkles")
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(WanderfulSticker.ink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .wanderfulSticker(WanderfulSticker.mint, cornerRadius: 16, lift: 2)
            }
            .buttonStyle(.plain)
            .disabled(enrichmentTask != nil)
            .accessibilityIdentifier("preparation.suggest")
            if let enrichmentMessage { Text(enrichmentMessage).font(.footnote).foregroundStyle(WanderfulSticker.inkSecondary) }
        }
        .foregroundStyle(WanderfulSticker.ink)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .wanderfulSticker(WanderfulSticker.cream)
    }

    private func requestPackingSuggestions() {
        guard offersOnlineSuggestions, enrichmentTask == nil, OnlinePlanningConsent.isGranted() else { return }
        let stay = state.stay
        enrichmentMessage = nil
        enrichmentTask = Task {
            defer { if !Task.isCancelled { enrichmentTask = nil } }
            do {
                let result = try await PreparationPersonalizationClient().suggestions(input: input, stay: stay)
                guard !Task.isCancelled, stay == state.stay, OnlinePlanningConsent.isGranted() else { return }
                state.enrichment = result
                state = PreparationCatalogue.reconcile(state, input: input)
                persist()
                enrichmentMessage = copy.text("Review the optional additions before packing.", "Prüfe die optionalen Ergänzungen vor dem Packen.")
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, OnlinePlanningConsent.isGranted() else { return }
                enrichmentMessage = copy.text("AI suggestions are unavailable. Your packing list is unchanged.", "KI-Vorschläge sind gerade nicht verfügbar. Deine Liste bleibt unverändert.")
            }
        }
    }

    private func cancelPackingSuggestions() {
        enrichmentTask?.cancel()
        enrichmentTask = nil
        enrichmentMessage = nil
    }

    // MARK: Before you go

    private var departureChecks: some View {
        let checks = DepartureCheck.allCases.filter { $0.applies(stay: state.stay) }
        let done = checks.filter { state.status($0.id) == .packed }.count
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle(copy.text("Before you go", "Vor dem Losgehen"), trailing: copy.text("\(done) of \(checks.count)", "\(done) von \(checks.count)"))
            VStack(spacing: 0) {
                ForEach(Array(checks.enumerated()), id: \.element) { index, check in
                    if index > 0 { rowDivider }
                    let ticked = state.status(check.id) == .packed
                    Button {
                        state.statuses[check.id] = ticked ? .unpacked : .packed
                        persist()
                    } label: {
                        HStack(spacing: 12) {
                            PackCheck(packed: ticked)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(checkTitle(check))
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                    .strikethrough(ticked)
                                if let detail = checkDetail(check) {
                                    Text(detail).font(.caption.weight(.semibold)).foregroundStyle(WanderfulSticker.inkSecondary)
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(WanderfulSticker.ink)
                        .opacity(ticked ? 0.6 : 1)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(ticked ? copy.text("Done", "Erledigt") : copy.text("Not done", "Offen"))
                    .accessibilityIdentifier("preparation.check." + check.rawValue)
                }
                if let enrichment = state.enrichment, !enrichment.checks.isEmpty {
                    ForEach(enrichment.checks, id: \.self) { check in
                        rowDivider
                        Label(LocalizedStringKey(check.text), systemImage: "sparkles")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(WanderfulSticker.ink)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .wanderfulSticker(WanderfulSticker.cream)
        }
    }

    private func checkTitle(_ check: DepartureCheck) -> String {
        switch check {
        case .charge: copy.text("Phone charged", "Handy geladen")
        case .offline: copy.text("Offline map ready, if you need one", "Offline-Karte geladen, falls nötig")
        case .forecast: copy.text("Check the latest forecast", "Wetter kurz vorher erneut prüfen")
        case .rules: copy.text("Check local rules & trail conditions", "Lokale Regeln & Wegzustand prüfen")
        case .water: copy.text("Confirm water availability & your supply", "Wasser unterwegs & eigenen Vorrat klären")
        case .share: copy.text("Tell someone your route & return time", "Jemandem Route & Rückkehrzeit sagen")
        case .overnight:
            state.stay == .camping
                ? copy.text("Confirm camping permission & food storage rules", "Erlaubnis zum Zelten & Regeln für Essensvorräte klären")
                : copy.text("Confirm hut booking, meals & bedding", "Hüttenbuchung, Essen & Bettzeug bestätigen")
        }
    }

    private func checkDetail(_ check: DepartureCheck) -> String? {
        switch check {
        case .forecast:
            return context?.weather?.checkedAt.map { copy.text("Last checked \(time($0))", "Letzter Stand \(time($0))") }
        case .share:
            return context?.arrival(durationHours: route.durationHours).map { copy.text("Arrival around \(time($0))", "Ankunft ca. \(time($0))") }
        default:
            return nil
        }
    }

    private var aboutThisList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(copy.text("General guidance for your route and trip choices. Conditions, water, access and overnight availability have not been checked here. Review the checks again before every departure.",
                           "Allgemeine Packhilfe auf Basis deiner Route und Auswahl. Bedingungen, Wasser, Zugang und Übernachtungsmöglichkeiten sind hier nicht geprüft. Geh die Checks vor jedem Start nochmal durch."))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(PreparationSource.allCases, id: \.self) { source in
                Link(destination: source.url) {
                    Label(LocalizedStringKey(source.title), systemImage: "arrow.up.right")
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
        .tint(.white)
        .padding(.horizontal, 4)
    }

    private var doneButton: some View {
        Button { dismiss() } label: {
            Text(copy.text("Done", "Fertig"))
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(WanderfulSticker.ink)
                .frame(maxWidth: .infinity, minHeight: 56)
                .wanderfulSticker(WanderfulSticker.sun, cornerRadius: 20, lift: 4)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, TrailSpacing.page)
        .padding(.bottom, 8)
        .accessibilityIdentifier("preparation.complete.done")
    }

    // MARK: Actions & formatting

    private func exclude(_ item: PreparationItem) {
        state.statuses[item.id] = .excluded
        packedThisVisit.remove(item.id)
        persist()
    }

    private func toggle(_ item: PreparationItem) {
        let packed = state.status(item.id) != .packed
        withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8)) {
            state.statuses[item.id] = packed ? .packed : .unpacked
            if packed { packedThisVisit.insert(item.id) }
        }
        persist()
    }
    private func persist() {
        guard loaded, !blocked else { return }
        do { try store.save(state); error = nil }
        catch { self.error = copy.text("Changes could not be saved. Please try again.", "Änderungen konnten nicht gesichert werden. Bitte versuche es erneut.") }
    }
    private func addItem(_ label: String) {
        state.add(label)
        persistRemembering(label)
    }
    private func persistRemembering(_ label: String, replacing oldLabel: String? = nil) {
        guard loaded, !blocked else { return }
        persist()
        guard error == nil else { return }
        store.remember(label, replacing: oldLabel)
        recentAdditions = store.recentAdditions()
    }
    private func saveItem() {
        guard let editor else { return }
        if editor.id == "new" { addItem(draft) }
        else if let index = state.customItems.firstIndex(where: { $0.id == editor.id }) {
            let oldLabel = state.customItems[index].label
            let newLabel = String(draft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
            state.customItems[index].label = newLabel
            persistRemembering(newLabel, replacing: oldLabel)
        }
        self.editor = nil
    }
    private func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: languageController.language.locale)
        style.timeZone = context?.timeZone ?? .current
        return date.formatted(style)
    }
    private func startLabel(_ date: Date) -> String {
        var style = Date.FormatStyle(locale: languageController.language.locale).weekday(.abbreviated).hour().minute()
        style.timeZone = context?.timeZone ?? .current
        return date.formatted(style)
    }
    private func litres(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value.rounded() == value ? 0 : 1)).locale(languageController.language.locale)) + " l"
    }
}

extension RouteLocalizedCopy {
    func packingRainLocation(kilometers: Double) -> String? {
        guard kilometers.isFinite, kilometers >= 0 else { return nil }
        if kilometers == 0 { return text("rain at the start", "Regen am Start") }
        if kilometers < 0.001 { return text("rain near the start", "Regen kurz nach dem Start") }
        if kilometers < 1 {
            let metres = number((kilometers * 1_000).rounded(.down))
            return text("rain at about \(metres) m", "Regen bei ca. \(metres) m")
        }
        let km = kilometers.formatted(.number.precision(.fractionLength(0...1)).rounded(rule: .down).locale(language.locale))
        return text("rain at about km \(km)", "Regen bei ca. km \(km)")
    }
}

private enum PackingFilter: String, CaseIterable, CustomStringConvertible {
    case open, packed, all
    var description: String { rawValue }
}

/// The tick: an ink ring that fills leaf green once packed.
private struct PackCheck: View {
    let packed: Bool
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 28

    var body: some View {
        ZStack {
            Circle().fill(packed ? WanderfulSticker.leaf : .white)
            Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 2)
            if packed {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.45, weight: .black))
                    .foregroundStyle(WanderfulSticker.ink)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct PackCheckButton: View {
    let item: PreparationItem
    let packed: Bool
    let copy: RouteLocalizedCopy
    let action: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: action) {
            PackCheck(packed: packed)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: packed)
        .accessibilityLabel(item.localizedLabel(locale: locale))
        .accessibilityValue(packed ? copy.text("Packed", "Gepackt") : copy.text("Not packed", "Nicht gepackt"))
        .accessibilityHint(packed ? copy.text("Double tap to unpack", "Doppeltippen zum Auspacken") : copy.text("Double tap to pack", "Doppeltippen zum Einpacken"))
        .accessibilityIdentifier("preparation.item." + item.id)
    }
}

private struct PackRow: View {
    let item: PreparationItem
    let packed: Bool
    let tag: String?
    let isExpanded: Bool
    let copy: RouteLocalizedCopy
    let toggle: () -> Void
    let expand: () -> Void
    let exclude: () -> Void
    let edit: (() -> Void)?
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Button(action: toggle) {
                    HStack(spacing: 12) {
                        PackCheck(packed: packed)
                        HStack(spacing: 6) {
                            Text(item.localizedLabel(locale: locale))
                                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                .strikethrough(packed)
                                .fixedSize(horizontal: false, vertical: true)
                            if let tag {
                                Text(tag)
                                    .font(.caption2.weight(.heavy))
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(WanderfulSticker.mint, in: Capsule())
                                    .overlay { Capsule().strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .opacity(packed ? 0.6 : 1)
                    .frame(minHeight: 52)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: packed)
                .accessibilityLabel(item.localizedLabel(locale: locale))
                .accessibilityValue(packed ? copy.text("Packed", "Gepackt") : copy.text("Not packed", "Nicht gepackt"))
                .accessibilityHint(packed ? copy.text("Double tap to unpack", "Doppeltippen zum Auspacken") : copy.text("Double tap to pack", "Doppeltippen zum Einpacken"))
                .accessibilityIdentifier("preparation.item." + item.id)
                Button(action: expand) {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copy.text("Why \(item.localizedLabel(locale: locale))?", "Warum \(item.localizedLabel(locale: locale))?"))
                .accessibilityValue(isExpanded ? copy.text("Expanded", "Aufgeklappt") : copy.text("Collapsed", "Zugeklappt"))
            }
            .padding(.leading, 12).padding(.trailing, 4)
            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    Text(LocalizedStringKey(item.reason))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(WanderfulSticker.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let source = item.source {
                        Link(destination: source.url) {
                            Label(LocalizedStringKey(source.title), systemImage: "arrow.up.right")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(WanderfulSticker.forest)
                                .frame(minHeight: 32, alignment: .leading)
                        }
                    }
                    HStack(spacing: 8) {
                        pill(copy.text("Not needed", "Brauche ich nicht"), action: exclude)
                        if let edit { pill(copy.text("Edit", "Bearbeiten"), action: edit) }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WanderfulSticker.skyLight, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 8).padding(.bottom, 8)
                .transition(.opacity)
            }
        }
        .foregroundStyle(WanderfulSticker.ink)
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.footnote, design: .rounded, weight: .heavy))
                .foregroundStyle(WanderfulSticker.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(.white, in: Capsule())
                .overlay { Capsule().strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
                .padding(.vertical, 4)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#if DEBUG
#Preview("Day hike · preparation") {
    HikePreparationView(route: MockRoutes.luneburgLoop).environment(TrailTheme())
        .environment(AppLanguageController())
}
#Preview("Late start · rain") {
    let start = Date.now.addingTimeInterval(3_600)
    let context = PreparationRouteContext(
        plannedStart: start, dark: start.addingTimeInterval(3_600 * 2), timeZone: .current,
        weather: .init(minimumC: 2, maximumC: 8, maximumWindKmh: 35, maximumPrecipitationMmPerHour: 0.6,
                       rainFromKm: 9, checkedAt: .now))
    HikePreparationView(route: MockRoutes.luneburgLoop, context: context).environment(TrailTheme())
        .environment(AppLanguageController())
}
#Preview("Multiple days · large text") {
    HikePreparationView(route: MockRoutes.harzWeekend).environment(TrailTheme())
        .environment(AppLanguageController())
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
