import SwiftUI

struct SuperwallOnboardingHost: View {
    private enum Phase {
        case preparing
        case native
        case recoveryRequired
    }

    @Environment(AppModel.self) private var appModel
    @Environment(TrailTheme.self) private var theme
    @Binding var isComplete: Bool
    @State private var phase: Phase = .preparing
    @State private var hasStarted = false
    @State private var nativeDraft: HikingOnboardingDraftV1?
    @State private var isPersistingNativeCompletion = false
    @State private var nativePersistenceTail: Task<Void, Never>?

    var body: some View {
        Group {
            switch phase {
            case .preparing:
                SuperwallOnboardingLoadingView()
            case .native:
                nativeOnboarding
            case .recoveryRequired:
                localRecoveryView
            }
        }
        .task {
            beginIfNeeded()
        }
    }

    private var nativeOnboarding: some View {
        let initialProfile = nativeDraft?.profile ?? HikingPreferenceProfileV1()
        let initialStep = nativeDraft.map {
            OnboardingProfileBridgeV1.step(from: $0.currentStepID)
        } ?? .welcome

        var initialDraft = OnboardingProfileBridgeV1.interfaceDraft(from: initialProfile)
        initialDraft.persona = TrailPersonaStore.load()

        return OnboardingView(
            isComplete: Binding(
                get: { isComplete },
                set: { requestedValue in
                    if !requestedValue { isComplete = false }
                    // A true value is accepted only after the local profile
                    // store confirms persistence in completeNativeOnboarding.
                }
            ),
            initialDraft: initialDraft,
            initialStep: initialStep,
            // nil unless accounts and Sign in with Apple are both enabled for the build.
            account: WanderfulAccountAccess.make(),
            onProgress: persistNativeProgress,
            onCompleteDraft: completeNativeOnboarding
        )
    }

    private var localRecoveryView: some View {
        OnboardingRecoveryView {
            Task { @MainActor in
                await appModel.discardUnreadableHikingProfileData()
                startNativeOnboarding()
            }
        }
    }

    private func persistNativeProgress(
        _ interfaceDraft: OnboardingView.Draft,
        _ step: OnboardingView.Step
    ) {
        guard !isPersistingNativeCompletion else { return }
        TrailPersonaStore.save(interfaceDraft.persona)
        let updatedDraft = OnboardingProfileBridgeV1.coreDraft(
            from: interfaceDraft,
            step: step,
            existing: nativeDraft
        )
        nativeDraft = updatedDraft
        let predecessor = nativePersistenceTail
        let persistence = Task { @MainActor in
            await predecessor?.value
            await appModel.saveHikingOnboardingProgress(updatedDraft)
        }
        nativePersistenceTail = persistence
    }

    private func completeNativeOnboarding(_ interfaceDraft: OnboardingView.Draft) {
        guard !isPersistingNativeCompletion else { return }
        TrailPersonaStore.save(interfaceDraft.persona)
        let completedDraft = OnboardingProfileBridgeV1.coreDraft(
            from: interfaceDraft,
            step: .firstRoute,
            existing: nativeDraft
        )
        nativeDraft = completedDraft
        isPersistingNativeCompletion = true
        let predecessor = nativePersistenceTail
        let persistence = Task { @MainActor in
            // Completion must observe every earlier progress write before it
            // saves the profile and deletes the resumable draft. Otherwise a
            // late progress task could recreate a stale draft after deletion.
            await predecessor?.value
            let didSave = await appModel.completeHikingOnboarding(completedDraft)
            isPersistingNativeCompletion = false
            if didSave {
                isComplete = true
            }
        }
        nativePersistenceTail = persistence
    }

    private func beginIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true

        // Crash recovery: the local profile may have been committed just
        // before the AppStorage completion bit was written. A loaded,
        // validated V1 profile is sufficient to finish that interrupted
        // transition without presenting onboarding twice.
        if let profile = appModel.hikingProfile,
           (try? HikingPreferenceProfileValidatorV1.canonicalized(profile)) != nil {
            isComplete = true
            return
        }
        if appModel.hikingProfileRecoveryRequired {
            phase = .recoveryRequired
            return
        }
        startNativeOnboarding()
    }

    private func startNativeOnboarding() {
        let initialDraft = appModel.hikingOnboardingDraft ?? HikingOnboardingDraftV1(
            currentStepID: OnboardingView.Step.welcome.rawValue
        )
        nativeDraft = initialDraft
        phase = .native
        if appModel.hikingOnboardingDraft == nil {
            let predecessor = nativePersistenceTail
            let persistence = Task { @MainActor in
                await predecessor?.value
                await appModel.saveHikingOnboardingProgress(initialDraft)
            }
            nativePersistenceTail = persistence
        }
    }
}

struct SuperwallOnboardingLoadingView: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.skyTop, theme.mint],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ContourLines()
                .stroke(.white.opacity(0.075), lineWidth: 1)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                WanderfulMascot().frame(width: 112, height: 136)

                VStack(spacing: 8) {
                    Text("Preparing your route setup")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(theme.ink)
                    Text("Opening local setup…")
                        .font(.subheadline)
                        .foregroundStyle(theme.inkSecondary)
                        .multilineTextAlignment(.center)
                }

                ProgressView()
                    .tint(theme.meadowText)
            }
            .padding(28)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preparing onboarding")
    }
}
