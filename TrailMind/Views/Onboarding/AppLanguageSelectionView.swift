import SwiftUI

struct AppLanguageSelectionView: View {
    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @State private var selectedLanguage: AppLanguage

    init(initialLanguage: AppLanguage = .systemDefault) {
        _selectedLanguage = State(initialValue: initialLanguage)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                WanderfulMascot().frame(width: 112, height: 136)
                    .padding(.top, 24)
                VStack(spacing: 12) {
                    Text("Choose your language")
                        .font(.trailTitle)
                        .foregroundStyle(theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("You can change this any time in Profile.")
                        .font(.subheadline)
                        .foregroundStyle(theme.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(24)
                .background(theme.surface, in: SpeechCardShape())
                .shadow(color: theme.cardShadow, radius: 14, y: 5)

                VStack(spacing: 12) {
                    languageButton(.german, subtitle: "Die App auf Deutsch nutzen")
                    languageButton(.english, subtitle: "Use the app in English")
                }
            }
            .padding(24)
        }
        .background(theme.mint)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Continue") {
                languageController.select(selectedLanguage)
            }
            .environment(\.locale, selectedLanguage.locale)
            .accessibilityIdentifier("languageSelection.continue")
            .padding(20)
            .background(theme.mint)
        }
        .onAppear { selectedLanguage = languageController.language }
    }

    private func languageButton(_ language: AppLanguage, subtitle: LocalizedStringKey) -> some View {
        Button {
            selectedLanguage = language
        } label: {
            HStack(spacing: 14) {
                Image(systemName: selectedLanguage == language ? "largecircle.fill.circle" : "circle")
                    .font(.title2)
                    .foregroundStyle(selectedLanguage == language ? theme.meadowText : theme.inkSecondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(language.displayName)
                        .font(.wanderfulRowTitle)
                        .foregroundStyle(theme.ink)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(theme.inkSecondary)
                }
                Spacer()
            }
            .padding(18)
            .background(selectedLanguage == language ? theme.mintSelected : theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(selectedLanguage == language ? theme.meadowText : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("languageSelection.\(language.rawValue)")
        .accessibilityAddTraits(selectedLanguage == language ? .isSelected : [])
    }
}
