import SwiftUI
import UIKit

@Observable
final class TrailTheme {
    nonisolated deinit {} // Avoid the iOS 26.0–26.2 isolated deinit crash (swiftlang/swift#88036).

    // Text, icon, and line colors adapt independently from filled brand
    // surfaces. Keeping those roles separate prevents a dark-mode accent from
    // becoming an illegible button or hero background.
    let forest = TrailTheme.adaptive(
        light: UIColor(red: 0.07, green: 0.22, blue: 0.16, alpha: 1),
        dark: UIColor(red: 0.57, green: 0.82, blue: 0.68, alpha: 1),
        increasedContrastLight: UIColor(red: 0.02, green: 0.12, blue: 0.08, alpha: 1),
        increasedContrastDark: UIColor(red: 0.72, green: 0.95, blue: 0.80, alpha: 1)
    )
    let forestBright = TrailTheme.adaptive(
        light: UIColor(red: 0.10, green: 0.34, blue: 0.23, alpha: 1),
        dark: UIColor(red: 0.63, green: 0.86, blue: 0.72, alpha: 1),
        increasedContrastLight: UIColor(red: 0.04, green: 0.20, blue: 0.12, alpha: 1),
        increasedContrastDark: UIColor(red: 0.74, green: 0.97, blue: 0.83, alpha: 1)
    )
    let moss = TrailTheme.adaptive(
        light: UIColor(red: 0.31, green: 0.43, blue: 0.22, alpha: 1),
        dark: UIColor(red: 0.70, green: 0.82, blue: 0.56, alpha: 1),
        increasedContrastLight: UIColor(red: 0.20, green: 0.31, blue: 0.12, alpha: 1),
        increasedContrastDark: UIColor(red: 0.82, green: 0.93, blue: 0.68, alpha: 1)
    )
    let mossSoft = TrailTheme.adaptive(
        light: UIColor(red: 0.82, green: 0.87, blue: 0.72, alpha: 1),
        dark: UIColor(red: 0.16, green: 0.23, blue: 0.17, alpha: 1),
        increasedContrastLight: UIColor(red: 0.78, green: 0.84, blue: 0.66, alpha: 1),
        increasedContrastDark: UIColor(red: 0.20, green: 0.29, blue: 0.21, alpha: 1)
    )
    let sand = TrailTheme.adaptive(
        light: UIColor(red: 0.93, green: 0.89, blue: 0.79, alpha: 1),
        dark: UIColor(red: 0.25, green: 0.22, blue: 0.16, alpha: 1),
        increasedContrastLight: UIColor(red: 0.88, green: 0.80, blue: 0.64, alpha: 1),
        increasedContrastDark: UIColor(red: 0.32, green: 0.27, blue: 0.18, alpha: 1)
    )
    let warmWhite = TrailTheme.adaptive(
        light: UIColor(red: 0.97, green: 0.96, blue: 0.93, alpha: 1),
        dark: UIColor(red: 0.055, green: 0.075, blue: 0.061, alpha: 1),
        increasedContrastLight: UIColor(red: 0.99, green: 0.98, blue: 0.96, alpha: 1),
        increasedContrastDark: UIColor(red: 0.035, green: 0.045, blue: 0.038, alpha: 1)
    )
    let surface = TrailTheme.adaptive(
        light: .white,
        dark: UIColor(red: 0.10, green: 0.13, blue: 0.11, alpha: 1),
        increasedContrastLight: .white,
        increasedContrastDark: UIColor(red: 0.08, green: 0.10, blue: 0.085, alpha: 1)
    )
    let graphite = TrailTheme.adaptive(
        light: UIColor(red: 0.13, green: 0.15, blue: 0.14, alpha: 1),
        dark: UIColor(red: 0.94, green: 0.96, blue: 0.94, alpha: 1),
        increasedContrastLight: UIColor(red: 0.04, green: 0.05, blue: 0.045, alpha: 1),
        increasedContrastDark: .white
    )
    let secondaryText = TrailTheme.adaptive(
        light: UIColor(red: 0.36, green: 0.39, blue: 0.37, alpha: 1),
        dark: UIColor(red: 0.74, green: 0.78, blue: 0.75, alpha: 1),
        increasedContrastLight: UIColor(red: 0.25, green: 0.28, blue: 0.26, alpha: 1),
        increasedContrastDark: UIColor(red: 0.84, green: 0.88, blue: 0.85, alpha: 1)
    )
    let warning = TrailTheme.adaptive(
        light: UIColor(red: 0.63, green: 0.29, blue: 0.08, alpha: 1),
        dark: UIColor(red: 0.96, green: 0.67, blue: 0.38, alpha: 1),
        increasedContrastLight: UIColor(red: 0.50, green: 0.18, blue: 0.02, alpha: 1),
        increasedContrastDark: UIColor(red: 1.00, green: 0.78, blue: 0.50, alpha: 1)
    )

