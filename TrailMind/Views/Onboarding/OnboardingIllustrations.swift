import SwiftUI

// MARK: - Wanderful Onboarding Palette

/// Curated field-guide colors harmonized with `WanderfulSticker` and Trail Buddy.
/// Drawn artwork and icon badges keep fixed ink-and-fill colors on warm paper
/// medallions so illustrations stay crisp and joyful in both Light and Dark Mode.
enum OnboardingPalette {
    static let ink = Color(red: 0x1F / 255, green: 0x2B / 255, blue: 0x25 / 255)
    static let inkMuted = Color(red: 0x56 / 255, green: 0x64 / 255, blue: 0x5C / 255)
    static let paper = Color(red: 0xFB / 255, green: 0xF9 / 255, blue: 0xF3 / 255)
    static let cream = Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xE6 / 255)
    static let sun = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0x6B / 255)
    static let sunWash = Color(red: 0xFF / 255, green: 0xF2 / 255, blue: 0xC9 / 255)
    static let sand = Color(red: 0xE9 / 255, green: 0xD3 / 255, blue: 0xA6 / 255)
    static let sandWash = Color(red: 0xF7 / 255, green: 0xED / 255, blue: 0xDA / 255)
    static let mint = Color(red: 0xA6 / 255, green: 0xD3 / 255, blue: 0xBD / 255)
    static let mintWash = Color(red: 0xDB / 255, green: 0xF1 / 255, blue: 0xE5 / 255)
    static let meadow = Color(red: 0x7D / 255, green: 0xBB / 255, blue: 0x6A / 255)
    static let sageWash = Color(red: 0xE3 / 255, green: 0xF2 / 255, blue: 0xD9 / 255)
    static let valley = Color(red: 0x5C / 255, green: 0x9E / 255, blue: 0x7B / 255)
    static let forest = Color(red: 0x2F / 255, green: 0x6E / 255, blue: 0x4C / 255)
    static let sky = Color(red: 0x7E / 255, green: 0xC4 / 255, blue: 0xE0 / 255)
    static let skyWash = Color(red: 0xDE / 255, green: 0xF1 / 255, blue: 0xF9 / 255)
    static let lake = Color(red: 0x3E / 255, green: 0x98 / 255, blue: 0xB3 / 255)
    static let waterfall = Color(red: 0x52 / 255, green: 0xA9 / 255, blue: 0xD4 / 255)
    static let terracotta = Color(red: 0xC8 / 255, green: 0x68 / 255, blue: 0x3C / 255)
    static let terracottaWash = Color(red: 0xF9 / 255, green: 0xE5 / 255, blue: 0xD8 / 255)
    static let ember = Color(red: 0xE0 / 255, green: 0x70 / 255, blue: 0x3F / 255)
    static let emberWash = Color(red: 0xFC / 255, green: 0xE6 / 255, blue: 0xDB / 255)
    static let bark = Color(red: 0x78 / 255, green: 0x4F / 255, blue: 0x36 / 255)
    static let berry = Color(red: 0x8E / 255, green: 0x53 / 255, blue: 0x82 / 255)
    static let berryWash = Color(red: 0xF2 / 255, green: 0xE4 / 255, blue: 0xF0 / 255)
    static let slate = Color(red: 0x7E / 255, green: 0x8F / 255, blue: 0x89 / 255)
}

// MARK: - Sketched Icon Taxonomy

/// Every hand-sketched outdoor icon used across Wanderful onboarding.
/// Each icon pairs slightly organic fineliner strokes with its own natural
/// field-guide color wash so options stand out at a glance.
enum OnboardingSketchIcon: Hashable, Sendable {
    // Page 5 — Requested experiences ("Your taste")
    case viewpoints
    case forest
    case quietNature
    case waterfalls
    case peaks
    case lakes
    case huts
    case landmarks

    // Page 2 — Experience level
    case beginner
    case occasional
    case regular
    case veryActive

    // Page 3 — Comfort distance / time tiers
    case shortLoop
    case steadyRidge
    case grandTraverse
    case morningSun
    case middaySun
    case fullDayArc

    // Page 4 — Companions
    case solo
    case partner
    case kids
    case dog
    case friends

    // Pages 6, 8 & account — Trust, location & Apple sign-in benefits
    case trailMap
    case weatherSun
    case mountainSignpost
    case doorstepPin
    case privacyShield
    case compassDial
    case profileKey
    case faceIdPass

    init(experience: OnboardingView.Draft.RequestedExperience) {
        switch experience {
        case .viewpoints: self = .viewpoints
        case .forest: self = .forest
        case .quietNature: self = .quietNature
        case .waterfalls: self = .waterfalls
        case .peaks: self = .peaks
        case .lakes: self = .lakes
        case .huts: self = .huts
        case .landmarks: self = .landmarks
        }
    }

    init(level: TrailPersona.ExperienceLevel) {
        switch level {
        case .beginner: self = .beginner
        case .occasional: self = .occasional
        case .regular: self = .regular
        case .veryActive: self = .veryActive
        }
    }

    init(companion: TrailPersona.Companion) {
        switch companion {
        case .solo: self = .solo
        case .partner: self = .partner
        case .children: self = .kids
        case .dog: self = .dog
        case .group: self = .friends
        }
    }

    static func comfort(unit: OnboardingView.Draft.ComfortUnit, tier: Int) -> Self {
        switch unit {
        case .kilometers:
            switch tier {
            case 0: .shortLoop
            case 1: .steadyRidge
            default: .grandTraverse
            }
        case .hours:
            switch tier {
            case 0: .morningSun
            case 1: .middaySun
            default: .fullDayArc
            }
        }
    }

    /// Soft tinted medallion wash behind the ink sketch.
    var badgeWash: Color {
        switch self {
        case .viewpoints, .morningSun, .weatherSun, .profileKey: OnboardingPalette.sunWash
        case .forest, .beginner, .shortLoop: OnboardingPalette.mintWash
        case .quietNature, .steadyRidge: OnboardingPalette.sageWash
        case .waterfalls, .lakes, .middaySun, .compassDial, .faceIdPass: OnboardingPalette.skyWash
        case .peaks, .veryActive, .grandTraverse, .doorstepPin: OnboardingPalette.emberWash
        case .huts, .occasional, .solo, .dog: OnboardingPalette.terracottaWash
        case .landmarks: OnboardingPalette.berryWash
        case .regular, .fullDayArc, .trailMap, .mountainSignpost, .privacyShield: OnboardingPalette.sandWash
        case .partner, .kids, .friends: OnboardingPalette.sunWash
        }
    }

    /// Signature accent dot/chip color for profile stamps and highlights.
    var accentColor: Color {
        switch self {
        case .viewpoints, .morningSun, .weatherSun, .kids, .profileKey: OnboardingPalette.sun
        case .forest, .regular, .privacyShield: OnboardingPalette.forest
        case .quietNature, .beginner, .shortLoop, .steadyRidge: OnboardingPalette.meadow
        case .waterfalls: OnboardingPalette.waterfall
        case .lakes, .middaySun, .compassDial, .faceIdPass: OnboardingPalette.lake
        case .peaks, .veryActive, .grandTraverse, .emberAccent, .doorstepPin: OnboardingPalette.ember
        case .huts, .occasional, .solo, .dog: OnboardingPalette.terracotta
        case .landmarks: OnboardingPalette.berry
        case .partner, .friends, .fullDayArc, .trailMap, .mountainSignpost: OnboardingPalette.sand
        }
    }

    private static var emberAccent: Self { .peaks }
}

// MARK: - Hand-Sketched Medallion View

/// A warm, slightly hand-sketched Wanderful icon sitting inside an organic
/// tinted medallion with crisp ink framing.
struct OnboardingSketchBadge: View {
    let icon: OnboardingSketchIcon
    var size: CGFloat = 46
    var isSelected: Bool = false

    var body: some View {
        ZStack {
            // Soft off-center watercolor wash gives a gentle hand-tinted feel.
            Circle()
                .fill(isSelected ? OnboardingPalette.paper : icon.badgeWash)
                .overlay {
                    Circle()
                        .fill(icon.accentColor.opacity(isSelected ? 0.24 : 0.14))
                        .scaleEffect(0.84)
                        .offset(x: 2, y: 2)
                }
                .overlay {
                    Circle()
                        .strokeBorder(
                            OnboardingPalette.ink.opacity(isSelected ? 0.92 : 0.65),
                            lineWidth: isSelected ? 1.8 : 1.4
                        )
                }

            OnboardingSketchArtwork(icon: icon)
                .padding(size * 0.14)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Core hand-sketched Canvas drawings (normalized to a 36×36 sketchbook grid).
/// Uses gentle quadratic curves, slightly imperfect double-accent ticks, and
/// harmonized flat nature fills — drawn like a friendly field notebook, never messy.
struct OnboardingSketchArtwork: View {
    let icon: OnboardingSketchIcon

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height) / 36
            let ox = (size.width - 36 * s) / 2
            let oy = (size.height - 36 * s) / 2
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: ox + x * s, y: oy + y * s)
            }
            let ink = StrokeStyle(lineWidth: max(1.3, 1.75 * s), lineCap: .round, lineJoin: .round)
            let fine = StrokeStyle(lineWidth: max(0.95, 1.2 * s), lineCap: .round, lineJoin: .round)
            let inkColor = OnboardingPalette.ink

