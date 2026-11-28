#if DEBUG
import Foundation

/// UI-test and review only: opens onboarding on a given screen with sample answers,
/// so every screen can be captured without tapping through the flow.
enum OnboardingUITestStart {
    static func draft(for step: OnboardingView.Step) -> OnboardingView.Draft {
        guard step != .welcome else { return OnboardingView.Draft() }
        return OnboardingView.Draft(
            comfortRange: .init(minimum: 10, maximum: 15, unit: .kilometers),
            distanceKilometers: 12.5,
            requestedExperiences: [.viewpoints, .waterfalls],
            persona: TrailPersona(goals: [.weekendTours, .discoverNearby], experience: .regular, companions: [.dog])
        )
    }
}
#endif
