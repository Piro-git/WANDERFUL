import SwiftUI

/// What a friend's link opens: the outing at a glance, who you are in it, and one button.
struct JoinOutingSheet: View {
    let link: String
    let shared: SharedOutingsModel
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @State private var invited: InvitedOuting?
    @State private var guest: UUID?
    @State private var name: String
    @State private var needsAccount = false
    @State private var isWorking = false
    @State private var problem: String?
    @State private var hasEnded = false
    /// Counts up to ask for the invitation once more.
    @State private var attempt = 0

    init(link: String, shared: SharedOutingsModel) {
        self.link = link
        self.shared = shared
        _name = State(initialValue: shared.suggestedName)
    }

    private var language: AppLanguage { languageController.language }
    private func text(_ english: String, _ german: String) -> String { language == .german ? german : english }
    private var cleanName: String { Outing.clean(name, limit: OutingMember.nameLimit) }

    var body: some View {
        let hero: CGFloat = dynamicTypeSize.isAccessibilitySize ? 150 : 216
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        SpeechBubble { Text(greeting).font(.wanderfulCardTitle) }.padding(.horizontal, 40)
                    }
                    Spacer(minLength: 0)
                    BuddyView(pose: .wave, motion: .lively).frame(width: 118, height: 124)
                }
                .padding(.top, 26)
                .padding(.bottom, 26)
                .frame(maxWidth: .infinity)
                .frame(height: hero + 34)
                VStack(alignment: .leading, spacing: 18) {
                    if let invited { page(invited) } else if let problem {
                        Text(problem).font(.wanderfulCardTitle).foregroundStyle(theme.ink).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 120).accessibilityIdentifier("join.problem")
                    } else {
                        ProgressView().controlSize(.large).frame(maxWidth: .infinity, minHeight: 160).accessibilityLabel(text("Opening the invitation", "Einladung wird geöffnet"))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.panel, in: UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous))
                .padding(.top, -30)
            }
            .background(alignment: .top) {
                LandscapeView(landscape: .morning, ground: hero + 200).frame(height: hero + 220).padding(.top, -200)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { footer.sheetFooter() }
        .overlay(alignment: .topTrailing) {
            FloatingIconButton(symbol: "xmark", label: "Close", identifier: "join.close") { dismiss() }.padding(14)
        }
        .background(theme.panel.ignoresSafeArea())
        .task(id: attempt) { await load() }
    }

    private var greeting: String {
        guard let invited else { return problem == nil ? text("Let’s see …", "Mal sehen …") : text("Oh, that’s a pity.", "Oh, wie schade.") }
        return invited.isMember ? text("You’re already in!", "Du bist schon dabei!") : text("Coming along?", "Kommst du mit?")
    }

    // MARK: The outing

    @ViewBuilder private func page(_ invited: InvitedOuting) -> some View {
        let words = OutingWords(language: language)
        VStack(alignment: .leading, spacing: 4) {
            Text(invited.title)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("join.title")
            Text([words.dates(of: invited.outing), people(invited)].joined(separator: " · ")).foregroundStyle(theme.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        if !invited.tours.isEmpty { tours(invited, words: words) }
        if !invited.isMember {
            if !invited.guests.isEmpty { places(invited.guests) }
            TextField(text("Your name", "Dein Name"), text: $name)
                .textContentType(.givenName)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.horizontal, 18)
                .frame(minHeight: 56)
                .background(theme.inset, in: Capsule())
                .accessibilityIdentifier("join.name")
            Text(text("Everybody in the group sees your name, your Buddy and your votes. The outing is stored on Wanderful’s server.",
                      "Alle in der Gruppe sehen deinen Namen, deinen Buddy und deine Stimmen. Der Ausflug liegt auf dem Server von Wanderful."))
                .font(.footnote)
                .foregroundStyle(theme.inkSecondary)
        }
    }

    private func people(_ invited: InvitedOuting) -> String {
        invited.people == 1 ? text("1 person", "1 Person") : text("\(invited.people) people", "\(invited.people) Leute")
    }

    private func tours(_ invited: InvitedOuting, words: OutingWords) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(invited.tours, id: \.self) { tour in
                if tour != invited.tours.first { Divider().padding(.leading, 60) }
                HStack(spacing: 14) {
                    WanderfulItemImage(.map, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tour.title).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
                        Text(facts(tour, of: invited, words: words)).font(.subheadline).monospacedDigit().foregroundStyle(theme.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 14)
        .background(theme.inset, in: .rect(cornerRadius: 26, style: .continuous))
    }

    private func facts(_ tour: InvitedOuting.Tour, of invited: InvitedOuting, words: OutingWords) -> String {
        let locale = language.locale
        let distance = (Double(tour.distanceMeters) / 1_000).formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + " km"
        let day = invited.dayCount > 1 ? [words.dayName(tour.day, of: invited.outing)] : []
        return (day + [distance, "↑ \(tour.ascentMeters.formatted(.number.locale(locale))) m"]).joined(separator: " · ")
    }

    /// Somebody may have kept a place already. Taking it keeps its votes and things.
    private func places(_ guests: [OutingMember]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text("Are you already on the list?", "Stehst du schon auf der Liste?")).font(.wanderfulRowTitle).foregroundStyle(theme.ink)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 220 : 96), spacing: 10)], spacing: 10) {
                ForEach(guests) { member in
                    let isOn = guest == member.id
                    Button {
                        guest = isOn ? nil : member.id
                        name = isOn ? shared.suggestedName : member.name
                    } label: {
                        VStack(spacing: 6) {
                            BuddyAvatar(look: member.look, size: 48)
                            Text(member.name).font(.footnote.weight(.semibold)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 96)
                    }
                    .buttonStyle(LipTileStyle(isOn: isOn))
                    .accessibilityLabel(text("I’m \(member.name)", "Ich bin \(member.name)"))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("join.guest.\(member.name)")
                }
            }
        }
    }

    // MARK: Joining

    @ViewBuilder private var footer: some View {
        VStack(spacing: 10) {
            if let invited {
                if let problem {
                    Text(problem).font(.footnote).foregroundStyle(theme.changeText).multilineTextAlignment(.center).accessibilityIdentifier("join.problem")
                }
                if invited.isMember, let id = invited.id {
                    Button(text("Open outing", "Ausflug öffnen")) { open(id) }.buttonStyle(.sun).accessibilityIdentifier("join.open")
                } else if needsAccount {
                    Text(text("To join you need a free account.", "Zum Mitplanen brauchst du ein kostenloses Konto.")).font(.footnote).foregroundStyle(theme.inkSecondary)
                    OutingSignIn(shared: shared) { needsAccount = false; attempt += 1 }
                } else {
                    Button(action: join) {
                        if isWorking { ProgressView().tint(theme.onSun) } else { Text(text("Join in", "Mitmachen")) }
                    }
                    .buttonStyle(.sun)
                    .disabled(isWorking || cleanName.isEmpty)
                    .accessibilityIdentifier("join.join")
                }
            } else if problem != nil {
                // A new try does not bring an old link back.
                Button(hasEnded ? text("Got it", "Alles klar") : text("Try again", "Noch einmal versuchen")) {
                    if hasEnded { dismiss() } else { attempt += 1 }
                }
                .buttonStyle(.quietLip)
                .accessibilityIdentifier("join.retry")
            }
        }
    }

    private func load() async {
        problem = nil
        needsAccount = await !shared.hasAccount()
        do {
            let answer = try await shared.invited(link)
            // The service knows no outing ID for a session it no longer accepts.
            if answer.id == nil { needsAccount = true }
            withAnimation(.smooth(duration: 0.3)) { invited = answer }
        } catch {
            hasEnded = error as? SharedOutingError == .linkEnded
            problem = OutingShareWords(language: language).message(for: error)
        }
    }

    private func join() {
        guard !isWorking else { return }
        isWorking = true
        problem = nil
        Task {
            defer { isWorking = false }
            do { open(try await shared.join(link, name: cleanName, as: guest)) } catch {
                if error as? SharedOutingError == .signedOut { needsAccount = true }
                problem = OutingShareWords(language: language).message(for: error)
            }
        }
    }

    private func open(_ id: UUID) {
        dismiss()
        appModel.outings.opening = id
        Task { await shared.refresh(isAsked: true) }
    }
}

private extension InvitedOuting {
    /// For the words about its days.
    var outing: Outing { Outing(title: title, firstDay: firstDay, dayCount: dayCount) }
}