            switch icon {
            case .viewpoints:
                // Warm sun peeking over layered sketched alpine hills + two tiny birds
                let sun = Path(ellipseIn: CGRect(x: ox + 21.5 * s, y: oy + 5.5 * s, width: 8.2 * s, height: 8.2 * s))
                context.fill(sun, with: .color(OnboardingPalette.sun))
                context.stroke(sun, with: .color(inkColor), style: fine)
                // Sun rays (hand-drawn ticks)
                var rays = Path()
                rays.move(to: p(25.6, 3.2)); rays.addLine(to: p(25.6, 1.6))
                rays.move(to: p(30.8, 5.4)); rays.addLine(to: p(32.2, 4.1))
                rays.move(to: p(32.1, 10.2)); rays.addLine(to: p(33.7, 10.4))
                context.stroke(rays, with: .color(inkColor), style: fine)

                // Back hill (soft sky-mint ridge)
                var back = Path()
                back.move(to: p(3, 27))
                back.addQuadCurve(to: p(14, 13.5), control: p(8.5, 18))
                back.addQuadCurve(to: p(24.5, 22), control: p(19, 17.5))
                back.addQuadCurve(to: p(33, 17.5), control: p(28.5, 18.5))
                back.addLine(to: p(33, 29)); back.addLine(to: p(3, 29)); back.closeSubpath()
                context.fill(back, with: .color(OnboardingPalette.mint))
                context.stroke(back, with: .color(inkColor), style: ink)

                // Snow cap & sketch hatching on main ridge
                var cap = Path()
                cap.move(to: p(10.8, 17.4))
                cap.addLine(to: p(14, 13.5))
                cap.addLine(to: p(17.5, 17.3))
                cap.addLine(to: p(15.2, 16.4))
                cap.addLine(to: p(13.6, 18.0))
                cap.closeSubpath()
                context.fill(cap, with: .color(.white))
                context.stroke(cap, with: .color(inkColor), style: fine)

                // Foreground meadow slope
                var meadow = Path()
                meadow.move(to: p(2.5, 29))
                meadow.addQuadCurve(to: p(33.5, 28.5), control: p(18, 22.5))
                meadow.addLine(to: p(33.5, 31.5))
                meadow.addLine(to: p(2.5, 31.5))
                meadow.closeSubpath()
                context.fill(meadow, with: .color(OnboardingPalette.valley))
                context.stroke(meadow, with: .color(inkColor), style: ink)

                // Tiny sketched birds in sky
                var birds = Path()
                birds.move(to: p(6.2, 9.6)); birds.addQuadCurve(to: p(8.6, 8.7), control: p(7.4, 7.6))
                birds.addQuadCurve(to: p(11, 9.4), control: p(9.7, 7.6))
                birds.move(to: p(12.2, 6.8)); birds.addQuadCurve(to: p(14, 6.2), control: p(13.1, 5.4))
                birds.addQuadCurve(to: p(15.8, 6.7), control: p(14.9, 5.5))
                context.stroke(birds, with: .color(inkColor), style: fine)

            case .forest:
                // Ground moss mound
                var ground = Path()
                ground.move(to: p(4, 30.5))
                ground.addQuadCurve(to: p(32, 30.2), control: p(18, 27.6))
                context.stroke(ground, with: .color(inkColor), style: ink)

                // Left companion fir (bright meadow green, slightly leaning)
                let leftTrunk = Path(roundedRect: CGRect(x: ox + 9.4 * s, y: oy + 24.5 * s, width: 2.6 * s, height: 5.5 * s), cornerRadius: 0.8 * s)
                context.fill(leftTrunk, with: .color(OnboardingPalette.bark))
                context.stroke(leftTrunk, with: .color(inkColor), style: fine)
                var leftCrown = Path()
                leftCrown.move(to: p(10.8, 9.2))
                leftCrown.addQuadCurve(to: p(16.6, 18.6), control: p(14.5, 13.8))
                leftCrown.addLine(to: p(13.8, 18.0))
                leftCrown.addQuadCurve(to: p(17.6, 25.4), control: p(16.4, 21.5))
                leftCrown.addLine(to: p(4.4, 25.6))
                leftCrown.addQuadCurve(to: p(7.8, 18.2), control: p(5.6, 21.6))
                leftCrown.addLine(to: p(5.4, 18.7))
                leftCrown.addQuadCurve(to: p(10.8, 9.2), control: p(7.8, 13.6))
                leftCrown.closeSubpath()
                context.fill(leftCrown, with: .color(OnboardingPalette.meadow))
                context.stroke(leftCrown, with: .color(inkColor), style: ink)

                // Right taller pine (deep forest green)
                let rightTrunk = Path(roundedRect: CGRect(x: ox + 22.8 * s, y: oy + 23.8 * s, width: 3.0 * s, height: 6.4 * s), cornerRadius: 0.8 * s)
                context.fill(rightTrunk, with: .color(OnboardingPalette.bark))
                context.stroke(rightTrunk, with: .color(inkColor), style: fine)
                var rightCrown = Path()
                rightCrown.move(to: p(24.2, 4.8))
                rightCrown.addQuadCurve(to: p(30.4, 14.5), control: p(28.0, 9.2))
                rightCrown.addLine(to: p(27.2, 13.8))
                rightCrown.addQuadCurve(to: p(31.8, 24.4), control: p(30.2, 19.2))
                rightCrown.addLine(to: p(16.8, 24.6))
                rightCrown.addQuadCurve(to: p(21.1, 14.0), control: p(18.6, 19.2))
                rightCrown.addLine(to: p(18.3, 14.6))
                rightCrown.addQuadCurve(to: p(24.2, 4.8), control: p(20.6, 9.5))
                rightCrown.closeSubpath()
                context.fill(rightCrown, with: .color(OnboardingPalette.forest))
                context.stroke(rightCrown, with: .color(inkColor), style: ink)

                // Sketchy pine needle ticks
                var needles = Path()
                needles.move(to: p(24.2, 11.2)); needles.addLine(to: p(24.2, 21.0))
                needles.move(to: p(24.2, 15.2)); needles.addLine(to: p(26.8, 17.6))
                needles.move(to: p(24.2, 17.8)); needles.addLine(to: p(21.4, 20.0))
                context.stroke(needles, with: .color(OnboardingPalette.mint.opacity(0.85)), style: fine)

            case .quietNature:
                // Hand-sketched botanical leaf/fern + gentle breeze curl
                var leaf = Path()
                leaf.move(to: p(7.5, 29.2))
                leaf.addQuadCurve(to: p(26.5, 7.5), control: p(10.0, 10.5))
                leaf.addQuadCurve(to: p(7.5, 29.2), control: p(26.8, 24.8))
                leaf.closeSubpath()
                context.fill(leaf, with: .color(OnboardingPalette.meadow))
                context.stroke(leaf, with: .color(inkColor), style: ink)

                // Curved stem & hand-drawn veins
                var veins = Path()
                veins.move(to: p(5.5, 31.0))
                veins.addQuadCurve(to: p(23.5, 11.2), control: p(14.5, 20.2))
                veins.move(to: p(12.2, 23.6)); veins.addLine(to: p(11.4, 18.2))
                veins.move(to: p(15.6, 20.0)); veins.addLine(to: p(14.9, 14.8))
                veins.move(to: p(14.5, 21.4)); veins.addLine(to: p(19.6, 20.8))
                veins.move(to: p(17.8, 17.6)); veins.addLine(to: p(22.2, 17.2))
                context.stroke(veins, with: .color(inkColor), style: fine)

                // Soft breeze curl top-left & tiny floating leaf dot
                var breeze = Path()
                breeze.move(to: p(5.5, 11.4))
                breeze.addQuadCurve(to: p(12.8, 9.0), control: p(9.2, 11.6))
                breeze.addQuadCurve(to: p(10.6, 6.2), control: p(13.6, 6.6))
                breeze.move(to: p(22.5, 28.8))
                breeze.addQuadCurve(to: p(30.5, 26.8), control: p(26.5, 29.4))
                breeze.addQuadCurve(to: p(28.8, 24.2), control: p(31.2, 24.8))
                context.stroke(breeze, with: .color(OnboardingPalette.forest), style: fine)

            case .waterfalls:
                // Left rocky cliff ledge
                var cliff = Path()
                cliff.move(to: p(4, 9.5))
                cliff.addLine(to: p(14.2, 9.0))
                cliff.addQuadCurve(to: p(15.2, 26.2), control: p(13.4, 17.5))
                cliff.addLine(to: p(4, 26.2))
                cliff.closeSubpath()
                context.fill(cliff, with: .color(OnboardingPalette.slate))
                context.stroke(cliff, with: .color(inkColor), style: ink)

                // Tiny green tuft on top of cliff
                var moss = Path()
                moss.move(to: p(4.2, 9.5))
                moss.addQuadCurve(to: p(13.8, 9.0), control: p(9.0, 5.4))
                moss.closeSubpath()
                context.fill(moss, with: .color(OnboardingPalette.meadow))
                context.stroke(moss, with: .color(inkColor), style: fine)

                // Cascading water ribbon
                var fall = Path()
                fall.move(to: p(13.6, 9.6))
                fall.addQuadCurve(to: p(24.4, 11.8), control: p(19.5, 8.6))
                fall.addQuadCurve(to: p(26.8, 26.8), control: p(25.2, 19.2))
                fall.addLine(to: p(15.2, 26.8))
                fall.addQuadCurve(to: p(14.0, 12.0), control: p(15.4, 19.0))
                fall.closeSubpath()
                context.fill(fall, with: .color(OnboardingPalette.waterfall))
                context.stroke(fall, with: .color(inkColor), style: ink)

                // White sketch motion lines inside cascade
                var streaks = Path()
                streaks.move(to: p(18.0, 13.0)); streaks.addQuadCurve(to: p(18.4, 23.2), control: p(17.6, 18.2))
                streaks.move(to: p(21.6, 14.5)); streaks.addQuadCurve(to: p(22.4, 23.8), control: p(21.8, 19.0))
                context.stroke(streaks, with: .color(.white.opacity(0.9)), style: fine)

                // Rippling plunge pool & splash droplets
                var pool = Path()
                pool.move(to: p(6.5, 29.0))
                pool.addQuadCurve(to: p(14.5, 28.0), control: p(10.5, 26.8))
                pool.addQuadCurve(to: p(22.5, 29.2), control: p(18.5, 30.4))
                pool.addQuadCurve(to: p(31.2, 28.2), control: p(27.0, 27.0))
                context.stroke(pool, with: .color(OnboardingPalette.lake), style: ink)

                // Tiny splash arcs
                var splash = Path()
                splash.move(to: p(28.5, 24.4)); splash.addQuadCurve(to: p(31.2, 22.8), control: p(29.8, 22.4))
                splash.move(to: p(12.2, 29.8)); splash.addQuadCurve(to: p(25.0, 31.2), control: p(18.5, 32.6))
                context.stroke(splash, with: .color(inkColor), style: fine)

            case .peaks:
                // Dramatic twin craggy alpine peak with snow + fluttering ember flag
                var mountain = Path()
                mountain.move(to: p(3.5, 30.2))
                mountain.addLine(to: p(11.6, 18.0))
                mountain.addLine(to: p(15.2, 21.4))
                mountain.addLine(to: p(20.6, 9.8))
                mountain.addLine(to: p(32.5, 30.2))
                mountain.closeSubpath()
                context.fill(mountain, with: .color(OnboardingPalette.mint))
                context.stroke(mountain, with: .color(inkColor), style: ink)

                // Snow cap on main summit
                var snow = Path()
                snow.move(to: p(17.5, 16.4))
                snow.addLine(to: p(20.6, 9.8))
                snow.addLine(to: p(24.8, 16.8))
                snow.addLine(to: p(22.2, 15.2))
                snow.addLine(to: p(20.2, 17.2))
                snow.closeSubpath()
                context.fill(snow, with: .color(.white))
                context.stroke(snow, with: .color(inkColor), style: fine)

                // Sketchy ridge shadow ticks
                var shade = Path()
                shade.move(to: p(20.6, 17.4)); shade.addLine(to: p(22.5, 26.5))
                shade.move(to: p(23.5, 21.8)); shade.addLine(to: p(26.5, 24.0))
                context.stroke(shade, with: .color(inkColor.opacity(0.6)), style: fine)

                // Summit flagpole + fluttering ember flag
                var pole = Path()
                pole.move(to: p(20.6, 9.8)); pole.addLine(to: p(20.6, 3.0))
                context.stroke(pole, with: .color(inkColor), style: ink)

                var flag = Path()
                flag.move(to: p(20.6, 3.2))
                flag.addQuadCurve(to: p(29.8, 4.4), control: p(25.2, 2.0))
                flag.addLine(to: p(27.6, 6.4))
                flag.addLine(to: p(29.6, 8.6))
                flag.addQuadCurve(to: p(20.6, 8.2), control: p(25.2, 7.6))
                flag.closeSubpath()
                context.fill(flag, with: .color(OnboardingPalette.ember))
                context.stroke(flag, with: .color(inkColor), style: fine)

            case .lakes:
                // Distant soft alpine ridge behind lake
                var ridge = Path()
                ridge.move(to: p(3.5, 18.8))
                ridge.addQuadCurve(to: p(14.8, 10.6), control: p(9.0, 12.2))
                ridge.addQuadCurve(to: p(24.5, 16.2), control: p(19.6, 11.4))
                ridge.addQuadCurve(to: p(32.5, 13.8), control: p(28.5, 12.2))
                ridge.addLine(to: p(32.5, 20.5))
                ridge.addLine(to: p(3.5, 20.5))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(OnboardingPalette.mint))
                context.stroke(ridge, with: .color(inkColor), style: ink)

