import AuthenticationServices
import SwiftUI

/// Apple's button, where an outing needs an account.
struct OutingSignIn: View {
    let shared: SharedOutingsModel
    let onSignedIn: () async -> Void
    @Environment(TrailTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppLanguageController.self) private var languageController
    @State private var isWorking = false
    @State private var hasFailed = false

    var body: some View {
        let german = languageController.language == .german
        VStack(spacing: 10) {
            if hasFailed {
                Text(german ? "Die Anmeldung hat nicht geklappt. Versuch es noch einmal." : "Signing in didn’t work. Please try again.")
                    .font(.footnote)
                    .foregroundStyle(theme.changeText)
                    .multilineTextAlignment(.center)
            }
            SignInWithAppleButton(.continue) { request in
                isWorking = true
                hasFailed = false
                shared.authenticator.prepare(request)
            } onCompletion: { result in
                Task { await complete(result) }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .id(colorScheme)
            .frame(height: 56)
            .clipShape(Capsule())
            .disabled(isWorking)
            .accessibilityIdentifier("outing.signIn")
        }
    }

    private func complete(_ result: Result<ASAuthorization, Error>) async {
        defer { isWorking = false }
        do {
            try await shared.signIn(with: shared.authenticator.credential(from: result))
            await onSignedIn()
        } catch AppleAccountAuthenticationError.cancelled {
        } catch { hasFailed = true }
    }
}

/// What went wrong, in one sentence.
struct OutingShareWords {
    let language: AppLanguage

    func message(for error: Error) -> String? {
        if error is CancellationError { return nil }
        let german = language == .german
        return switch error as? SharedOutingError {
        case .offline: german ? "Keine Verbindung. Versuch es gleich noch einmal." : "No connection. Please try again in a moment."
        case .linkEnded: german ? "Dieser Link gilt nicht mehr. Lass dir einen neuen schicken." : "This link has ended. Ask for a new one."
        case .full: german ? "Hier ist kein Platz mehr frei." : "There’s no room left here."
        case .signedOut: german ? "Bitte melde dich noch einmal an." : "Please sign in again."
        default: german ? "Das hat nicht geklappt. Versuch es gleich noch einmal." : "That didn’t work. Please try again in a moment."
        }
    }
}

/// Invites friends to an outing: says what they will see, then hands out the link.
struct OutingInvitePage: View {
    let id: UUID
    let shared: SharedOutingsModel
    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var name: String
    @State private var link: URL?
    @State private var needsAccount: Bool?
    @State private var isWorking = false
    @State private var problem: String?
    @State private var cheer = 0

    init(id: UUID, shared: SharedOutingsModel) {
        self.id = id
        self.shared = shared
        _name = State(initialValue: shared.suggestedName)
    }

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }
    private var cleanName: String { Outing.clean(name, limit: OutingMember.nameLimit) }