    let brandFill = TrailTheme.adaptive(
        light: UIColor(red: 0.07, green: 0.22, blue: 0.16, alpha: 1),
        dark: UIColor(red: 0.035, green: 0.15, blue: 0.10, alpha: 1),
        increasedContrastLight: UIColor(red: 0.035, green: 0.15, blue: 0.10, alpha: 1),
        increasedContrastDark: UIColor(red: 0.015, green: 0.09, blue: 0.055, alpha: 1)
    )
    let brandFillBright = TrailTheme.adaptive(
        light: UIColor(red: 0.10, green: 0.34, blue: 0.23, alpha: 1),
        dark: UIColor(red: 0.07, green: 0.27, blue: 0.18, alpha: 1),
        increasedContrastLight: UIColor(red: 0.055, green: 0.24, blue: 0.15, alpha: 1),
        increasedContrastDark: UIColor(red: 0.035, green: 0.18, blue: 0.11, alpha: 1)
    )
    let onBrandPrimary = TrailTheme.adaptive(
        light: .white,
        dark: .white,
        increasedContrastLight: .white,
        increasedContrastDark: .white
    )
    let onBrandSecondary = TrailTheme.adaptive(
        light: UIColor(red: 0.82, green: 0.88, blue: 0.84, alpha: 1),
        dark: UIColor(red: 0.82, green: 0.88, blue: 0.84, alpha: 1),
        increasedContrastLight: UIColor(red: 0.92, green: 0.96, blue: 0.93, alpha: 1),
        increasedContrastDark: UIColor(red: 0.92, green: 0.96, blue: 0.93, alpha: 1)
    )
    let onBrandAccent = TrailTheme.adaptive(
        light: UIColor(red: 0.93, green: 0.89, blue: 0.79, alpha: 1),
        dark: UIColor(red: 0.93, green: 0.89, blue: 0.79, alpha: 1),
        increasedContrastLight: UIColor(red: 0.98, green: 0.93, blue: 0.82, alpha: 1),
        increasedContrastDark: UIColor(red: 0.98, green: 0.93, blue: 0.82, alpha: 1)
    )
    let onBrandProgress = TrailTheme.adaptive(
        light: UIColor(red: 0.74, green: 0.86, blue: 0.63, alpha: 1),
        dark: UIColor(red: 0.74, green: 0.86, blue: 0.63, alpha: 1),
        increasedContrastLight: UIColor(red: 0.83, green: 0.96, blue: 0.72, alpha: 1),
        increasedContrastDark: UIColor(red: 0.83, green: 0.96, blue: 0.72, alpha: 1)
    )
    let onBrandAccentForeground = TrailTheme.adaptive(
        light: UIColor(red: 0.035, green: 0.15, blue: 0.10, alpha: 1),
        dark: UIColor(red: 0.035, green: 0.15, blue: 0.10, alpha: 1),
        increasedContrastLight: UIColor(red: 0.01, green: 0.08, blue: 0.04, alpha: 1),
        increasedContrastDark: UIColor(red: 0.01, green: 0.08, blue: 0.04, alpha: 1)
    )
    let onBrandProgressGlyph = TrailTheme.adaptive(
        light: UIColor(red: 0.035, green: 0.15, blue: 0.10, alpha: 1),
        dark: UIColor(red: 0.035, green: 0.15, blue: 0.10, alpha: 1),
        increasedContrastLight: UIColor(red: 0.01, green: 0.08, blue: 0.04, alpha: 1),
        increasedContrastDark: UIColor(red: 0.01, green: 0.08, blue: 0.04, alpha: 1)
    )
    let separator = TrailTheme.adaptive(
        light: UIColor(red: 0.07, green: 0.22, blue: 0.16, alpha: 0.10),
        dark: UIColor(white: 1, alpha: 0.14),
        increasedContrastLight: UIColor(red: 0.07, green: 0.22, blue: 0.16, alpha: 0.20),
        increasedContrastDark: UIColor(white: 1, alpha: 0.24)
    )
    let cardShadow = TrailTheme.adaptive(
        light: UIColor(red: 0.07, green: 0.22, blue: 0.16, alpha: 0.07),
        dark: UIColor(white: 0, alpha: 0.32),
        increasedContrastLight: UIColor(red: 0.07, green: 0.22, blue: 0.16, alpha: 0.12),
        increasedContrastDark: UIColor(white: 0, alpha: 0.42)
    )