                // Serene teal lake oval
                let lakeRect = CGRect(x: ox + 3.2 * s, y: oy + 18.6 * s, width: 29.6 * s, height: 12.4 * s)
                let lakePath = Path(ellipseIn: lakeRect)
                context.fill(lakePath, with: .color(OnboardingPalette.lake))
                context.stroke(lakePath, with: .color(inkColor), style: ink)

                // Shimmering white water ripples
                var ripples = Path()
                ripples.move(to: p(9.5, 23.0)); ripples.addQuadCurve(to: p(18.5, 23.0), control: p(14.0, 21.8))
                ripples.move(to: p(16.5, 26.8)); ripples.addQuadCurve(to: p(26.5, 26.8), control: p(21.5, 25.6))
                ripples.move(to: p(10.5, 28.0)); ripples.addLine(to: p(13.8, 28.0))
                context.stroke(ripples, with: .color(.white.opacity(0.92)), style: fine)

                // Cute tiny pine on the right bank
                var miniPine = Path()
                miniPine.move(to: p(29.2, 8.8)); miniPine.addLine(to: p(32.6, 16.6)); miniPine.addLine(to: p(25.8, 16.6)); miniPine.closeSubpath()
                context.fill(miniPine, with: .color(OnboardingPalette.forest))
                context.stroke(miniPine, with: .color(inkColor), style: fine)

            case .huts:
                // Cozy hand-drawn mountain cabin with glowing sun window & smoke curl
                // Stone chimney
                let chimney = Path(roundedRect: CGRect(x: ox + 23.5 * s, y: oy + 8.0 * s, width: 4.2 * s, height: 8.5 * s), cornerRadius: 1 * s)
                context.fill(chimney, with: .color(OnboardingPalette.slate))
                context.stroke(chimney, with: .color(inkColor), style: fine)

                // Curly chimney smoke
                var smoke = Path()
                smoke.move(to: p(25.6, 7.2))
                smoke.addQuadCurve(to: p(28.0, 4.4), control: p(24.0, 5.2))
                smoke.addQuadCurve(to: p(29.8, 2.4), control: p(30.4, 3.6))
                context.stroke(smoke, with: .color(inkColor.opacity(0.65)), style: fine)

                // Cabin walls
                let wall = Path(roundedRect: CGRect(x: ox + 7.5 * s, y: oy + 16.8 * s, width: 21.0 * s, height: 13.4 * s), cornerRadius: 1.5 * s)
                context.fill(wall, with: .color(OnboardingPalette.sand))
                context.stroke(wall, with: .color(inkColor), style: ink)

                // Overhanging terracotta roof
                var roof = Path()
                roof.move(to: p(3.8, 18.4))
                roof.addLine(to: p(18.0, 7.6))
                roof.addLine(to: p(32.2, 18.4))
                roof.addLine(to: p(29.4, 19.6))
                roof.addLine(to: p(18.0, 11.2))
                roof.addLine(to: p(6.6, 19.6))
                roof.closeSubpath()
                context.fill(roof, with: .color(OnboardingPalette.terracotta))
                context.stroke(roof, with: .color(inkColor), style: ink)

                // Timber door
                let door = Path(roundedRect: CGRect(x: ox + 11.0 * s, y: oy + 21.6 * s, width: 5.8 * s, height: 8.6 * s), cornerRadius: 1.2 * s)
                context.fill(door, with: .color(OnboardingPalette.bark))
                context.stroke(door, with: .color(inkColor), style: fine)

                // Warm glowing window
                let window = Path(roundedRect: CGRect(x: ox + 19.8 * s, y: oy + 20.6 * s, width: 5.8 * s, height: 5.4 * s), cornerRadius: 1.0 * s)
                context.fill(window, with: .color(OnboardingPalette.sun))
                context.stroke(window, with: .color(inkColor), style: fine)
                var panes = Path()
                panes.move(to: p(22.7, 20.6)); panes.addLine(to: p(22.7, 26.0))
                panes.move(to: p(19.8, 23.3)); panes.addLine(to: p(25.6, 23.3))
                context.stroke(panes, with: .color(inkColor), style: fine)

            case .landmarks:
                // Sketched historic lookout castle tower with crenellations & berry pennant
                var hill = Path()
                hill.move(to: p(4, 31))
                hill.addQuadCurve(to: p(32, 31), control: p(18, 25.5))
                hill.closeSubpath()
                context.fill(hill, with: .color(OnboardingPalette.meadow))
                context.stroke(hill, with: .color(inkColor), style: ink)

                // Stone tower body
                var tower = Path()
                tower.move(to: p(11.4, 28.4))
                tower.addLine(to: p(12.2, 13.6))
                tower.addLine(to: p(10.4, 13.6))
                tower.addLine(to: p(10.4, 9.6))
                tower.addLine(to: p(13.6, 9.6))
                tower.addLine(to: p(13.6, 11.8))
                tower.addLine(to: p(16.4, 11.8))
                tower.addLine(to: p(16.4, 9.6))
                tower.addLine(to: p(19.6, 9.6))
                tower.addLine(to: p(19.6, 11.8))
                tower.addLine(to: p(22.4, 11.8))
                tower.addLine(to: p(22.4, 9.6))
                tower.addLine(to: p(25.6, 9.6))
                tower.addLine(to: p(25.6, 13.6))
                tower.addLine(to: p(23.8, 13.6))
                tower.addLine(to: p(24.6, 28.4))
                tower.closeSubpath()
                context.fill(tower, with: .color(OnboardingPalette.sand))
                context.stroke(tower, with: .color(inkColor), style: ink)

                // Arched gate
                var arch = Path()
                arch.move(to: p(15.2, 28.4))
                arch.addLine(to: p(15.2, 22.8))
                arch.addQuadCurve(to: p(20.8, 22.8), control: p(18.0, 19.6))
                arch.addLine(to: p(20.8, 28.4))
                arch.closeSubpath()
                context.fill(arch, with: .color(OnboardingPalette.bark))
                context.stroke(arch, with: .color(inkColor), style: fine)

                // Pennant on top
                var mast = Path()
                mast.move(to: p(18.0, 9.6)); mast.addLine(to: p(18.0, 3.2))
                context.stroke(mast, with: .color(inkColor), style: fine)
                var pennant = Path()
                pennant.move(to: p(18.0, 3.4)); pennant.addLine(to: p(26.2, 5.4)); pennant.addLine(to: p(18.0, 7.6)); pennant.closeSubpath()
                context.fill(pennant, with: .color(OnboardingPalette.berry))
                context.stroke(pennant, with: .color(inkColor), style: fine)

                // Sketchy masonry stone ticks
                var stones = Path()
                stones.move(to: p(13.8, 16.4)); stones.addLine(to: p(16.6, 16.4))
                stones.move(to: p(19.6, 18.2)); stones.addLine(to: p(22.2, 18.2))
                context.stroke(stones, with: .color(inkColor.opacity(0.6)), style: fine)

            case .beginner:
                // Fresh sprouting trail seedling on a warm sand path
                var pathMound = Path()
                pathMound.move(to: p(5.5, 29.5))
                pathMound.addQuadCurve(to: p(30.5, 29.5), control: p(18.0, 24.0))
                pathMound.closeSubpath()
                context.fill(pathMound, with: .color(OnboardingPalette.sand))
                context.stroke(pathMound, with: .color(inkColor), style: ink)

                var stem = Path()
                stem.move(to: p(18.0, 26.8))
                stem.addQuadCurve(to: p(18.4, 14.5), control: p(17.2, 20.5))
                context.stroke(stem, with: .color(inkColor), style: ink)

