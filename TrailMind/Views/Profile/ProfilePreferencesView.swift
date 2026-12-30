import SwiftUI

struct ProfilePreferencesView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppModel.self) private var appModel
    @Environment(PremiumAccessStore.self) private var premiumAccess
    @Environment(RouteAccessGate.self) private var routeAccess: RouteAccessGate?
    @Environment(AppLanguageController.self) private var languageController
    @AppStorage(OnlinePlanningConsent.storageKey) private var onlinePlanningConsentVersion = 0
    @State private var showsOnlinePlanningPermission = false
    @State private var isEditingTrailProfile = false
    @State private var isConfirmingReset = false
    @State private var isConfirmingDelete = false
    @State private var dressesBuddy = false
    private let publicLinks: WanderfulPublicLinks

    init(publicLinks: WanderfulPublicLinks = .current) {
        self.publicLinks = publicLinks
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    profileHeader
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    if let profile = appModel.hikingProfile {
                        HikingProfileSummaryView(profile: profile)

                        Button("Edit Trail Profile", systemImage: "slider.horizontal.3") {
                            isEditingTrailProfile = true
                        }
                        .accessibilityIdentifier("profile.trailProfile.edit")

                        Button("Reset answers", systemImage: "arrow.counterclockwise") {
                            isConfirmingReset = true
                        }
                        .accessibilityIdentifier("profile.trailProfile.reset")

                        Button("Delete Trail Profile", systemImage: "trash", role: .destructive) {
                            isConfirmingDelete = true
                        }
                        .accessibilityIdentifier("profile.trailProfile.delete")
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("No Trail Profile saved")
                                .font(.wanderfulRowTitle)
                                .foregroundStyle(theme.ink)
                            Text("Add only the defaults that make planning easier. You can leave every answer unknown.")
                                .font(.subheadline)
                                .foregroundStyle(theme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)

                        Button("Create Trail Profile", systemImage: "plus.circle.fill") {
                            isEditingTrailProfile = true
                        }
                        .accessibilityIdentifier("profile.trailProfile.create")
                    }

                    if let message = appModel.hikingProfileStatusMessage {
                        Label(message, systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(theme.inkSecondary)
                            .accessibilityIdentifier("profile.trailProfile.status")
                    }

                    if appModel.hikingProfileRecoveryRequired {
                        Button("Discard unreadable local record", systemImage: "trash") {
                            Task { await appModel.discardUnreadableHikingProfileData() }
                        }
                        .accessibilityIdentifier("profile.trailProfile.recover")
                    }
                } header: {
                    sectionHeader(
                        "Planning defaults",
                        accessibilityIdentifier: "profile.trailProfile.section"
                    )
                } footer: {
                    Text("Stored on this iPhone. Relevant defaults are included when you allow online route planning.")
                }

                if let account = WanderfulAccountAccess.make() {
                    Section {
                        NavigationLink("Account") {
                            AccountView(store: account.store, authenticator: account.authenticator)
                        }
                    } header: {
                        Text("Account")
                    } footer: {
                        Text("Saved routes and packing lists remain on this iPhone.")
                    }
                }

                if routeAccess?.isEnforced == true || premiumAccess.isAvailable {
                    Section {
                        if let routeAccess, routeAccess.isEnforced {
                            SuperwallSubscriptionControlsView(routeAccess: routeAccess)
                        } else {
                            PremiumSubscriptionControlsView()
                        }
                    } header: {
                        Text("Premium subscription")
                    } footer: {
                        Text("Purchases and subscription management are handled by Apple.")
                    }
                }

                Section {
                    Picker("App language", selection: languageBinding) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.displayName).tag(language)
                        }
                    }
                    .accessibilityIdentifier("profile.language")
                } header: {
                    Text("Language")
                } footer: {
                    Text("Changing the app language does not change your routes, packing lists, purchases, or the language of your own prompts.")
                }

                Section {
                    Toggle(onlinePlanningCopy.settingTitle, isOn: onlinePlanningBinding)
                        .accessibilityIdentifier("profile.onlinePlanning")
                } footer: {
                    Text(onlinePlanningCopy.settingFooter)
                }

                Section {
                    NavigationLink {
                        AboutInformationDestinationView(
                            title: "Privacy & data",
                            introduction: "What Wanderful handles today, and which controls stay with you.",
                            sections: [
                                AboutDestinationSection(
                                    title: "Data use",
                                    items: TrailMindAboutContent.dataFlowItems,
                                    footer: TrailMindAboutContent.dataFlowFooter
                                ),
                                AboutDestinationSection(
                                    title: "Your controls",
                                    items: TrailMindAboutContent.privacyControlItems,
                                    footer: nil
                                )
                            ],
                            externalLink: publicLinks.privacyPolicyURL(for: languageController.language).map {
                                AboutExternalLink(
                                    title: "Public privacy policy",
                                    detail: "Read Wanderful's published privacy policy.",
                                    destination: $0,
                                    accessibilityIdentifier: TrailMindAboutAccessibilityID.privacyPolicy
                                )
                            }
                        )
                    } label: {
                        destinationRow(
                            title: "Privacy & data",
                            detail: "Review current data use and local controls.",
                            symbol: "hand.raised.fill"
                        )
                    }
                    .accessibilityIdentifier(TrailMindAboutAccessibilityID.privacyAndData)

                    NavigationLink {
                        AboutInformationDestinationView(
                            title: "Help & safety",
                            introduction: "Planning help and the boundaries to review before every outdoor activity.",
                            sections: [
                                AboutDestinationSection(
                                    title: "Planning help",
                                    items: TrailMindAboutContent.helpItems,
                                    footer: nil
                                ),
                                AboutDestinationSection(
                                    title: "Safety boundary",
                                    items: TrailMindAboutContent.planningBoundaryItems,
                                    footer: nil
                                )
                            ],
                            externalLink: publicLinks.supportURL(for: languageController.language).map {
                                AboutExternalLink(
                                    title: "Support website",
                                    detail: "Open Wanderful's public support page.",
                                    destination: $0,
                                    accessibilityIdentifier: TrailMindAboutAccessibilityID.supportWebsite
                                )
                            }
                        )
                    } label: {
                        destinationRow(
                            title: "Help & safety",
                            detail: "Get planning help and review outdoor safety guidance.",
                            symbol: "lifepreserver.fill"
                        )
                    }
                    .accessibilityIdentifier(TrailMindAboutAccessibilityID.helpAndSafety)

                    if let termsURL = publicLinks.termsOfUse.url {
                        Link(destination: termsURL) {
                            destinationRow(
                                title: "Terms of Use",
                                detail: "Read Apple's standard license agreement (EULA).",
                                symbol: "doc.text.fill"
                            )
                        }
                        .accessibilityIdentifier("about.termsOfUse")
                    }
                } header: {
                    Text("Help & legal")
                } footer: {
                    Text("Manage what you share and find help with your next route.")
                }

                Section {
                    ForEach(TrailMindAboutContent.currentCapabilityItems) { item in
                        informationRow(item)
                    }
                } header: {
                    sectionHeader(
                        "Wanderful today",
                        accessibilityIdentifier: TrailMindAboutAccessibilityID.currentCapabilitiesSection
                    )
                }

                Section {
                    ForEach(TrailMindAboutContent.dataFlowItems) { item in
                        informationRow(item)
                    }
                } header: {
                    sectionHeader(
                        "Data & privacy",
                        accessibilityIdentifier: TrailMindAboutAccessibilityID.dataFlowSection
                    )
                } footer: {
                    Text(LocalizedStringKey(TrailMindAboutContent.dataFlowFooter))
                        .accessibilityIdentifier("about.data.footer")
                }

                Section {
                    ForEach(TrailMindAboutContent.planningBoundaryItems) { item in
                        informationRow(item)
                    }
                } header: {
                    sectionHeader(
                        "Planning boundary",
                        accessibilityIdentifier: TrailMindAboutAccessibilityID.planningBoundarySection
                    )
                }

                Section {
                    informationRow(TrailMindAboutContent.mapDisplayItem)
                    ForEach(TrailMindAboutContent.credits) { credit in
                        creditRow(credit)
                    }
                } header: {
                    sectionHeader(
                        "Providers & map data",
                        accessibilityIdentifier: TrailMindAboutAccessibilityID.creditsSection
                    )
                }
            }
            .wanderfulForm()
            .tint(theme.meadowText)
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $isEditingTrailProfile) {
                HikingProfileEditorView(
                    profile: appModel.hikingProfile ?? HikingPreferenceProfileV1()
                ) { profile in
                    await appModel.saveHikingProfileEdit(profile)
                }
            }
            .alert("Reset your answers?", isPresented: $isConfirmingReset) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) {
                    Task { await appModel.resetHikingProfile() }
                }
            } message: {
                Text("Your Trail Profile will stay available, but every planning preference will return to “Not set yet.”")
            }
            .alert("Delete your Trail Profile?", isPresented: $isConfirmingDelete) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    Task { await appModel.deleteHikingProfile() }
                }
            } message: {
                Text("This removes the local profile and its resumable draft from this iPhone. Remote sync is not active in V1. Your saved routes are not affected.")
            }
        }
        .sheet(isPresented: $showsOnlinePlanningPermission) {
            OnlinePlanningPermissionSheet(publicLinks: publicLinks)
        }
        .sheet(isPresented: $dressesBuddy) { BuddyWardrobeSheet() }
    }

    private var onlinePlanningCopy: OnlinePlanningConsentCopy {
        OnlinePlanningConsentCopy(language: languageController.language)
    }

    private var onlinePlanningBinding: Binding<Bool> {
        Binding(
            get: { OnlinePlanningConsent.isGranted(storedVersion: onlinePlanningConsentVersion) },
            set: { enabled in
                if enabled {
                    showsOnlinePlanningPermission = true
                } else {
                    onlinePlanningConsentVersion = 0
                }
            }
        )
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { languageController.language },
            set: { languageController.select($0) }
        )
    }

    /// The person's own Buddy, who can be dressed here.
    private var profileHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            WanderfulMascot(motion: .lively)
                .padding(.top, 14)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 196)
                .background { LandscapeView(landscape: .morning, ground: 172) }
                .clipShape(.rect(cornerRadius: TrailSpacing.radius, style: .continuous))
                .contentShape(.rect)
                .onTapGesture { dressesBuddy = true }
                .accessibilityHidden(true)
            Button("Dress your Buddy") { dressesBuddy = true }
                .buttonStyle(.quietLip)
                .accessibilityIdentifier("profile.buddy")
            Text("A focused planner for routed outdoor options.")
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .accessibilityLabel("Wanderful. A focused planner for routed outdoor options.")
                .accessibilityIdentifier(TrailMindAboutAccessibilityID.header)
        }
    }

    private func sectionHeader(
        _ title: LocalizedStringKey,
        accessibilityIdentifier: String
    ) -> some View {
        Text(title)
            .font(.wanderfulSection)
            .textCase(nil)
            .foregroundStyle(theme.ink)
            .accessibilityIdentifier(accessibilityIdentifier)
    }

    private func informationRow(_ item: TrailMindAboutItem) -> some View {
        rowContent(
            title: item.title,
            detail: item.detail,
            symbol: item.symbol
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(LocalizedStringKey(item.title))). \(Text(LocalizedStringKey(item.detail)))"))
        .accessibilityIdentifier(item.id)
    }

    private func destinationRow(
        title: String,
        detail: String,
        symbol: String
    ) -> some View {
        rowContent(title: title, detail: detail, symbol: symbol)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(Text(LocalizedStringKey(title))). \(Text(LocalizedStringKey(detail)))"))
            .accessibilityHint(Text("Opens \(Text(LocalizedStringKey(title)))"))
    }

    private func creditRow(_ credit: TrailMindAboutCredit) -> some View {
        Link(destination: credit.destination) {
            rowContent(
                title: credit.title,
                detail: credit.detail,
                symbol: credit.symbol,
                trailingSymbol: "arrow.up.right.square"
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(LocalizedStringKey(credit.title))). \(Text(LocalizedStringKey(credit.detail)))"))
        .accessibilityHint("Opens the provider's official attribution and licence information.")
        .accessibilityIdentifier(credit.id)
    }

    private func rowContent(
        title: String,
        detail: String,
        symbol: String,
        trailingSymbol: String? = nil
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            WanderfulSymbol(symbol: symbol)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.meadowText)
                .frame(width: 30, height: 30)
                .background(theme.mintSelected.opacity(0.58), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(title))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.ink)
                Text(LocalizedStringKey(detail))
                    .font(.caption)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.meadowText)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AboutDestinationSection {
    let title: String
    let items: [TrailMindAboutItem]
    let footer: String?
}