    // MARK: Wanderful design language
    // Trail Buddy palette: ink outlines, a mint sky, a moss valley, and moss
    // for the one primary action per screen. White text on the valley colors
    // stays at or above 4.5:1 below the scene ground.
    let ink = TrailTheme.adaptive(
        light: TrailTheme.hex(0x1F2B25),
        dark: TrailTheme.hex(0xE3EEE7),
        increasedContrastLight: TrailTheme.hex(0x0E1712),
        increasedContrastDark: .white
    )
    let inkSecondary = TrailTheme.adaptive(
        light: TrailTheme.hex(0x56645C),
        dark: TrailTheme.hex(0xAEBDB4),
        increasedContrastLight: TrailTheme.hex(0x3A463F),
        increasedContrastDark: TrailTheme.hex(0xD3DED7)
    )
    let meadow = TrailTheme.adaptive(
        light: TrailTheme.hex(0x4F9A5B),
        dark: TrailTheme.hex(0x4F9A5B),
        increasedContrastLight: TrailTheme.hex(0x37783F),
        increasedContrastDark: TrailTheme.hex(0x37783F)
    )
    let meadowText = TrailTheme.adaptive(
        light: TrailTheme.hex(0x2F6E4C),
        dark: TrailTheme.hex(0x9FDCB2),
        increasedContrastLight: TrailTheme.hex(0x1D5236),
        increasedContrastDark: TrailTheme.hex(0xC2F0CF)
    )
    let mint = TrailTheme.adaptive(
        light: TrailTheme.hex(0xE2F3EA),
        dark: TrailTheme.hex(0x17241E),
        increasedContrastLight: TrailTheme.hex(0xF0FAF4),
        increasedContrastDark: TrailTheme.hex(0x0F1914)
    )
    let mintSelected = TrailTheme.adaptive(
        light: TrailTheme.hex(0xCDE9D8),
        dark: TrailTheme.hex(0x2A4437),
        increasedContrastLight: TrailTheme.hex(0xB9DEC8),
        increasedContrastDark: TrailTheme.hex(0x335244)
    )
    let skyTop = TrailTheme.adaptive(
        light: TrailTheme.hex(0xC4E8DB),
        dark: TrailTheme.hex(0x13271F),
        increasedContrastLight: TrailTheme.hex(0xC4E8DB),
        increasedContrastDark: TrailTheme.hex(0x0E1E18)
    )
    let skyBottom = TrailTheme.adaptive(
        light: TrailTheme.hex(0xE2F3EA),
        dark: TrailTheme.hex(0x1E3A30),
        increasedContrastLight: TrailTheme.hex(0xEAF7F0),
        increasedContrastDark: TrailTheme.hex(0x18302A)
    )
    /// Matches the ground of the home scene so the illustration flows into the page.
    let valleyTop = TrailTheme.adaptive(
        light: TrailTheme.hex(0x5C9E7B),
        dark: TrailTheme.hex(0x2F5C47),
        increasedContrastLight: TrailTheme.hex(0x5C9E7B),
        increasedContrastDark: TrailTheme.hex(0x2F5C47)
    )
    let valleyBottom = TrailTheme.adaptive(
        light: TrailTheme.hex(0x2C6849),
        dark: TrailTheme.hex(0x16302A),
        increasedContrastLight: TrailTheme.hex(0x1F5238),
        increasedContrastDark: TrailTheme.hex(0x0F2219)
    )
    let onValleyGlass = TrailTheme.adaptive(
        light: UIColor(white: 1, alpha: 0.13),
        dark: UIColor(white: 1, alpha: 0.08),
        increasedContrastLight: UIColor(white: 0, alpha: 0.22),
        increasedContrastDark: UIColor(white: 0, alpha: 0.3)
    )
    let cream = TrailTheme.adaptive(
        light: TrailTheme.hex(0xF4F1E6),
        dark: TrailTheme.hex(0x2C3A33),
        increasedContrastLight: TrailTheme.hex(0xFFFDF5),
        increasedContrastDark: TrailTheme.hex(0x22302A)
    )
    let field = TrailTheme.adaptive(
        light: TrailTheme.hex(0xF0F5F1),
        dark: TrailTheme.hex(0x22302A),
        increasedContrastLight: TrailTheme.hex(0xE6EEE8),
        increasedContrastDark: TrailTheme.hex(0x2A3A33)
    )
    let outline = TrailTheme.adaptive(
        light: UIColor(red: 0.12, green: 0.17, blue: 0.145, alpha: 0.82),
        dark: UIColor(white: 1, alpha: 0.16),
        increasedContrastLight: TrailTheme.hex(0x0E1712),
        increasedContrastDark: UIColor(white: 1, alpha: 0.5)
    )