                var leftLeaf = Path()
                leftLeaf.move(to: p(18.0, 18.5))
                leftLeaf.addQuadCurve(to: p(7.6, 11.4), control: p(11.8, 11.0))
                leftLeaf.addQuadCurve(to: p(18.0, 18.5), control: p(10.0, 19.6))
                leftLeaf.closeSubpath()
                context.fill(leftLeaf, with: .color(OnboardingPalette.meadow))
                context.stroke(leftLeaf, with: .color(inkColor), style: ink)

                var rightLeaf = Path()
                rightLeaf.move(to: p(18.4, 16.0))
                rightLeaf.addQuadCurve(to: p(28.6, 9.6), control: p(24.4, 8.8))
                rightLeaf.addQuadCurve(to: p(18.4, 16.0), control: p(26.6, 17.8))
                rightLeaf.closeSubpath()
                context.fill(rightLeaf, with: .color(OnboardingPalette.valley))
                context.stroke(rightLeaf, with: .color(inkColor), style: ink)

            case .occasional:
                // Friendly hand-sketched hiking boot with laces & sunny trail spark
                var boot = Path()
                boot.move(to: p(10.0, 7.4))
                boot.addLine(to: p(17.8, 7.4))
                boot.addLine(to: p(18.4, 17.8))
                boot.addQuadCurve(to: p(28.8, 22.0), control: p(25.0, 18.2))
                boot.addQuadCurve(to: p(29.4, 26.2), control: p(30.4, 24.4))
                boot.addLine(to: p(7.4, 26.2))
                boot.addLine(to: p(7.8, 19.4))
                boot.addQuadCurve(to: p(10.0, 7.4), control: p(9.6, 14.0))
                boot.closeSubpath()
                context.fill(boot, with: .color(OnboardingPalette.terracotta))
                context.stroke(boot, with: .color(inkColor), style: ink)

                let sole = Path(roundedRect: CGRect(x: ox + 7.2 * s, y: oy + 26.2 * s, width: 22.4 * s, height: 3.6 * s), cornerRadius: 1.4 * s)
                context.fill(sole, with: .color(OnboardingPalette.ink))

                var laces = Path()
                laces.move(to: p(14.8, 12.2)); laces.addLine(to: p(18.2, 12.2))
                laces.move(to: p(15.2, 15.6)); laces.addLine(to: p(18.4, 15.6))
                context.stroke(laces, with: .color(OnboardingPalette.cream), style: fine)

                let sun = Path(ellipseIn: CGRect(x: ox + 23.4 * s, y: oy + 6.2 * s, width: 6.4 * s, height: 6.4 * s))
                context.fill(sun, with: .color(OnboardingPalette.sun))
                context.stroke(sun, with: .color(inkColor), style: fine)

            case .regular:
                // Hand-sketched trail compass
                let outer = Path(ellipseIn: CGRect(x: ox + 5.2 * s, y: oy + 6.8 * s, width: 25.6 * s, height: 25.6 * s))
                context.fill(outer, with: .color(OnboardingPalette.cream))
                context.stroke(outer, with: .color(inkColor), style: ink)

                let ring = Path(ellipseIn: CGRect(x: ox + 15.4 * s, y: oy + 3.0 * s, width: 5.2 * s, height: 4.2 * s))
                context.stroke(ring, with: .color(inkColor), style: fine)

                var north = Path()
                north.move(to: p(24.0, 12.8)); north.addLine(to: p(19.6, 21.4)); north.addLine(to: p(15.6, 17.6)); north.closeSubpath()
                context.fill(north, with: .color(OnboardingPalette.ember))
                context.stroke(north, with: .color(inkColor), style: fine)

                var south = Path()
                south.move(to: p(12.0, 26.4)); south.addLine(to: p(19.6, 21.4)); south.addLine(to: p(15.6, 17.6)); south.closeSubpath()
                context.fill(south, with: .color(OnboardingPalette.forest))
                context.stroke(south, with: .color(inkColor), style: fine)

                let pin = Path(ellipseIn: CGRect(x: ox + 16.5 * s, y: oy + 18.0 * s, width: 3.0 * s, height: 3.0 * s))
                context.fill(pin, with: .color(OnboardingPalette.sun))
                context.stroke(pin, with: .color(inkColor), style: fine)

            case .veryActive:
                // Bold twin high alpine summits with winding steep ascent & flag
                var peaks = Path()
                peaks.move(to: p(3.0, 29.8))
                peaks.addLine(to: p(12.2, 13.8))
                peaks.addLine(to: p(16.8, 19.8))
                peaks.addLine(to: p(22.4, 7.6))
                peaks.addLine(to: p(33.0, 29.8))
                peaks.closeSubpath()
                context.fill(peaks, with: .color(OnboardingPalette.valley))
                context.stroke(peaks, with: .color(inkColor), style: ink)

                var snow = Path()
                snow.move(to: p(19.3, 14.2)); snow.addLine(to: p(22.4, 7.6)); snow.addLine(to: p(26.2, 15.0))
                snow.addLine(to: p(23.5, 13.4)); snow.addLine(to: p(21.4, 15.4)); snow.closeSubpath()
                context.fill(snow, with: .color(.white))
                context.stroke(snow, with: .color(inkColor), style: fine)

                // Ember flag at peak
                var pole = Path()
                pole.move(to: p(22.4, 7.6)); pole.addLine(to: p(22.4, 2.8))
                context.stroke(pole, with: .color(inkColor), style: fine)
                var flag = Path()
                flag.move(to: p(22.4, 2.8)); flag.addLine(to: p(29.8, 4.6)); flag.addLine(to: p(22.4, 6.8)); flag.closeSubpath()
                context.fill(flag, with: .color(OnboardingPalette.ember))
                context.stroke(flag, with: .color(inkColor), style: fine)

                // Dashed golden trail climbing up
                var climb = Path()
                climb.move(to: p(7.0, 28.8))
                climb.addQuadCurve(to: p(18.6, 22.8), control: p(12.5, 25.0))
                climb.addQuadCurve(to: p(22.0, 16.5), control: p(21.4, 20.0))
                context.stroke(climb, with: .color(OnboardingPalette.sun), style: StrokeStyle(lineWidth: 2.0 * s, lineCap: .round, dash: [2.4 * s, 2.8 * s]))

            case .shortLoop:
                // Cozy short loop around a meadow tree
                var loop = Path()
                loop.addEllipse(in: CGRect(x: ox + 6.0 * s, y: oy + 14.0 * s, width: 24.0 * s, height: 15.6 * s))
                context.fill(loop, with: .color(OnboardingPalette.mintWash))
                context.stroke(loop, with: .color(OnboardingPalette.forest), style: StrokeStyle(lineWidth: 2.0 * s, lineCap: .round, dash: [3.2 * s, 2.6 * s]))

                var tree = Path()
                tree.move(to: p(18.0, 6.2)); tree.addLine(to: p(23.5, 19.6)); tree.addLine(to: p(12.5, 19.6)); tree.closeSubpath()
                context.fill(tree, with: .color(OnboardingPalette.meadow))
                context.stroke(tree, with: .color(inkColor), style: ink)
                var trunk = Path()
                trunk.move(to: p(18.0, 19.6)); trunk.addLine(to: p(18.0, 23.2))
                context.stroke(trunk, with: .color(OnboardingPalette.bark), style: ink)

                let pin = Path(ellipseIn: CGRect(x: ox + 6.4 * s, y: oy + 21.8 * s, width: 5.4 * s, height: 5.4 * s))
                context.fill(pin, with: .color(OnboardingPalette.sun))
                context.stroke(pin, with: .color(inkColor), style: fine)

            case .steadyRidge:
                // Rolling ridge loop with sun & curving sand path
                var hill = Path()
                hill.move(to: p(3.5, 28.5))
                hill.addQuadCurve(to: p(18.0, 11.2), control: p(11.0, 12.2))
                hill.addQuadCurve(to: p(32.5, 28.5), control: p(25.5, 12.2))
                hill.closeSubpath()
                context.fill(hill, with: .color(OnboardingPalette.mint))
                context.stroke(hill, with: .color(inkColor), style: ink)

                var trail = Path()
                trail.move(to: p(7.0, 28.0))
                trail.addQuadCurve(to: p(18.6, 17.5), control: p(13.0, 25.0))
                trail.addQuadCurve(to: p(28.5, 27.6), control: p(23.8, 17.0))
                context.stroke(trail, with: .color(OnboardingPalette.sand), style: StrokeStyle(lineWidth: 2.8 * s, lineCap: .round))
                context.stroke(trail, with: .color(OnboardingPalette.forest), style: StrokeStyle(lineWidth: 1.3 * s, lineCap: .round, dash: [2.2 * s, 2.6 * s]))

                let sun = Path(ellipseIn: CGRect(x: ox + 24.4 * s, y: oy + 5.2 * s, width: 6.4 * s, height: 6.4 * s))
                context.fill(sun, with: .color(OnboardingPalette.sun))
                context.stroke(sun, with: .color(inkColor), style: fine)

            case .grandTraverse:
                // Full mountain traverse with twin peaks, long path & ember flag
                var back = Path()
                back.move(to: p(3.0, 29.5))
                back.addLine(to: p(11.6, 12.4))
                back.addLine(to: p(18.0, 21.0))
                back.addLine(to: p(24.8, 8.8))
                back.addLine(to: p(33.2, 29.5))
                back.closeSubpath()
                context.fill(back, with: .color(OnboardingPalette.valley))
                context.stroke(back, with: .color(inkColor), style: ink)