private struct AboutExternalLink {
    let title: String
    let detail: String
    let destination: URL
    let accessibilityIdentifier: String
}

private struct AboutInformationDestinationView: View {
    @Environment(TrailTheme.self) private var theme
    let title: String
    let introduction: String
    let sections: [AboutDestinationSection]
    let externalLink: AboutExternalLink?

    var body: some View {
        Form {
            Section {
                Text(LocalizedStringKey(introduction))
                    .font(.body)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 4)
            }

            if let externalLink {
                Section {
                    Link(destination: externalLink.destination) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "safari.fill")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(theme.meadowText)
                                .frame(width: 30, height: 30)
                                .background(theme.mintSelected.opacity(0.58), in: Circle())
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(LocalizedStringKey(externalLink.title))
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(theme.ink)
                                Text(LocalizedStringKey(externalLink.detail))
                                    .font(.caption)
                                    .foregroundStyle(theme.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(theme.meadowText)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 4)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(Text(LocalizedStringKey(externalLink.title))). \(Text(LocalizedStringKey(externalLink.detail)))"))
                    .accessibilityHint("Opens in your browser")
                    .accessibilityIdentifier(externalLink.accessibilityIdentifier)
                }
            }

            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                Section {
                    ForEach(section.items) { item in
                        informationRow(item)
                    }
                } header: {
                    Text(LocalizedStringKey(section.title))
                } footer: {
                    if let footer = section.footer {
                        Text(LocalizedStringKey(footer))
                    }
                }
            }
        }
        .wanderfulForm()
        .tint(theme.meadowText)
        .navigationTitle(Text(LocalizedStringKey(title)))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func informationRow(_ item: TrailMindAboutItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            WanderfulSymbol(symbol: item.symbol)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.meadowText)
                .frame(width: 30, height: 30)
                .background(theme.mintSelected.opacity(0.58), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(item.title))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.ink)
                Text(LocalizedStringKey(item.detail))
                    .font(.caption)
                    .foregroundStyle(theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(LocalizedStringKey(item.title))). \(Text(LocalizedStringKey(item.detail)))"))
        .accessibilityIdentifier(item.id)
    }
}
