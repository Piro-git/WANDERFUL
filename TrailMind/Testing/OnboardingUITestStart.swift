#if DEBUG
import Foundation

/// UI-test only: `--trailmind-ui-onboarding-step <step>` opens onboarding on that
/// screen with sample answers, so every screen can be captured without tapping.
enum OnboardingUITestStart {
    static func step(arguments: [String] = ProcessInfo.processInfo.arguments) -> OnboardingView.Step {
        guard let index = arguments.firstIndex(of: "--trailmind-ui-onboarding-step"),
              arguments.indices.contains(index + 1) else { return .welcome }
        return OnboardingView.Step(rawValue: arguments[index + 1]) ?? .welcome
    }

    static func draft(for step: OnboardingView.Step) -> OnboardingView.Draft {
        guard step != .welcome else { return OnboardingView.Draft() }
        var draft = OnboardingView.Draft(
            comfortRange: .init(minimum: 8, maximum: 15, unit: .kilometers),
            requestedExperiences: [.viewpoints, .waterfalls]
        )
        draft.persona = TrailPersona(avatarID: "fuchs", displayName: "Alex", goals: [.weekendTours, .discoverNearby],
                                     experience: .regular, companions: [.dog])
        return draft
    }
}
#endif