                var trail = Path()
                trail.move(to: p(5.5, 28.4))
                trail.addQuadCurve(to: p(18.0, 22.8), control: p(12.0, 21.8))
                trail.addQuadCurve(to: p(30.4, 27.8), control: p(24.5, 19.6))
                context.stroke(trail, with: .color(OnboardingPalette.sun), style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round, dash: [2.5 * s, 2.5 * s]))

                var flag = Path()
                flag.move(to: p(24.8, 8.8)); flag.addLine(to: p(24.8, 3.4)); flag.addLine(to: p(30.6, 5.2)); flag.addLine(to: p(24.8, 7.0))
                context.fill(flag, with: .color(OnboardingPalette.ember))
                context.stroke(flag, with: .color(inkColor), style: fine)

            case .morningSun:
                // Rising morning sun over a gentle meadow horizon
                var horizon = Path()
                horizon.move(to: p(3.5, 25.5))
                horizon.addQuadCurve(to: p(32.5, 25.5), control: p(18.0, 21.5))
                horizon.addLine(to: p(32.5, 30.5)); horizon.addLine(to: p(3.5, 30.5)); horizon.closeSubpath()
                context.fill(horizon, with: .color(OnboardingPalette.meadow))
                context.stroke(horizon, with: .color(inkColor), style: ink)

                var sun = Path()
                sun.addArc(center: p(18.0, 23.6), radius: 8.0 * s, startAngle: .degrees(185), endAngle: .degrees(355), clockwise: false)
                sun.closeSubpath()
                context.fill(sun, with: .color(OnboardingPalette.sun))
                context.stroke(sun, with: .color(inkColor), style: ink)

                var rays = Path()
                rays.move(to: p(18.0, 12.2)); rays.addLine(to: p(18.0, 8.8))
                rays.move(to: p(10.6, 15.2)); rays.addLine(to: p(8.2, 12.8))
                rays.move(to: p(25.4, 15.2)); rays.addLine(to: p(27.8, 12.8))
                context.stroke(rays, with: .color(inkColor), style: fine)

            case .middaySun:
                // High bright sun with sketched cloud & rolling green hill
                let sun = Path(ellipseIn: CGRect(x: ox + 17.2 * s, y: oy + 5.6 * s, width: 11.4 * s, height: 11.4 * s))
                context.fill(sun, with: .color(OnboardingPalette.sun))
                context.stroke(sun, with: .color(inkColor), style: ink)

                var cloud = Path()
                cloud.move(to: p(7.0, 21.0))
                cloud.addQuadCurve(to: p(11.6, 14.8), control: p(6.2, 15.4))
                cloud.addQuadCurve(to: p(19.2, 15.6), control: p(15.2, 11.4))
                cloud.addQuadCurve(to: p(22.4, 21.0), control: p(23.2, 16.8))
                cloud.closeSubpath()
                context.fill(cloud, with: .color(.white))
                context.stroke(cloud, with: .color(inkColor), style: fine)

                var hill = Path()
                hill.move(to: p(3.5, 29.8))
                hill.addQuadCurve(to: p(32.5, 29.8), control: p(18.0, 22.8))
                hill.closeSubpath()
                context.fill(hill, with: .color(OnboardingPalette.valley))
                context.stroke(hill, with: .color(inkColor), style: ink)

            case .fullDayArc:
                // Full-day sun arc over mountain peaks
                var arc = Path()
                arc.addArc(center: p(18.0, 25.0), radius: 13.0 * s, startAngle: .degrees(195), endAngle: .degrees(345), clockwise: false)
                context.stroke(arc, with: .color(OnboardingPalette.ember), style: StrokeStyle(lineWidth: 1.7 * s, lineCap: .round, dash: [2.5 * s, 2.8 * s]))

                let sun = Path(ellipseIn: CGRect(x: ox + 14.2 * s, y: oy + 7.2 * s, width: 7.6 * s, height: 7.6 * s))
                context.fill(sun, with: .color(OnboardingPalette.sun))
                context.stroke(sun, with: .color(inkColor), style: fine)

                var mountain = Path()
                mountain.move(to: p(4.0, 30.0)); mountain.addLine(to: p(14.0, 17.5)); mountain.addLine(to: p(20.0, 23.0))
                mountain.addLine(to: p(25.2, 16.4)); mountain.addLine(to: p(32.2, 30.0)); mountain.closeSubpath()
                context.fill(mountain, with: .color(OnboardingPalette.mint))
                context.stroke(mountain, with: .color(inkColor), style: ink)

            case .solo:
                // Sketched adventure daypack with top flap & sleeping roll
                let roll = Path(roundedRect: CGRect(x: ox + 10.6 * s, y: oy + 5.8 * s, width: 14.8 * s, height: 4.8 * s), cornerRadius: 2.4 * s)
                context.fill(roll, with: .color(OnboardingPalette.sand))
                context.stroke(roll, with: .color(inkColor), style: fine)

                let pack = Path(roundedRect: CGRect(x: ox + 8.6 * s, y: oy + 10.2 * s, width: 18.8 * s, height: 20.0 * s), cornerRadius: 5.0 * s)
                context.fill(pack, with: .color(OnboardingPalette.terracotta))
                context.stroke(pack, with: .color(inkColor), style: ink)

                var flap = Path()
                flap.move(to: p(8.8, 15.6))
                flap.addQuadCurve(to: p(27.2, 15.6), control: p(18.0, 19.6))
                context.stroke(flap, with: .color(inkColor), style: ink)

                let pocket = Path(roundedRect: CGRect(x: ox + 12.6 * s, y: oy + 20.6 * s, width: 10.8 * s, height: 6.4 * s), cornerRadius: 2.2 * s)
                context.fill(pocket, with: .color(OnboardingPalette.cream))
                context.stroke(pocket, with: .color(inkColor), style: fine)

                let buckle = Path(roundedRect: CGRect(x: ox + 16.4 * s, y: oy + 15.8 * s, width: 3.2 * s, height: 3.4 * s), cornerRadius: 0.8 * s)
                context.fill(buckle, with: .color(OnboardingPalette.sun))
                context.stroke(buckle, with: .color(inkColor), style: fine)

            case .partner:
                // Two cozy enamel camp mugs clinking together on the trail
                let leftMug = Path(roundedRect: CGRect(x: ox + 6.2 * s, y: oy + 14.8 * s, width: 10.4 * s, height: 13.0 * s), cornerRadius: 2.4 * s)
                context.fill(leftMug, with: .color(OnboardingPalette.meadow))
                context.stroke(leftMug, with: .color(inkColor), style: ink)
                var leftHandle = Path()
                leftHandle.addArc(center: p(6.2, 21.0), radius: 3.0 * s, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                context.stroke(leftHandle, with: .color(inkColor), style: fine)

                let rightMug = Path(roundedRect: CGRect(x: ox + 19.4 * s, y: oy + 14.8 * s, width: 10.4 * s, height: 13.0 * s), cornerRadius: 2.4 * s)
                context.fill(rightMug, with: .color(OnboardingPalette.ember))
                context.stroke(rightMug, with: .color(inkColor), style: ink)
                var rightHandle = Path()
                rightHandle.addArc(center: p(29.8, 21.0), radius: 3.0 * s, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: false)
                context.stroke(rightHandle, with: .color(inkColor), style: fine)

                // Little heart/spark rising between mugs
                var spark = Path()
                spark.move(to: p(18.0, 12.0))
                spark.addQuadCurve(to: p(14.0, 7.6), control: p(13.6, 10.6))
                spark.addQuadCurve(to: p(18.0, 7.8), control: p(15.6, 5.4))
                spark.addQuadCurve(to: p(22.0, 7.6), control: p(20.4, 5.4))
                spark.addQuadCurve(to: p(18.0, 12.0), control: p(22.4, 10.6))
                spark.closeSubpath()
                context.fill(spark, with: .color(OnboardingPalette.sun))
                context.stroke(spark, with: .color(inkColor), style: fine)

            case .kids:
                // Big hiking boot + tiny mini boot side-by-side — warm family adventure!
                // Big boot (left)
                var bigBoot = Path()
                bigBoot.move(to: p(6.4, 8.6))
                bigBoot.addLine(to: p(12.6, 8.6))
                bigBoot.addLine(to: p(13.2, 18.0))
                bigBoot.addQuadCurve(to: p(20.4, 21.2), control: p(17.8, 18.4))
                bigBoot.addLine(to: p(20.4, 25.0))
                bigBoot.addLine(to: p(5.2, 25.0))
                bigBoot.closeSubpath()
                context.fill(bigBoot, with: .color(OnboardingPalette.forest))
                context.stroke(bigBoot, with: .color(inkColor), style: ink)
                context.fill(Path(roundedRect: CGRect(x: ox + 5.0 * s, y: oy + 25.0 * s, width: 15.6 * s, height: 2.8 * s), cornerRadius: 1 * s), with: .color(inkColor))

                // Tiny kid boot (right, playful yellow/sun!)
                var smallBoot = Path()
                smallBoot.move(to: p(21.4, 17.6))
                smallBoot.addLine(to: p(25.8, 17.6))
                smallBoot.addLine(to: p(26.2, 22.8))
                smallBoot.addQuadCurve(to: p(31.2, 24.8), control: p(29.4, 22.8))
                smallBoot.addLine(to: p(31.2, 27.6))
                smallBoot.addLine(to: p(20.6, 27.6))
                smallBoot.closeSubpath()
                context.fill(smallBoot, with: .color(OnboardingPalette.sun))
                context.stroke(smallBoot, with: .color(inkColor), style: ink)
                context.fill(Path(roundedRect: CGRect(x: ox + 20.4 * s, y: oy + 27.4 * s, width: 11.0 * s, height: 2.2 * s), cornerRadius: 0.9 * s), with: .color(inkColor))

            case .dog:
                // Happy hand-sketched trail pup with floppy ears & ember bandana!
                // Floppy ears
                var leftEar = Path()
                leftEar.move(to: p(10.8, 12.4))
                leftEar.addQuadCurve(to: p(5.4, 21.8), control: p(5.2, 14.5))
                leftEar.addQuadCurve(to: p(11.4, 19.6), control: p(8.4, 23.4))
                leftEar.closeSubpath()
                context.fill(leftEar, with: .color(OnboardingPalette.bark))
                context.stroke(leftEar, with: .color(inkColor), style: ink)

                var rightEar = Path()
                rightEar.move(to: p(25.2, 12.4))
                rightEar.addQuadCurve(to: p(30.6, 21.8), control: p(30.8, 14.5))
                rightEar.addQuadCurve(to: p(24.6, 19.6), control: p(27.6, 23.4))
                rightEar.closeSubpath()
                context.fill(rightEar, with: .color(OnboardingPalette.bark))
                context.stroke(rightEar, with: .color(inkColor), style: ink)

                // Cute rounded dog head
                let head = Path(ellipseIn: CGRect(x: ox + 9.2 * s, y: oy + 8.6 * s, width: 17.6 * s, height: 16.4 * s))
                context.fill(head, with: .color(OnboardingPalette.sand))
                context.stroke(head, with: .color(inkColor), style: ink)

                // Ember trail bandana underneath
                var bandana = Path()
                bandana.move(to: p(11.8, 24.4)); bandana.addLine(to: p(24.2, 24.4)); bandana.addLine(to: p(18.0, 30.8)); bandana.closeSubpath()
                context.fill(bandana, with: .color(OnboardingPalette.ember))
                context.stroke(bandana, with: .color(inkColor), style: fine)

                // Eyes, nose & happy mouth
                context.fill(Path(ellipseIn: CGRect(x: ox + 13.6 * s, y: oy + 14.2 * s, width: 2.3 * s, height: 2.5 * s)), with: .color(inkColor))
                context.fill(Path(ellipseIn: CGRect(x: ox + 20.1 * s, y: oy + 14.2 * s, width: 2.3 * s, height: 2.5 * s)), with: .color(inkColor))
                context.fill(Path(ellipseIn: CGRect(x: ox + 16.4 * s, y: oy + 17.6 * s, width: 3.2 * s, height: 2.4 * s)), with: .color(inkColor))
                var smile = Path()
                smile.move(to: p(15.2, 21.2)); smile.addQuadCurve(to: p(20.8, 21.2), control: p(18.0, 23.2))
                context.stroke(smile, with: .color(inkColor), style: fine)

            case .friends:
                // Cozy sketched group tent & campfire — outdoor crew spirit!
                var tent = Path()
                tent.move(to: p(4.5, 28.4)); tent.addLine(to: p(15.4, 9.8)); tent.addLine(to: p(26.4, 28.4)); tent.closeSubpath()
                context.fill(tent, with: .color(OnboardingPalette.meadow))
                context.stroke(tent, with: .color(inkColor), style: ink)

                var flap = Path()
                flap.move(to: p(12.0, 28.4)); flap.addLine(to: p(15.4, 18.8)); flap.addLine(to: p(18.8, 28.4)); flap.closeSubpath()
                context.fill(flap, with: .color(OnboardingPalette.forest))
                context.stroke(flap, with: .color(inkColor), style: fine)

                // Warm little campfire flame beside tent
                var flame = Path()
                flame.move(to: p(28.0, 28.2))
                flame.addQuadCurve(to: p(27.8, 17.6), control: p(23.0, 23.5))
                flame.addQuadCurve(to: p(28.0, 28.2), control: p(33.2, 23.5))
                flame.closeSubpath()
                context.fill(flame, with: .color(OnboardingPalette.ember))
                context.stroke(flame, with: .color(inkColor), style: fine)

                var innerFlame = Path()
                innerFlame.move(to: p(28.0, 27.6))
                innerFlame.addQuadCurve(to: p(28.0, 22.0), control: p(25.8, 25.0))
                innerFlame.addQuadCurve(to: p(28.0, 27.6), control: p(30.2, 25.0))
                context.fill(innerFlame, with: .color(OnboardingPalette.sun))

            case .trailMap:
                // Folded field map with dashed green trail
                var map = Path()
                map.move(to: p(5.0, 9.2)); map.addLine(to: p(13.5, 6.4)); map.addLine(to: p(22.5, 9.2))
                map.addLine(to: p(31.0, 6.4)); map.addLine(to: p(31.0, 26.8)); map.addLine(to: p(22.5, 29.6))
                map.addLine(to: p(13.5, 26.8)); map.addLine(to: p(5.0, 29.6)); map.closeSubpath()
                context.fill(map, with: .color(OnboardingPalette.sand))
                context.stroke(map, with: .color(inkColor), style: ink)

                var folds = Path()
                folds.move(to: p(13.5, 6.4)); folds.addLine(to: p(13.5, 26.8))
                folds.move(to: p(22.5, 9.2)); folds.addLine(to: p(22.5, 29.6))
                context.stroke(folds, with: .color(inkColor.opacity(0.6)), style: fine)

                var route = Path()
                route.move(to: p(8.4, 22.8))
                route.addQuadCurve(to: p(18.0, 17.6), control: p(13.0, 21.4))
                route.addQuadCurve(to: p(27.6, 13.0), control: p(22.5, 13.5))
                context.stroke(route, with: .color(OnboardingPalette.forest), style: StrokeStyle(lineWidth: 2.0 * s, lineCap: .round, dash: [2.4 * s, 2.4 * s]))

            case .weatherSun:
                // Sketched sun behind soft cloud
                let sun = Path(ellipseIn: CGRect(x: ox + 17.0 * s, y: oy + 6.4 * s, width: 11.2 * s, height: 11.2 * s))
                context.fill(sun, with: .color(OnboardingPalette.sun))
                context.stroke(sun, with: .color(inkColor), style: ink)

                var cloud = Path()
                cloud.move(to: p(7.0, 26.6))
                cloud.addQuadCurve(to: p(11.8, 17.6), control: p(4.5, 19.8))
                cloud.addQuadCurve(to: p(22.6, 18.8), control: p(16.8, 12.6))
                cloud.addQuadCurve(to: p(27.0, 26.6), control: p(30.4, 21.0))
                cloud.closeSubpath()
                context.fill(cloud, with: .color(.white))
                context.stroke(cloud, with: .color(inkColor), style: ink)

            case .mountainSignpost:
                // Hand-sketched wooden trail signpost
                let post = Path(roundedRect: CGRect(x: ox + 16.5 * s, y: oy + 6.0 * s, width: 3.0 * s, height: 24.4 * s), cornerRadius: 1.0 * s)
                context.fill(post, with: .color(OnboardingPalette.bark))
                context.stroke(post, with: .color(inkColor), style: fine)

                var topSign = Path()
                topSign.move(to: p(7.2, 9.6)); topSign.addLine(to: p(25.2, 9.6)); topSign.addLine(to: p(29.6, 12.8))
                topSign.addLine(to: p(25.2, 16.0)); topSign.addLine(to: p(7.2, 16.0)); topSign.closeSubpath()
                context.fill(topSign, with: .color(OnboardingPalette.sun))
                context.stroke(topSign, with: .color(inkColor), style: ink)

                var lowerSign = Path()
                lowerSign.move(to: p(27.6, 18.8)); lowerSign.addLine(to: p(11.0, 18.8)); lowerSign.addLine(to: p(6.8, 21.8))
                lowerSign.addLine(to: p(11.0, 24.8)); lowerSign.addLine(to: p(27.6, 24.8)); lowerSign.closeSubpath()
                context.fill(lowerSign, with: .color(OnboardingPalette.cream))
                context.stroke(lowerSign, with: .color(inkColor), style: ink)

            case .doorstepPin:
                // Ember location pin on a dashed path
                var pin = Path()
                pin.move(to: p(18.0, 28.4))
                pin.addQuadCurve(to: p(9.6, 14.8), control: p(9.6, 21.6))
                pin.addArc(center: p(18.0, 14.8), radius: 8.4 * s, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                pin.addQuadCurve(to: p(18.0, 28.4), control: p(26.4, 21.6))
                pin.closeSubpath()
                context.fill(pin, with: .color(OnboardingPalette.ember))
                context.stroke(pin, with: .color(inkColor), style: ink)
                let hole = Path(ellipseIn: CGRect(x: ox + 14.6 * s, y: oy + 11.4 * s, width: 6.8 * s, height: 6.8 * s))
                context.fill(hole, with: .color(OnboardingPalette.paper))
                context.stroke(hole, with: .color(inkColor), style: fine)

            case .privacyShield:
                var shield = Path()
                shield.move(to: p(18.0, 4.8))
                shield.addLine(to: p(29.0, 9.2))
                shield.addQuadCurve(to: p(18.0, 30.8), control: p(29.0, 23.0))
                shield.addQuadCurve(to: p(7.0, 9.2), control: p(7.0, 23.0))
                shield.closeSubpath()
                context.fill(shield, with: .color(OnboardingPalette.mint))
                context.stroke(shield, with: .color(inkColor), style: ink)

                var check = Path()
                check.move(to: p(13.0, 17.8)); check.addLine(to: p(16.6, 21.4)); check.addLine(to: p(23.4, 14.0))
                context.stroke(check, with: .color(OnboardingPalette.forest), style: StrokeStyle(lineWidth: 2.3 * s, lineCap: .round, lineJoin: .round))

            case .compassDial:
                // Friendly switches / settings sliders drawn in Wanderful ink style
                var tracks = Path()
                tracks.move(to: p(6.5, 12.2)); tracks.addLine(to: p(29.5, 12.2))
                tracks.move(to: p(6.5, 23.8)); tracks.addLine(to: p(29.5, 23.8))
                context.stroke(tracks, with: .color(inkColor), style: ink)

                let topKnob = Path(ellipseIn: CGRect(x: ox + 19.0 * s, y: oy + 8.6 * s, width: 7.2 * s, height: 7.2 * s))
                context.fill(topKnob, with: .color(OnboardingPalette.sun))
                context.stroke(topKnob, with: .color(inkColor), style: ink)

                let bottomKnob = Path(ellipseIn: CGRect(x: ox + 9.8 * s, y: oy + 20.2 * s, width: 7.2 * s, height: 7.2 * s))
                context.fill(bottomKnob, with: .color(OnboardingPalette.meadow))
                context.stroke(bottomKnob, with: .color(inkColor), style: ink)

            case .profileKey:
                // Hand-sketched brass trail key with dangling forest tag & sun glints
                var shaft = Path()
                shaft.move(to: p(16.4, 17.6))
                shaft.addLine(to: p(30.4, 13.8))
                shaft.addQuadCurve(to: p(31.2, 16.4), control: p(31.4, 14.9))
                shaft.addLine(to: p(29.0, 17.0))
                shaft.addLine(to: p(29.8, 20.6))
                shaft.addLine(to: p(27.0, 21.3))
                shaft.addLine(to: p(26.2, 17.8))
                shaft.addLine(to: p(24.0, 18.4))
                shaft.addLine(to: p(24.6, 21.0))
                shaft.addLine(to: p(22.2, 21.6))
                shaft.addLine(to: p(21.6, 19.0))
                shaft.addLine(to: p(16.8, 20.4))
                shaft.closeSubpath()
                context.fill(shaft, with: .color(OnboardingPalette.sun))
                context.stroke(shaft, with: .color(inkColor), style: ink)

                let bow = Path(ellipseIn: CGRect(x: ox + 5.4 * s, y: oy + 13.4 * s, width: 12.2 * s, height: 12.2 * s))
                context.fill(bow, with: .color(OnboardingPalette.sun))
                context.stroke(bow, with: .color(inkColor), style: ink)

                let bowHole = Path(ellipseIn: CGRect(x: ox + 9.1 * s, y: oy + 17.2 * s, width: 4.5 * s, height: 4.5 * s))
                context.fill(bowHole, with: .color(OnboardingPalette.paper))
                context.stroke(bowHole, with: .color(inkColor), style: fine)

                // Tiny meadow trail tag hanging off the key bow
                var tagCord = Path()
                tagCord.move(to: p(11.4, 25.4))
                tagCord.addQuadCurve(to: p(12.2, 27.6), control: p(11.2, 26.8))
                context.stroke(tagCord, with: .color(inkColor), style: fine)

                var tag = Path()
                tag.move(to: p(12.4, 27.2))
                tag.addLine(to: p(19.2, 26.8))
                tag.addQuadCurve(to: p(20.4, 30.8), control: p(20.8, 28.6))
                tag.addLine(to: p(12.8, 31.4))
                tag.addQuadCurve(to: p(12.4, 27.2), control: p(11.0, 29.4))
                tag.closeSubpath()
                context.fill(tag, with: .color(OnboardingPalette.meadow))
                context.stroke(tag, with: .color(inkColor), style: fine)

                // Sun sparkle ticks near the key tip
                var sparkle = Path()
                sparkle.move(to: p(25.2, 7.2)); sparkle.addLine(to: p(25.2, 10.6))
                sparkle.move(to: p(23.5, 8.9)); sparkle.addLine(to: p(26.9, 8.9))
                sparkle.move(to: p(29.8, 7.6)); sparkle.addLine(to: p(31.4, 6.2))
                context.stroke(sparkle, with: .color(inkColor), style: fine)

            case .faceIdPass:
                // Warm sketched Face ID corner frame with friendly Wanderful smile
                let innerCard = Path(roundedRect: CGRect(x: ox + 9.2 * s, y: oy + 9.2 * s, width: 17.6 * s, height: 17.6 * s), cornerRadius: 5.0 * s)
                context.fill(innerCard, with: .color(OnboardingPalette.paper))

                var corners = Path()
                // Top-left
                corners.move(to: p(6.6, 13.0))
                corners.addLine(to: p(6.6, 9.4))
                corners.addQuadCurve(to: p(9.4, 6.6), control: p(6.6, 6.6))
                corners.addLine(to: p(13.0, 6.6))
                // Top-right
                corners.move(to: p(23.0, 6.6))
                corners.addLine(to: p(26.6, 6.6))
                corners.addQuadCurve(to: p(29.4, 9.4), control: p(29.4, 6.6))
                corners.addLine(to: p(29.4, 13.0))
                // Bottom-left
                corners.move(to: p(6.6, 23.0))
                corners.addLine(to: p(6.6, 26.6))
                corners.addQuadCurve(to: p(9.4, 29.4), control: p(6.6, 29.4))
                corners.addLine(to: p(13.0, 29.4))
                // Bottom-right
                corners.move(to: p(23.0, 29.4))
                corners.addLine(to: p(26.6, 29.4))
                corners.addQuadCurve(to: p(29.4, 26.6), control: p(29.4, 29.4))
                corners.addLine(to: p(29.4, 23.0))
                context.stroke(corners, with: .color(inkColor), style: ink)

                // Soft sun cheek dots
                let leftCheek = Path(ellipseIn: CGRect(x: ox + 10.6 * s, y: oy + 18.4 * s, width: 3.0 * s, height: 2.6 * s))
                let rightCheek = Path(ellipseIn: CGRect(x: ox + 22.4 * s, y: oy + 18.4 * s, width: 3.0 * s, height: 2.6 * s))
                context.fill(leftCheek, with: .color(OnboardingPalette.sun))
                context.fill(rightCheek, with: .color(OnboardingPalette.sun))

                // Eyes & subtle nose
                let leftEye = Path(ellipseIn: CGRect(x: ox + 13.0 * s, y: oy + 13.2 * s, width: 2.2 * s, height: 3.2 * s))
                let rightEye = Path(ellipseIn: CGRect(x: ox + 20.8 * s, y: oy + 13.2 * s, width: 2.2 * s, height: 3.2 * s))
                context.fill(leftEye, with: .color(inkColor))
                context.fill(rightEye, with: .color(inkColor))

                var nose = Path()
                nose.move(to: p(18.2, 14.8))
                nose.addLine(to: p(18.2, 18.6))
                nose.addLine(to: p(16.9, 19.0))
                context.stroke(nose, with: .color(inkColor), style: fine)

                var smile = Path()
                smile.move(to: p(13.6, 21.6))
                smile.addQuadCurve(to: p(22.4, 21.6), control: p(18.0, 25.4))
                context.stroke(smile, with: .color(OnboardingPalette.forest), style: ink)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Welcome Hero Scene (Page 1)

/// Full Wanderful landscape with Trail Buddy standing on the meadow path,
/// cleanly framed as a storybook sticker — never decapitating the sun or peaks.
struct OnboardingWelcomeHeroScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var height: CGFloat = 216
    @State private var buddyEntered = false

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [OnboardingPalette.skyWash, OnboardingPalette.mintWash],
                startPoint: .top,
                endPoint: .bottom
            )

            Image("wf.home.scene")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            WanderfulMascot()
                .frame(height: height * 0.56)
                .scaleEffect(buddyEntered || reduceMotion ? 1 : 0.92, anchor: .bottom)
                .offset(x: 6, y: buddyEntered || reduceMotion ? -10 : 4)
                .animation(
                    reduceMotion ? nil : .spring(duration: 0.62, bounce: 0.34),
                    value: buddyEntered
                )
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(OnboardingPalette.ink, lineWidth: 2)
        }
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(OnboardingPalette.ink)
                .offset(y: 4)
        }
        .accessibilityHidden(true)
        .onAppear {
            guard !buddyEntered else { return }
            buddyEntered = true
        }
    }
}