    /// Numbered stop markers: berry distinguishes them from green endpoints.
    /// White numerals exceed 4.5:1 in both appearances, with a white map halo.
    let mapStop = TrailTheme.adaptive(
        light: TrailTheme.hex(0x733D68),
        dark: TrailTheme.hex(0x864F7B),
        increasedContrastLight: TrailTheme.hex(0x59274F),
        increasedContrastDark: TrailTheme.hex(0x59274F)
    )

    // MARK: Planning screens
    // One yellow action per screen, green for what is selected, orange only for
    // what is changing right now.
    let sun = TrailTheme.adaptive(
        light: TrailTheme.hex(0xFFD66B),
        dark: TrailTheme.hex(0xFFD66B),
        increasedContrastLight: TrailTheme.hex(0xFFE08C),
        increasedContrastDark: TrailTheme.hex(0xFFE08C)
    )
    let sunLip = TrailTheme.adaptive(
        light: TrailTheme.hex(0xDFA32C),
        dark: TrailTheme.hex(0xB9831B),
        increasedContrastLight: TrailTheme.hex(0x8A5E0C),
        increasedContrastDark: TrailTheme.hex(0xFFFFFF)
    )
    /// Text on yellow stays dark in both appearances.
    let onSun = TrailTheme.adaptive(
        light: TrailTheme.hex(0x1F2B25),
        dark: TrailTheme.hex(0x1F2B25),
        increasedContrastLight: TrailTheme.hex(0x0E1712),
        increasedContrastDark: TrailTheme.hex(0x0E1712)
    )
    let selection = TrailTheme.adaptive(
        light: TrailTheme.hex(0x2F6E4C),
        dark: TrailTheme.hex(0x37805A),
        increasedContrastLight: TrailTheme.hex(0x1D5236),
        increasedContrastDark: TrailTheme.hex(0x2A6546)
    )
    let change = TrailTheme.adaptive(
        light: TrailTheme.hex(0xD9673A),
        dark: TrailTheme.hex(0xF08A5D),
        increasedContrastLight: TrailTheme.hex(0xA8431B),
        increasedContrastDark: TrailTheme.hex(0xFFB08C)
    )
    /// Orange dark enough for small text.
    let changeText = TrailTheme.adaptive(
        light: TrailTheme.hex(0xA9481F),
        dark: TrailTheme.hex(0xF6A27C),
        increasedContrastLight: TrailTheme.hex(0x84300C),
        increasedContrastDark: TrailTheme.hex(0xFFC4A8)
    )
    /// The page behind cards.
    let meadowPage = TrailTheme.adaptive(
        light: TrailTheme.hex(0xF2F6F1),
        dark: TrailTheme.hex(0x0E1713),
        increasedContrastLight: TrailTheme.hex(0xF7FAF6),
        increasedContrastDark: TrailTheme.hex(0x080E0B)
    )
    /// Sheets and cards that float over a landscape or a map.
    let panel = TrailTheme.adaptive(
        light: .white,
        dark: TrailTheme.hex(0x18231D),
        increasedContrastLight: .white,
        increasedContrastDark: TrailTheme.hex(0x101914)
    )
    let inset = TrailTheme.adaptive(
        light: TrailTheme.hex(0xF2F6F1),
        dark: TrailTheme.hex(0x223029),
        increasedContrastLight: TrailTheme.hex(0xE8EFE8),
        increasedContrastDark: TrailTheme.hex(0x2A3A32)
    )
    let tileLine = TrailTheme.adaptive(
        light: TrailTheme.hex(0xDCE5DD),
        dark: TrailTheme.hex(0x35463D),
        increasedContrastLight: TrailTheme.hex(0x6B7B72),
        increasedContrastDark: TrailTheme.hex(0x9DB0A5)
    )
    let token = TrailTheme.adaptive(
        light: TrailTheme.hex(0xE0F2E6),
        dark: TrailTheme.hex(0x274435),
        increasedContrastLight: TrailTheme.hex(0xD2EBDB),
        increasedContrastDark: TrailTheme.hex(0x2F5240)
    )
    let onToken = TrailTheme.adaptive(
        light: TrailTheme.hex(0x1D5236),
        dark: TrailTheme.hex(0xB9E6C7),
        increasedContrastLight: TrailTheme.hex(0x0D3520),
        increasedContrastDark: TrailTheme.hex(0xDDF7E5)
    )
    let tokenLine = TrailTheme.adaptive(
        light: TrailTheme.hex(0x7CC08F),
        dark: TrailTheme.hex(0x5BA273),
        increasedContrastLight: TrailTheme.hex(0x2F6E4C),
        increasedContrastDark: TrailTheme.hex(0x9FDCB2)
    )
    /// Rain in the day bar and its text.
    let rainArea = TrailTheme.adaptive(
        light: TrailTheme.hex(0xCFE6F3),
        dark: TrailTheme.hex(0x27495C),
        increasedContrastLight: TrailTheme.hex(0xB5D8EC),
        increasedContrastDark: TrailTheme.hex(0x305A70)
    )
    let rainText = TrailTheme.adaptive(
        light: TrailTheme.hex(0x1F5D80),
        dark: TrailTheme.hex(0x9BD0EC),
        increasedContrastLight: TrailTheme.hex(0x0E4160),
        increasedContrastDark: TrailTheme.hex(0xC6E7F8)
    )

