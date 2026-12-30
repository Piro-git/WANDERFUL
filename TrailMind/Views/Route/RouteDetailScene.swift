import SwiftUI

// MARK: Illustration palette

/// The route detail's drawn pieces use the same fixed ink-and-fill palette as the
/// home scene and mascot assets, so stickers look identical in light and dark mode.
enum WanderfulSticker {
    static let ink = Color(red: 0x1F / 255, green: 0x2B / 255, blue: 0x25 / 255)
    static let inkSecondary = Color(red: 0x56 / 255, green: 0x64 / 255, blue: 0x5C / 255)
    static let cream = Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xE6 / 255)
    static let sand = Color(red: 0xE9 / 255, green: 0xD3 / 255, blue: 0xA6 / 255)
    static let sun = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0x6B / 255)
    static let mint = Color(red: 0xA6 / 255, green: 0xD3 / 255, blue: 0xBD / 255)
    static let skyLight = Color(red: 0xE2 / 255, green: 0xF3 / 255, blue: 0xEA / 255)
    static let skyDeep = Color(red: 0xCD / 255, green: 0xE9 / 255, blue: 0xD8 / 255)
    static let valley = Color(red: 0x5C / 255, green: 0x9E / 255, blue: 0x7B / 255)
    static let forest = Color(red: 0x2F / 255, green: 0x6E / 255, blue: 0x4C / 255)
    static let leaf = Color(red: 0x7D / 255, green: 0xBB / 255, blue: 0x6A / 255)
    static let trunk = Color(red: 0x6B / 255, green: 0x46 / 255, blue: 0x30 / 255)
    static let ember = Color(red: 0xE0 / 255, green: 0x70 / 255, blue: 0x3F / 255)
}

/// A drawn card: flat fill, ink outline and a hard ink "ground" shadow.
struct WanderfulStickerBackground<Fill: ShapeStyle>: ViewModifier {
    let fill: Fill
    var cornerRadius: CGFloat = 22
    var lift: CGFloat = 3

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(WanderfulSticker.ink).offset(y: lift)
                    shape.fill(fill)
                }
            }
            .overlay { shape.strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
    }
}

extension View {
    func wanderfulSticker<Fill: ShapeStyle>(_ fill: Fill, cornerRadius: CGFloat = 22, lift: CGFloat = 3) -> some View {
        modifier(WanderfulStickerBackground(fill: fill, cornerRadius: cornerRadius, lift: lift))
    }
}