// MARK: - Interactive Comfort Landscape (Page 3)

/// Live hand-drawn Wanderful mountain horizon that responds smoothly as the
/// user chooses their comfortable day length or switches between km and hours.
struct OnboardingComfortLandscape: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let unit: OnboardingView.Draft.ComfortUnit
    /// `nil` before a choice is tapped; `0` = short, `1` = steady, `2` = longer.
    let selectedTier: Int?
    let caption: String

    private var intensity: CGFloat {
        switch selectedTier {
        case nil: 0.48
        case 0: 0.28
        case 1: 0.60
        default: 0.94
        }
    }

    private var buddyProgress: CGFloat {
        switch selectedTier {
        case nil: 0.24
        case 0: 0.30
        case 1: 0.56
        default: 0.78
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            GeometryReader { proxy in
                let size = proxy.size
                let peakRise = intensity
                ZStack(alignment: .topLeading) {
                    LinearGradient(
                        colors: unit == .hours
                            ? [OnboardingPalette.sunWash.opacity(0.85), OnboardingPalette.skyWash]
                            : [OnboardingPalette.skyWash, OnboardingPalette.mintWash],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    Canvas { context, canvasSize in
                        let w = canvasSize.width
                        let h = canvasSize.height
                        let ink = OnboardingPalette.ink
                        let stroke = StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)

                        // Dotted sun arc in Time mode
                        if unit == .hours {
                            var arc = Path()
                            arc.move(to: CGPoint(x: w * 0.14, y: h * 0.62))
                            arc.addQuadCurve(
                                to: CGPoint(x: w * 0.86, y: h * 0.62),
                                control: CGPoint(x: w * 0.50, y: h * 0.04)
                            )
                            context.stroke(
                                arc,
                                with: .color(OnboardingPalette.ember.opacity(0.55)),
                                style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [4, 5])
                            )
                        }

                        // Warm sun positioned by unit & tier
                        let sunX = unit == .hours ? w * (0.28 + 0.44 * intensity) : w * 0.84
                        let sunY = unit == .hours ? h * (0.34 - 0.10 * sin(intensity * .pi)) : h * 0.26
                        let sun = Path(ellipseIn: CGRect(x: sunX - 13, y: sunY - 13, width: 26, height: 26))
                        context.fill(sun, with: .color(OnboardingPalette.sun))
                        context.stroke(sun, with: .color(ink), style: stroke)

                        // Soft sketched cloud
                        var cloud = Path()
                        let cx = w * 0.58, cy = h * 0.24
                        cloud.move(to: CGPoint(x: cx - 18, y: cy + 5))
                        cloud.addQuadCurve(to: CGPoint(x: cx - 8, y: cy - 5), control: CGPoint(x: cx - 20, y: cy - 4))
                        cloud.addQuadCurve(to: CGPoint(x: cx + 10, y: cy - 4), control: CGPoint(x: cx + 1, y: cy - 12))
                        cloud.addQuadCurve(to: CGPoint(x: cx + 18, y: cy + 5), control: CGPoint(x: cx + 22, y: cy - 1))
                        cloud.closeSubpath()
                        context.fill(cloud, with: .color(.white))
                        context.stroke(cloud, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))

                        // Dynamic mountain ridge whose height reflects the chosen day tier
                        let leftPeakY = h * (0.66 - 0.18 * peakRise)
                        let mainPeakY = h * (0.64 - 0.36 * peakRise)
                        let rightPeakY = h * (0.68 - 0.24 * peakRise)

                        var mountain = Path()
                        mountain.move(to: CGPoint(x: -6, y: h * 0.82))
                        mountain.addLine(to: CGPoint(x: w * 0.22, y: leftPeakY))
                        mountain.addLine(to: CGPoint(x: w * 0.37, y: h * 0.66))
                        mountain.addLine(to: CGPoint(x: w * 0.57, y: mainPeakY))
                        mountain.addLine(to: CGPoint(x: w * 0.74, y: h * 0.64))
                        mountain.addLine(to: CGPoint(x: w * 0.87, y: rightPeakY))
                        mountain.addLine(to: CGPoint(x: w + 6, y: h * 0.82))
                        mountain.addLine(to: CGPoint(x: w + 6, y: h + 4))
                        mountain.addLine(to: CGPoint(x: -6, y: h + 4))
                        mountain.closeSubpath()
                        context.fill(mountain, with: .color(OnboardingPalette.mint))
                        context.stroke(mountain, with: .color(ink), style: stroke)

                        // Snow cap & summit flag appear cleanly for steady/longer days
                        if peakRise > 0.5 {
                            var snow = Path()
                            snow.move(to: CGPoint(x: w * 0.57 - 16, y: mainPeakY + 18))
                            snow.addLine(to: CGPoint(x: w * 0.57, y: mainPeakY))
                            snow.addLine(to: CGPoint(x: w * 0.57 + 17, y: mainPeakY + 18))
                            snow.addLine(to: CGPoint(x: w * 0.57 + 6, y: mainPeakY + 13))
                            snow.addLine(to: CGPoint(x: w * 0.57 - 2, y: mainPeakY + 19))
                            snow.closeSubpath()
                            context.fill(snow, with: .color(.white))
                            context.stroke(snow, with: .color(ink), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
                        }

                        if peakRise > 0.8 {
                            let fx = w * 0.57
                            var pole = Path()
                            pole.move(to: CGPoint(x: fx, y: mainPeakY))
                            pole.addLine(to: CGPoint(x: fx, y: mainPeakY - 14))
                            context.stroke(pole, with: .color(ink), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
                            var flag = Path()
                            flag.move(to: CGPoint(x: fx, y: mainPeakY - 14))
                            flag.addLine(to: CGPoint(x: fx + 12, y: mainPeakY - 10.5))
                            flag.addLine(to: CGPoint(x: fx, y: mainPeakY - 7))
                            flag.closeSubpath()
                            context.fill(flag, with: .color(OnboardingPalette.ember))
                            context.stroke(flag, with: .color(ink), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
                        }

                        // Valley ground strip
                        var valley = Path()
                        valley.move(to: CGPoint(x: -6, y: h * 0.78))
                        valley.addQuadCurve(to: CGPoint(x: w + 6, y: h * 0.77), control: CGPoint(x: w * 0.5, y: h * 0.67))
                        valley.addLine(to: CGPoint(x: w + 6, y: h + 6))
                        valley.addLine(to: CGPoint(x: -6, y: h + 6))
                        valley.closeSubpath()
                        context.fill(valley, with: .color(OnboardingPalette.valley))
                        context.stroke(valley, with: .color(ink), style: stroke)

                        // Winding sand trail growing with selected tier
                        var trail = Path()
                        let endX = w * (0.34 + 0.52 * peakRise)
                        trail.move(to: CGPoint(x: w * 0.12, y: h * 0.90))
                        trail.addQuadCurve(
                            to: CGPoint(x: endX, y: h * 0.78),
                            control: CGPoint(x: w * 0.42, y: h * 0.72)
                        )
                        context.stroke(
                            trail,
                            with: .color(OnboardingPalette.sand),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round)
                        )
                        context.stroke(
                            trail,
                            with: .color(OnboardingPalette.ink.opacity(0.55)),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [4, 5])
                        )
                    }

                    // Hand-drawn fir trees framing the meadow
                    InkTree()
                        .frame(height: 36)
                        .position(x: size.width * 0.10, y: size.height * 0.68)
                    InkTree(crown: OnboardingPalette.meadow)
                        .frame(height: 28)
                        .position(x: size.width * 0.90, y: size.height * 0.70)

                    // Trail Buddy trekking along the trail!
                    WanderfulMascot()
                        .frame(width: 40, height: 44)
                        .position(
                            x: size.width * buddyProgress,
                            y: size.height * (0.76 - 0.04 * intensity)
                        )
                }
            }

            // Crisp Wanderful caption sticker in top-left
            Text(LocalizedStringKey(caption))
                .font(.system(.caption, design: .rounded, weight: .heavy))
                .foregroundStyle(OnboardingPalette.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(OnboardingPalette.cream, in: Capsule())
                .overlay { Capsule().strokeBorder(OnboardingPalette.ink, lineWidth: 1.5) }
                .padding(10)
        }
        .frame(height: 104)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(OnboardingPalette.ink, lineWidth: 2)
        }
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(OnboardingPalette.ink)
                .offset(y: 3)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.25), value: selectedTier)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.18), value: unit)
        .accessibilityHidden(true)
    }
}