    var body: some View {
        let outing = appModel.outings.outing(id)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: 4) {
                        BuddyView(pose: link == nil ? .map : .wave, motion: .lively, cheer: cheer).frame(width: 104, height: 112)
                        SpeechBubble(tail: 0.1) { Text(line(outing)).font(.wanderfulCardTitle) }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let sharing = outing?.sharing {
                    status(sharing)
                } else {
                    TextField(text("Your name in the group", "Dein Name in der Gruppe"), text: $name)
                        .textContentType(.givenName)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 56)
                        .background(theme.inset, in: Capsule())
                        .accessibilityIdentifier("outing.share.name")
                    facts
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { footer(outing).sheetFooter() }
        .background(theme.panel.ignoresSafeArea())
        .navigationTitle(text("Invite friends", "Freunde einladen"))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: cheer)
        .task {
            needsAccount = await !shared.hasAccount()
            if appModel.outings.outing(id)?.sharing != nil, needsAccount == false { await load() }
        }
    }

    private func line(_ outing: Outing?) -> String {
        guard outing?.sharing != nil else { return text("Shall we plan together?", "Planen wir zusammen?") }
        if link != nil { return text("Send it to your friends!", "Schick ihn deinen Freunden!") }
        return isWorking ? text("One moment …", "Moment …") : text("No link right now.", "Gerade gibt es keinen Link.")
    }

    /// What sharing means, before anything leaves the phone.
    private var facts: some View {
        VStack(alignment: .leading, spacing: 14) {
            fact("person.2.fill", text("Everybody with the link can join. They see names, tours with their starting points and meeting points.",
                                       "Wer den Link hat, kann beitreten und sieht Namen, Touren mit Startpunkt und Treffpunkte."))
            fact("lock.fill", text("The outing is stored encrypted on Wanderful’s server so everybody sees the same plan.",
                                   "Der Ausflug liegt dafür verschlüsselt auf dem Server von Wanderful, damit alle denselben Plan sehen."))
            fact("iphone", text("Your packing list and your other tours stay on this iPhone.", "Deine Packliste und deine anderen Touren bleiben auf diesem iPhone."))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.inset, in: .rect(cornerRadius: 26, style: .continuous))
    }

    private func fact(_ symbol: String, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(theme.meadowText).frame(minWidth: 26).accessibilityHidden(true)
            Text(words).font(.subheadline).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func status(_ sharing: OutingSharing) -> some View {
        Text(link != nil
             ? text("The link works for 30 days. Whoever opens it can join with the Wanderful app.", "Der Link gilt 30 Tage. Wer ihn öffnet, kann mit der Wanderful-App mitplanen.")
             : sharing.isOwner ? text("Friends who are already in stay in.", "Wer schon dabei ist, bleibt dabei.")
             : text("Only the person who shared this outing can make a new link.", "Einen neuen Link kann nur die Person machen, die den Ausflug teilt."))
            .foregroundStyle(theme.inkSecondary)
        if sharing.isOwner, link != nil {
            VStack(spacing: 0) {
                action(text("Make a new link", "Neuen Link machen"), "arrow.triangle.2.circlepath", id: "outing.share.renew") { try await shared.link(for: id, .renew) }
                Divider().padding(.leading, 56)
                action(text("Turn the link off", "Link ausschalten"), "xmark.circle", id: "outing.share.off") { try await shared.endLink(for: id); return nil }
            }
            .background(theme.inset, in: .rect(cornerRadius: 26, style: .continuous))
            Text(text("The old link stops working in both cases.", "Der alte Link gilt dann nicht mehr.")).font(.footnote).foregroundStyle(theme.inkSecondary)
        }
    }

    private func action(_ title: String, _ symbol: String, id: String, _ work: @escaping () async throws -> URL?) -> some View {
        Button { run(work) } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(theme.meadowText).frame(minWidth: 26)
                Text(title).foregroundStyle(theme.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .disabled(isWorking)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder private func footer(_ outing: Outing?) -> some View {
        VStack(spacing: 10) {
            if let problem {
                Text(problem).font(.footnote).foregroundStyle(theme.changeText).multilineTextAlignment(.center).accessibilityIdentifier("outing.share.problem")
            }
            if let link, let outing {
                ShareLink(item: link, message: Text(verbatim: text("Plan with me: \(outing.title)", "Plan mit mir: \(outing.title)"))) {
                    Label(text("Send link", "Link schicken"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.sun)
                .accessibilityIdentifier("outing.share.send")
            } else if needsAccount == true {
                Text(text("Planning together needs a free account, so your friends find the same outing.",
                          "Zusammen planen geht mit einem kostenlosen Konto, damit alle denselben Ausflug finden."))
                    .font(.footnote).foregroundStyle(theme.inkSecondary).multilineTextAlignment(.center)
                OutingSignIn(shared: shared) {
                    needsAccount = false
                    if outing?.sharing != nil { await load() } else if !cleanName.isEmpty { run { try await shared.share(id, as: cleanName) } }
                }
            } else if outing?.sharing == nil || outing?.sharing?.isOwner == true {
                Button { run { outing?.sharing == nil ? try await shared.share(id, as: cleanName) : try await shared.link(for: id) } } label: {
                    if isWorking { ProgressView().tint(theme.onSun) } else { Text(text("Create link", "Link erstellen")) }
                }
                .buttonStyle(.sun)
                .disabled(isWorking || needsAccount == nil || (outing?.sharing == nil && cleanName.isEmpty))
                .accessibilityIdentifier("outing.share.create")
            }
        }
    }

    /// The link in use. Nothing new is made by looking at this page.
    private func load() async {
        guard appModel.outings.outing(id)?.sharing?.isInviting == true else { return }
        await work { try await shared.link(for: id) }
    }

    private func run(_ action: @escaping () async throws -> URL?) { Task { await work(action) } }

    private func work(_ action: () async throws -> URL?) async {
        guard !isWorking else { return }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            let hadLink = link != nil
            link = try await action()
            if link != nil, !hadLink { cheer += 1 }
        } catch {
            if error as? SharedOutingError == .signedOut { needsAccount = true }
            problem = OutingShareWords(language: languageController.language).message(for: error)
        }
    }
}

/// How sharing is going, only when there is something to know.
struct OutingSharingNotice: View {
    let id: UUID
    let shared: SharedOutingsModel
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var signsIn = false

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        if let notice = shared.notices[id] {
            let isLarge = dynamicTypeSize.isAccessibilitySize
            let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Image(systemName: symbol(notice)).font(.body.weight(.semibold)).foregroundStyle(theme.changeText).accessibilityHidden(true)
                Text(words(notice)).font(.subheadline).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                switch notice {
                case .signedOut: button(text("Sign in", "Anmelden")) { signsIn = true }
                case .offline, .notSaved: button(text("Try again", "Nochmal")) { Task { await shared.sync(id) } }
                case .ended: button("OK") { shared.dismissNotice(for: id) }
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .background(theme.panel, in: .rect(cornerRadius: 22, style: .continuous))
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("outing.notice")
            .sheet(isPresented: $signsIn) {
                VStack(spacing: 18) {
                    BuddyView(pose: .wave, motion: .lively).frame(width: 120, height: 128).accessibilityHidden(true)
                    Text(text("Sign in to keep planning together.", "Melde dich an, um weiter zusammen zu planen.")).font(.wanderfulCardTitle).multilineTextAlignment(.center)
                    OutingSignIn(shared: shared) { signsIn = false }
                }
                .foregroundStyle(theme.ink)
                .padding(24)
                .frame(maxHeight: .infinity)
                .background(theme.panel.ignoresSafeArea())
                .presentationDetents([.height(360), .large])
            }
        }
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(OutingPillStyle())
    }

    private func symbol(_ notice: SharedOutingsModel.Notice) -> String {
        switch notice {
        case .signedOut: "person.crop.circle.badge.exclamationmark"
        case .offline: "wifi.slash"
        case .notSaved: "exclamationmark.arrow.triangle.2.circlepath"
        case .ended: "person.2.slash"
        }
    }

    private func words(_ notice: SharedOutingsModel.Notice) -> String {
        switch notice {
        case .signedOut: text("Sign in to see what the others changed.", "Melde dich an, um zu sehen, was die anderen geändert haben.")
        case .offline: text("No connection. Your changes will be sent later.", "Keine Verbindung. Deine Änderungen kommen später an.")
        case .notSaved: text("The others don’t have your changes yet.", "Deine Änderungen sind noch nicht bei den anderen.")
        case .ended: text("This outing is no longer shared. This is your own copy.", "Dieser Ausflug wird nicht mehr geteilt. Das hier ist deine eigene Kopie.")
        }
    }
}

extension View {
    /// Pull to refresh, only where outings can be shared.
    @ViewBuilder func refreshesOutings(_ shared: SharedOutingsModel?, _ id: UUID? = nil) -> some View {
        if let shared {
            refreshable { if let id { await shared.sync(id) } else { await shared.refresh(isAsked: true) } }
        } else { self }
    }
}