    private nonisolated static func hex(_ value: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    private nonisolated static func adaptive(
        light: UIColor,
        dark: UIColor,
        increasedContrastLight: UIColor,
        increasedContrastDark: UIColor
    ) -> Color {
        Color(
            uiColor: UIColor { traits in
                switch (traits.userInterfaceStyle, traits.accessibilityContrast) {
                case (.dark, .high): increasedContrastDark
                case (.dark, _): dark
                case (_, .high): increasedContrastLight
                default: light
                }
            }
        )
    }
}

enum TrailSpacing {
    static let page: CGFloat = 20
    static let section: CGFloat = 28
    static let card: CGFloat = 18
    static let radius: CGFloat = 26
    static let compactRadius: CGFloat = 18
}

extension Font {
    static let trailHero = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let trailTitle = Font.system(.title, design: .rounded, weight: .bold)
    static let trailSection = Font.system(.title3, design: .rounded, weight: .bold)
    static let wanderfulPrompt = Font.system(.title3, design: .rounded, weight: .heavy)
    static let wanderfulSection = Font.system(.headline, design: .rounded, weight: .heavy)
    static let wanderfulRowTitle = Font.system(.body, design: .rounded, weight: .bold)
    /// Titles and numbers on the planning screens.
    static let wanderfulQuestion = Font.system(.largeTitle, design: .rounded, weight: .heavy)
    static let wanderfulScreenTitle = Font.system(.title2, design: .rounded, weight: .heavy)
    static let wanderfulCardTitle = Font.system(.title3, design: .rounded, weight: .bold)
    static let wanderfulFigure = Font.system(.title2, design: .rounded, weight: .heavy)
    static let wanderfulAction = Font.system(.headline, design: .rounded, weight: .heavy)
    static let wanderfulTabLabel = Font.system(.caption2, design: .rounded, weight: .bold)
}

struct TrailCardModifier: ViewModifier {
    @Environment(TrailTheme.self) private var theme

    func body(content: Content) -> some View {
        content
            .padding(TrailSpacing.card)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: TrailSpacing.radius, style: .continuous))
            .shadow(color: theme.cardShadow, radius: 20, y: 8)
    }
}

extension View {
    func trailCard() -> some View {
        modifier(TrailCardModifier())
    }

    @ViewBuilder
    func trailGlass(cornerRadius: CGFloat = 24, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

struct ContourLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in 0..<7 {
            let y = rect.minY + CGFloat(index) * rect.height / 6
            path.move(to: CGPoint(x: rect.minX - 30, y: y))
            for step in 0...24 {
                let x = rect.minX + CGFloat(step) * (rect.width + 60) / 24 - 30
                let wave = sin(CGFloat(step) * 0.58 + CGFloat(index) * 0.85) * (10 + CGFloat(index % 3) * 4)
                path.addLine(to: CGPoint(x: x, y: y + wave))
            }
        }
        return path
    }
}

struct TrailBackground: View {
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        theme.warmWhite
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(theme.mossSoft.opacity(0.34))
                    .frame(width: 320, height: 320)
                    .blur(radius: 80)
                    .offset(x: 120, y: -110)
            }
            .ignoresSafeArea()
    }
}