/// White section titles on the valley, matching the home screen's sections.
struct ValleySectionTitle: View {
    let title: String
    var trailing: String? = nil
    var trailingAction: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing, let trailingAction {
                Button(action: trailingAction) {
                    Text(trailing)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: Drawn scenery

/// The home scene's fir tree: ink outline, one flat crown colour.
struct InkTree: View {
    var crown: Color = WanderfulSticker.forest

    var body: some View {
        Canvas { context, size in
            let sx = size.width / 40, sy = size.height / 80
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
            let trunk = Path(CGRect(x: 17 * sx, y: 58 * sy, width: 6 * sx, height: 18 * sy))
            context.fill(trunk, with: .color(WanderfulSticker.trunk))
            context.stroke(trunk, with: .color(WanderfulSticker.ink), lineWidth: 1.4)
            var crownPath = Path()
            crownPath.move(to: point(20, 4))
            for (x, y) in [(36.0, 40.0), (28, 38), (38, 62), (2, 62), (12, 38), (4, 40)] {
                crownPath.addLine(to: point(x, y))
            }
            crownPath.closeSubpath()
            context.fill(crownPath, with: .color(crown))
            context.stroke(crownPath, with: .color(WanderfulSticker.ink),
                           style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
        .aspectRatio(0.5, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Hand-drawn ridge that lets the photo hero sink into the valley green.
struct RouteDetailRidge: View {
    @Environment(TrailTheme.self) private var theme
    static let height: CGFloat = 56

    private static let outline: [CGPoint] = [
        CGPoint(x: -4, y: 52), CGPoint(x: 46, y: 26), CGPoint(x: 80, y: 44), CGPoint(x: 136, y: 10),
        CGPoint(x: 184, y: 38), CGPoint(x: 218, y: 24), CGPoint(x: 268, y: 46), CGPoint(x: 308, y: 30),
        CGPoint(x: 328, y: 38)
    ]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scaled = Self.outline.map { CGPoint(x: $0.x * size.width / 320, y: $0.y * size.height / 80) }
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.addLines(scaled)
                    path.addLine(to: CGPoint(x: size.width + 8, y: size.height + 2))
                    path.addLine(to: CGPoint(x: -8, y: size.height + 2))
                    path.closeSubpath()
                }
                .fill(theme.valleyTop)
                Path { $0.addLines(scaled) }
                    .stroke(WanderfulSticker.ink, style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
                InkTree()
                    .frame(height: size.height * 0.48)
                    .position(x: size.width * 0.08, y: size.height * 0.42)
                InkTree()
                    .frame(height: size.height * 0.42)
                    .position(x: size.width * 0.9, y: size.height * 0.4)
            }
        }
        .frame(height: Self.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: Stats

/// Distance, time and climb as the home screen's glass tiles with cream icon discs.
struct RouteDetailStatsRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: TrailRoute
    let copy: RouteLocalizedCopy

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            stat(icon: WanderfulIcon(activity: route.activity), value: copy.distance, label: copy.text("Distance", "Strecke"))
            stat(icon: .clock, value: copy.duration, label: copy.text("Time", "Zeit"))
            stat(icon: .ascent, value: copy.climb, label: copy.text("Climb", "Aufstieg"))
        }
    }

    private func stat(icon: WanderfulIcon, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            WanderfulIconDisc(icon: icon, diameter: 36, iconSize: 22)
                .overlay { Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption.weight(.semibold))
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .valleyGroup()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }
}

// MARK: Next steps

/// What can be done with a finished route, as small cream buttons under its numbers.
struct RouteDetailNextSteps: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let copy: RouteLocalizedCopy
    var onAdjust: (() -> Void)?
    /// The outing this route is part of.
    var outing: Outing?
    var onOuting: (() -> Void)?

    var body: some View {
        if onAdjust != nil || onOuting != nil {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                if let onAdjust {
                    Button(action: onAdjust) { Label(copy.text("Adjust", "Anpassen"), systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                        .accessibilityHint(copy.text("Change the way by hand or in your own words.", "Ändere den Weg von Hand oder mit deinen Worten."))
                        .accessibilityIdentifier("route.adjust")
                }
                if let onOuting {
                    Button(action: onOuting) {
                        Label(outing == nil ? copy.text("To outing", "In Ausflug") : copy.text("In outing", "Im Ausflug"),
                              systemImage: outing == nil ? "calendar.badge.plus" : "calendar.badge.checkmark")
                    }
                    .accessibilityHint(outing.map(\.title) ?? copy.text("Choose an outing and a day.", "Wähle einen Ausflug und einen Tag."))
                    .accessibilityIdentifier("route.outing")
                }
            }
            .buttonStyle(CreamStepStyle())
        }
    }
}

/// A small cream button with an ink outline that sinks when pressed, like the export button.
private struct CreamStepStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(CreamStepLabel())
            .font(.system(.subheadline, design: .rounded, weight: .heavy))
            .foregroundStyle(WanderfulSticker.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .wanderfulSticker(WanderfulSticker.cream, cornerRadius: 18, lift: configuration.isPressed ? 0 : 3)
            .offset(y: configuration.isPressed ? 3 : 0)
            .contentShape(.rect)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

private struct CreamStepLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.imageScale(.medium).accessibilityHidden(true)
            configuration.title.lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 8)
    }
}

// MARK: Elevation landscape

/// The real elevation profile, drawn as a small hill with sun, firs and a summit
/// flag. The curve is the measured profile; the scenery only frames it.
struct RouteElevationLandscape: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let route: TrailRoute
    let copy: RouteLocalizedCopy
    let landmarks: RouteDetailInsights.ElevationLandmarks?
    let onOpen: () -> Void

    private var values: [Double] { route.elevationProfile }
    private var summitIndex: Int { values.indices.max { values[$0] < values[$1] } ?? 0 }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                scene
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .wanderfulSticker(LinearGradient(colors: [WanderfulSticker.skyLight, WanderfulSticker.skyDeep],
                                                     startPoint: .top, endPoint: .bottom))
                if let caption {
                    Text(caption)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.text("Elevation profile", "Höhenprofil"))
        .accessibilityValue([copy.text("Climb \(copy.climb)", "Aufstieg \(copy.climb)"), caption].compactMap { $0 }.joined(separator: ". "))
        .accessibilityHint(copy.text("Opens the detailed profile", "Öffnet das genaue Profil"))
        .accessibilityIdentifier("route.elevation")
    }

    private var caption: String? {
        guard let landmarks else { return nil }
        var parts = [copy.text("Highest point \(meters(landmarks.summitMeters)) at km \(copy.number(round1(landmarks.summitKilometers)))",
                               "Höchster Punkt \(meters(landmarks.summitMeters)) bei km \(copy.number(round1(landmarks.summitKilometers)))")]
        if let climb = landmarks.steepestClimbStartKilometers {
            parts.append(copy.text("steepest climb from km \(copy.number(round1(climb)))",
                                   "steilster Anstieg ab km \(copy.number(round1(climb)))"))
        }
        return parts.joined(separator: " · ")
    }

    private func round1(_ value: Double) -> Double { (value * 10).rounded() / 10 }
    private func meters(_ value: Double) -> String { "\(Int(value.rounded()).formatted(.number.locale(copy.language.locale))) m" }

    private var scene: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let hill = ElevationHillShape(values: values, topInset: 34, bottomInset: 22)
            let summit = hill.point(at: summitIndex, in: CGRect(origin: .zero, size: size))
            ZStack(alignment: .topLeading) {
                Circle()
                    .fill(WanderfulSticker.sun)
                    .overlay { Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 2) }
                    .frame(width: 26, height: 26)
                    .position(x: size.width - 34, y: 28)
                hill.fill(WanderfulSticker.mint)
                hill.outline.stroke(WanderfulSticker.ink, style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
                hill.outline.stroke(WanderfulSticker.sand, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [1, 9]))
                    .padding(.top, 5)
                InkTree().frame(height: 30).position(x: size.width * 0.46, y: size.height - 30)
                InkTree().frame(height: 24).position(x: size.width * 0.8, y: size.height - 27)
                GroundStrip()
                    .frame(height: 18)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                SummitFlag()
                    .frame(width: 18, height: 26)
                    .position(x: summit.x + 8, y: summit.y - 13)
                WanderfulMascot()
                    .frame(width: 24)
                    .position(x: 20, y: size.height - 34)
                HStack {
                    Text("Start")
                    Spacer()
                    Text(copy.distance)
                }
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 2)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Elevation values scaled into a filled hill; `outline` is the open top line.
struct ElevationHillShape: Shape {
    let values: [Double]
    var topInset: CGFloat
    var bottomInset: CGFloat

