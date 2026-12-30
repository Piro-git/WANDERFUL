import SwiftUI

struct AppLanguageSelectionView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @State private var selectedLanguage: AppLanguage

    init(initialLanguage: AppLanguage = .systemDefault) {
        _selectedLanguage = State(initialValue: initialLanguage)
    }

    var body: some View {
        BuddyPage(pose: .wave) {
            Text("Choose your language")
                .font(.wanderfulCardTitle)
                .accessibilityAddTraits(.isHeader)
        } content: {
            VStack(spacing: 10) {
                languageButton(.german, subtitle: "Die App auf Deutsch nutzen")
                languageButton(.english, subtitle: "Use the app in English")
            }
            Text("You can change this any time in Profile.")
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Continue") { languageController.select(selectedLanguage) }
                .buttonStyle(.sun)
                .accessibilityIdentifier("languageSelection.continue")
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        // The page already speaks the chosen language.
        .environment(\.locale, selectedLanguage.locale)
        .onAppear { selectedLanguage = languageController.language }
    }

    private func languageButton(_ language: AppLanguage, subtitle: LocalizedStringKey) -> some View {
        let isSelected = selectedLanguage == language
        return Button { selectedLanguage = language } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.displayName).font(.wanderfulRowTitle)
                    Text(subtitle).font(.subheadline).foregroundStyle(isSelected ? theme.onToken.opacity(0.85) : theme.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                RoundCheck(isOn: isSelected)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .buttonStyle(LipTileStyle(isOn: isSelected))
        .accessibilityIdentifier("languageSelection.\(language.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    AppLanguageSelectionView()
        .environment(TrailTheme())
        .environment(AppLanguageController())
}