// MARK: - Doorstep Trailhead Scene (Page 8 — Location)

/// Hand-drawn Wanderful scene showing a doorstep path leading straight out into
/// the trees and hills with Trail Buddy ready to go.
struct OnboardingDoorstepScene: View {
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [OnboardingPalette.skyWash, OnboardingPalette.mintWash],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Canvas { context, s in
                    let w = s.width, h = s.height
                    let ink = OnboardingPalette.ink
                    let stroke = StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round)

                    // Sun
                    let sun = Path(ellipseIn: CGRect(x: w * 0.80, y: h * 0.12, width: 22, height: 22))
                    context.fill(sun, with: .color(OnboardingPalette.sun))
                    context.stroke(sun, with: .color(ink), style: stroke)

                    // Soft hills behind the trailhead
                    var hills = Path()
                    hills.move(to: CGPoint(x: -6, y: h * 0.72))
                    hills.addLine(to: CGPoint(x: w * 0.46, y: h * 0.36))
                    hills.addLine(to: CGPoint(x: w * 0.66, y: h * 0.56))
                    hills.addLine(to: CGPoint(x: w * 0.82, y: h * 0.28))
                    hills.addLine(to: CGPoint(x: w + 6, y: h * 0.66))
                    hills.addLine(to: CGPoint(x: w + 6, y: h + 4))
                    hills.addLine(to: CGPoint(x: -6, y: h + 4))
                    hills.closeSubpath()
                    context.fill(hills, with: .color(OnboardingPalette.mint))
                    context.stroke(hills, with: .color(ink), style: stroke)