    func point(at index: Int, in rect: CGRect) -> CGPoint {
        guard values.count > 1, values.indices.contains(index) else { return CGPoint(x: rect.minX, y: rect.maxY - bottomInset) }
        let low = values.min() ?? 0, high = values.max() ?? 1
        let span = max(high - low, 1)
        let usable = rect.height - topInset - bottomInset
        let x = rect.minX + rect.width * CGFloat(index) / CGFloat(values.count - 1)
        // Flat routes stay low on the card instead of filling it.
        let normalized = CGFloat((values[index] - low) / span) * min(1, CGFloat(span / 60))
        return CGPoint(x: x, y: rect.maxY - bottomInset - usable * (0.15 + 0.85 * normalized))
    }

    func path(in rect: CGRect) -> Path {
        var path = linePath(in: rect)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }

    var outline: some Shape { HillOutline(hill: self) }

    fileprivate func linePath(in rect: CGRect) -> Path {
        Path { path in
            guard values.count > 1 else { return }
            path.move(to: point(at: 0, in: rect))
            for index in values.indices.dropFirst() { path.addLine(to: point(at: index, in: rect)) }
        }
    }
}

private struct HillOutline: Shape {
    let hill: ElevationHillShape
    func path(in rect: CGRect) -> Path { hill.linePath(in: rect) }
}

private struct GroundStrip: View {
    var body: some View {
        let ground = Path { path in
            path.move(to: CGPoint(x: -4, y: 8))
            path.addQuadCurve(to: CGPoint(x: 160, y: 4), control: CGPoint(x: 80, y: -2))
            path.addQuadCurve(to: CGPoint(x: 330, y: 6), control: CGPoint(x: 240, y: 10))
            path.addLine(to: CGPoint(x: 330, y: 30))
            path.addLine(to: CGPoint(x: -4, y: 30))
            path.closeSubpath()
        }
        GeometryReader { proxy in
            ground
                .applying(CGAffineTransform(scaleX: proxy.size.width / 320, y: 1))
                .fill(WanderfulSticker.valley)
            ground
                .applying(CGAffineTransform(scaleX: proxy.size.width / 320, y: 1))
                .stroke(WanderfulSticker.ink, lineWidth: 2)
        }
    }
}

private struct SummitFlag: View {
    var body: some View {
        Canvas { context, size in
            var pole = Path()
            pole.move(to: CGPoint(x: 1, y: size.height))
            pole.addLine(to: CGPoint(x: 1, y: 0))
            context.stroke(pole, with: .color(WanderfulSticker.ink), lineWidth: 2)
            var flag = Path()
            flag.move(to: CGPoint(x: 1, y: 1))
            flag.addLine(to: CGPoint(x: size.width, y: 1))
            flag.addLine(to: CGPoint(x: size.width - 4, y: 6))
            flag.addLine(to: CGPoint(x: size.width, y: 11))
            flag.addLine(to: CGPoint(x: 1, y: 11))
            flag.closeSubpath()
            context.fill(flag, with: .color(WanderfulSticker.ember))
            context.stroke(flag, with: .color(WanderfulSticker.ink), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
    }
}

// MARK: Trail Buddy

/// Trail Buddy tells the route in one or two sentences from the measured story.
struct RouteBuddyNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            WanderfulMascot()
                .frame(width: 54)
                .padding(.bottom, -2)
            Text(text)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(WanderfulSticker.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background {
                    ZStack {
                        SideSpeechBubbleShape().fill(WanderfulSticker.ink).offset(y: 3)
                        SideSpeechBubbleShape().fill(WanderfulSticker.cream)
                        SideSpeechBubbleShape().stroke(WanderfulSticker.ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    }
                }
                .padding(.leading, 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route.buddyNote")
    }
}

/// A rounded bubble with its tail on the leading edge, near the bottom, pointing at the mascot.
struct SideSpeechBubbleShape: Shape {
    var cornerRadius: CGFloat = 22
    var tailSize: CGFloat = 9

    func path(in rect: CGRect) -> Path {
        let radius = min(cornerRadius, rect.height / 2)
        let tailY = max(rect.minY + radius + tailSize, rect.maxY - radius - tailSize)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
        path.addLine(to: CGPoint(x: rect.minX, y: tailY + tailSize))
        path.addLine(to: CGPoint(x: rect.minX - tailSize, y: tailY))
        path.addLine(to: CGPoint(x: rect.minX, y: tailY - tailSize))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: radius)
        path.closeSubpath()
        return path
    }
}

// MARK: Wish badges

struct RouteWishBadge: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    /// Checked against the calculated route or mapped places; otherwise only requested.
    let isVerified: Bool
    let symbol: String
}

extension RouteLocalizedCopy {
    /// Short patches for the request: measured fits and checked places are filled,
    /// wishes the route data cannot confirm stay dashed.
    func wishBadges() -> [RouteWishBadge] {
        var badges: [RouteWishBadge] = []
        let verified = route.isVerifiedRoutedResult
        if let metadata = route.planningMetadata {
            if let target = metadata.targetDistanceKm {
                badges.append(RouteWishBadge(id: "distance", title: text("About ", "Ca. ") + distance(target), detail: distance,
                    isVerified: verified && metadata.distanceFit(actualDistanceKm: route.distanceKilometers) == .withinTolerance,
                    symbol: "ruler"))
            }
            if let minutes = metadata.targetDurationMinutes, route.durationHours.isFinite, (0...8_760).contains(route.durationHours) {
                badges.append(RouteWishBadge(id: "duration",
                    title: text("About ", "Ca. ") + RouteDisplayFormat.duration(seconds: Double(minutes) * 60, language: language),
                    detail: duration,
                    isVerified: verified && metadata.durationFit(actualDurationMinutes: Int((route.durationHours * 60).rounded())) == .withinTolerance,
                    symbol: "clock"))
            }
            if metadata.routeType == route.routeType, verified {
                badges.append(RouteWishBadge(id: "routeType", title: routeType,
                    detail: route.routeType == .loop ? text("Start = finish", "Start = Ziel") : text("Mapped route", "Kartierte Route"),
                    isVerified: true, symbol: route.routeType == .loop ? "arrow.triangle.2.circlepath" : "arrow.right"))
            }
            if let difficulty = metadata.requestedDifficultySummary {
                badges.append(RouteWishBadge(id: "difficulty", title: difficulty, detail: text("Requested only", "Nur gewünscht"),
                                             isVerified: false, symbol: "figure.hiking"))
            }
        }
        if let coverage = route.wishCoverage, !coverage.items.isEmpty {
            for item in coverage.items {
                badges.append(RouteWishBadge(id: "wish." + item.id, title: wishTitle(item),
                    detail: item.isMet ? shortMetDetail(item) : text("Not confirmed", "Nicht bestätigt"),
                    isVerified: item.isMet, symbol: item.kind.map(Self.symbol) ?? "mappin"))
            }
        }
        // Woods and water lie around the way and are never listed among the checked places.
        let namesPlaces = route.wishCoverage?.items.isEmpty == false
        for feature in route.planningMetadata?.desiredFeatures ?? [] where !namesPlaces || feature == .forest || feature == .water {
            let share = verified ? mappedShare(of: feature) : nil
            badges.append(RouteWishBadge(id: "feature.\(feature)", title: wishTitle(feature),
                detail: share.map { text("About \($0.percent)% on the map", "Ca. \($0.percent)\u{00A0}% laut Karte") } ?? text("Requested only", "Nur gewünscht"),
                isVerified: share?.isEnough ?? false, symbol: Self.symbol(feature)))
        }
        return badges
    }

    /// Sampled against mapped woodland and water. A small share is shown, but does not count
    /// as met: half a walk in the woods is a forest walk, a sixth of it beside water is a lot.
    private func mappedShare(of feature: DesiredFeature) -> (percent: Int, isEnough: Bool)? {
        switch feature {
        case .forest: route.guideStory?.forestPercent.map { ($0, $0 >= 50) }
        case .water: route.guideStory?.waterPercent.map { ($0, $0 >= 15) }
        case .viewpoint, .quiet, .sunset: nil
        }
    }

    private static func symbol(_ feature: DesiredFeature) -> String {
        switch feature {
        case .forest: "tree"
        case .water: "water.waves"
        case .viewpoint, .quiet, .sunset: "sparkle"
        }
    }

    private func wishTitle(_ feature: DesiredFeature) -> String {
        switch feature {
        case .viewpoint: text("Views", "Aussicht")
        case .forest: text("Forest", "Wald")
        case .water: text("Water", "Wasser")
        case .quiet: text("Quiet route", "Ruhige Route")
        case .sunset: text("Sunset", "Sonnenuntergang")
        }
    }

    private func shortMetDetail(_ item: RouteWishCoverage.Item) -> String {
        guard let place = item.place else { return text("On the route", "Auf der Route") }
        if let along = place.alongRouteMeters {
            let km = (along / 1_000).formatted(.number.precision(.fractionLength(1)).locale(language.locale))
            return text("at km\u{00A0}\(km)", "bei km\u{00A0}\(km)")
        }
        return item.type == .kind ? place.name : text("On the route", "Auf der Route")
    }