                    // Valley ground
                    var ground = Path()
                    ground.move(to: CGPoint(x: -6, y: h * 0.74))
                    ground.addQuadCurve(to: CGPoint(x: w + 6, y: h * 0.74), control: CGPoint(x: w * 0.5, y: h * 0.64))
                    ground.addLine(to: CGPoint(x: w + 6, y: h + 4))
                    ground.addLine(to: CGPoint(x: -6, y: h + 4))
                    ground.closeSubpath()
                    context.fill(ground, with: .color(OnboardingPalette.valley))
                    context.stroke(ground, with: .color(ink), style: stroke)

                    // Winding doorstep trail leading from house into the hills
                    var path = Path()
                    path.move(to: CGPoint(x: w * 0.22, y: h * 0.78))
                    path.addQuadCurve(
                        to: CGPoint(x: w * 0.78, y: h * 0.74),
                        control: CGPoint(x: w * 0.50, y: h * 0.94)
                    )
                    context.stroke(path, with: .color(OnboardingPalette.sand), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    context.stroke(path, with: .color(OnboardingPalette.ink.opacity(0.5)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 5]))

                    // Cute doorstep home on the left
                    let hx = w * 0.12, hy = h * 0.42
                    let wall = Path(roundedRect: CGRect(x: hx, y: hy + 14, width: 38, height: 28), cornerRadius: 3)
                    context.fill(wall, with: .color(OnboardingPalette.cream))
                    context.stroke(wall, with: .color(ink), style: stroke)

                    var roof = Path()
                    roof.move(to: CGPoint(x: hx - 6, y: hy + 17))
                    roof.addLine(to: CGPoint(x: hx + 19, y: hy - 2))
                    roof.addLine(to: CGPoint(x: hx + 44, y: hy + 17))
                    roof.closeSubpath()
                    context.fill(roof, with: .color(OnboardingPalette.terracotta))
                    context.stroke(roof, with: .color(ink), style: stroke)

                    let door = Path(roundedRect: CGRect(x: hx + 13, y: hy + 24, width: 12, height: 18), cornerRadius: 2)
                    context.fill(door, with: .color(OnboardingPalette.bark))
                    context.stroke(door, with: .color(ink), style: StrokeStyle(lineWidth: 1.4))

                    // Warm ember location pin glowing above the trailhead
                    let px = w * 0.78, py = h * 0.68
                    let halo = Path(ellipseIn: CGRect(x: px - 14, y: py - 5, width: 28, height: 10))
                    context.fill(halo, with: .color(OnboardingPalette.sun.opacity(0.55)))
                    var pin = Path()
                    pin.move(to: CGPoint(x: px, y: py))
                    pin.addQuadCurve(to: CGPoint(x: px - 10, y: py - 15), control: CGPoint(x: px - 10, y: py - 7))
                    pin.addArc(center: CGPoint(x: px, y: py - 15), radius: 10, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                    pin.addQuadCurve(to: CGPoint(x: px, y: py), control: CGPoint(x: px + 10, y: py - 7))
                    pin.closeSubpath()
                    context.fill(pin, with: .color(OnboardingPalette.ember))
                    context.stroke(pin, with: .color(ink), style: stroke)
                    let pinCenter = Path(ellipseIn: CGRect(x: px - 4, y: py - 19, width: 8, height: 8))
                    context.fill(pinCenter, with: .color(.white))
                }

                InkTree().frame(height: 36).position(x: size.width * 0.36, y: size.height * 0.62)
                InkTree(crown: OnboardingPalette.meadow).frame(height: 30).position(x: size.width * 0.90, y: size.height * 0.64)

                WanderfulMascot()
                    .frame(width: 44, height: 48)
                    .position(x: size.width * 0.54, y: size.height * 0.68)
            }
        }
        .frame(height: 118)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(OnboardingPalette.ink, lineWidth: 2)
        }
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(OnboardingPalette.ink)
                .offset(y: 3)
        }
        .accessibilityHidden(true)
    }
}