    static func symbol(_ kind: WishKind) -> String {
        switch kind {
        case .viewpoint: "binoculars"
        case .peak: "mountain.2"
        case .waterfall: "drop"
        case .lake: "water.waves"
        case .hut: "house"
        case .landmark: "building.columns"
        case .castle: "building.2"
        case .cave: "circle.bottomhalf.filled"
        case .gorge: "arrow.down.right.and.arrow.up.left"
        case .rock: "triangle"
        case .food: "fork.knife"
        case .swimming: "figure.pool.swim"
        case .spring: "drop.circle"
        }
    }
}

struct RouteWishBadgesView: View {
    let badges: [RouteWishBadge]
    let copy: RouteLocalizedCopy

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            WrappingChipLayout(spacing: 10) {
                ForEach(badges) { badge in
                    badgeView(badge)
                }
            }
            .padding(.top, 6)
            Text(copy.text("✓ checked on the calculated route · dashed = requested, not confirmed",
                           "✓ an der berechneten Route geprüft · gestrichelt = gewünscht, nicht bestätigt"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route.wishBadges")
    }

    @ViewBuilder
    private func badgeView(_ badge: RouteWishBadge) -> some View {
        let content = HStack(spacing: 8) {
            Image(systemName: badge.symbol)
                .font(.footnote.weight(.bold))
                .frame(width: 28, height: 28)
                .background(badge.isVerified ? Color.white : Color.white.opacity(0.14), in: Circle())
                .overlay {
                    Circle().strokeBorder(badge.isVerified ? WanderfulSticker.ink : .white.opacity(0.7),
                                          style: StrokeStyle(lineWidth: 1.5, dash: badge.isVerified ? [] : [3, 3]))
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(badge.title).font(.system(.subheadline, design: .rounded, weight: .heavy))
                Text(badge.detail).font(.caption2.weight(.bold)).opacity(0.75)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 7)
        .padding(.trailing, 12)
        .padding(.vertical, 7)

        Group {
            if badge.isVerified {
                content
                    .foregroundStyle(WanderfulSticker.ink)
                    .wanderfulSticker(WanderfulSticker.cream, cornerRadius: 17, lift: 2)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.black))
                            .foregroundStyle(WanderfulSticker.ink)
                            .frame(width: 20, height: 20)
                            .background(WanderfulSticker.sun, in: Circle())
                            .overlay { Circle().strokeBorder(WanderfulSticker.ink, lineWidth: 1.5) }
                            .offset(x: 7, y: -7)
                    }
            } else {
                content
                    .foregroundStyle(.white)
                    .overlay {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([badge.isVerified ? copy.text("Confirmed", "Bestätigt") : copy.text("Requested, not confirmed", "Gewünscht, nicht bestätigt"),
                             badge.title, badge.detail].joined(separator: ". "))
        .accessibilityIdentifier("route.wishBadge.\(badge.id)")
    }
}
