import SwiftUI

nonisolated enum BuddyPose: String, Sendable { case wave, map, walk, jump, oops }

nonisolated enum BuddyMotion: Equatable {
    /// A drawing that never moves, for lists and small sizes.
    case still
    /// Breathes, blinks and now and then waves or hops.
    case lively
    /// Walks on the spot; the landscape behind moves.
    case walking
}

extension EnvironmentValues {
    /// Off while a screen is kept alive in the background, and in UI tests that wait for a quiet screen.
    @Entry var buddyMovesFreely = true
}

/// Trail Buddy, drawn from its parts. Decorative: it never carries information
/// that isn't also given in text.
struct BuddyView: View {
    var pose: BuddyPose = .wave
    /// Nil shows the person's own Buddy.
    var look: BuddyLook?
    var motion: BuddyMotion = .still
    /// Change this value to make Buddy hop once, for example after a successful edit.
    var cheer = 0

    @Environment(BuddyLookStore.self) private var store: BuddyLookStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyMovesFreely) private var movesFreely

    static let aspectRatio: CGFloat = 200 / 210

    var body: some View {
        let shown = look ?? store?.look ?? .classic
        Group {
            if motion == .still || reduceMotion || !movesFreely {
                BuddyFigure(pose: pose, look: shown)
            } else {
                MovingBuddy(pose: pose, look: shown, motion: motion, cheer: cheer)
            }
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Everything that can move, as plain numbers.
nonisolated struct BuddyJoints: Equatable {
    var arm: Angle = .zero
    var legs: Angle = .zero
    var blink: CGFloat = 1
    var companion: CGFloat = 0
}

/// The figure's layers from back to front.
struct BuddyFigure: View {
    let pose: BuddyPose
    let look: BuddyLook
    var joints = BuddyJoints()
    var showsShadow = true

    var body: some View {
        let art = BuddyArt.shared
        if let drawing = art.poses[pose.rawValue] {
            let dye = art.dye(look.color)
            let face = art.faces[drawing.face]
            ZStack {
                if showsShadow { layer("shadow", drawing.shadow, dye, art) }
                layer("back", drawing.back, dye, art)
                part("leg-back", drawing, dye, art, angle: joints.legs, pivot: CGPoint(x: 84, y: 160))
                part("leg-front", drawing, dye, art, angle: -joints.legs, pivot: CGPoint(x: 120, y: 160))
                part("arm", drawing, dye, art, angle: joints.arm, pivot: CGPoint(x: 44, y: 141))
                part("arm-2", drawing, dye, art, angle: -joints.arm, pivot: CGPoint(x: 156, y: 141))
                layer("body", art.body + (face?.face ?? []), dye, art, drawing.stand)
                if let eyes = face?.eyes, !eyes.isEmpty {
                    layer("eyes", eyes, dye, art, drawing.stand)
                        .scaleEffect(x: 1, y: joints.blink, anchor: anchor(CGPoint(x: 99, y: 93).applying(drawing.stand), art))
                }
                if let outfit = look.outfit { layer(outfit.rawValue, art.outfits[outfit.rawValue] ?? [], dye, art, drawing.stand) }
                if let headwear = look.headwear { layer(headwear.rawValue, art.heads[headwear.rawValue] ?? [], dye, art, drawing.stand) }
                layer("front", drawing.front, dye, art)
                if let companion = look.companion {
                    layer(companion.rawValue, drawing.friends[companion.rawValue] ?? [], dye, art)
                        .visualEffect { [lift = joints.companion] content, proxy in content.offset(y: -lift * proxy.size.height * 0.03) }
                }
            }
            .aspectRatio(BuddyView.aspectRatio, contentMode: .fit)
        }
    }

    private func layer(_ name: String, _ shapes: [BuddyArt.Shape], _ dye: BuddyArt.Dye, _ art: BuddyArt, _ transform: CGAffineTransform = .identity) -> some View {
        BuddyShapes(key: "\(pose.rawValue)/\(name)/\(look.color.rawValue)", shapes: shapes, dye: dye, box: art.box, transform: transform).equatable()
    }

    @ViewBuilder
    private func part(_ name: String, _ drawing: BuddyArt.Pose, _ dye: BuddyArt.Dye, _ art: BuddyArt, angle: Angle, pivot: CGPoint) -> some View {
        if let shapes = drawing.parts[name] {
            layer(name, shapes, dye, art).rotationEffect(angle, anchor: anchor(pivot, art))
        }
    }

    private func anchor(_ point: CGPoint, _ art: BuddyArt) -> UnitPoint {
        UnitPoint(x: (point.x - art.box.minX) / art.box.width, y: (point.y - art.box.minY) / art.box.height)
    }
}

/// Small, varied movements with quiet pauses in between.
private struct MovingBuddy: View {
    let pose: BuddyPose
    let look: BuddyLook
    let motion: BuddyMotion
    let cheer: Int

    @State private var joints = BuddyJoints()
    @State private var breathes = false
    @State private var steps = false
    @State private var hops = 0

    private struct Hop { var lift: CGFloat = 0; var width: CGFloat = 1; var height: CGFloat = 1; var lean: Angle = .zero }

    var body: some View {
        BuddyFigure(pose: pose, look: look, joints: joints)
            .scaleEffect(x: breathes ? 1.012 : 1, y: breathes ? 0.984 : 1, anchor: Self.feet)
            .rotationEffect(motion == .walking ? .degrees(steps ? 2.5 : -2.5) : .zero, anchor: Self.feet)
            .visualEffect { [steps, motion] content, proxy in
                content.offset(y: motion == .walking && steps ? -proxy.size.height * 0.03 : 0)
            }
            .keyframeAnimator(initialValue: Hop(), trigger: hops) { content, hop in
                content
                    .scaleEffect(x: hop.width, y: hop.height, anchor: Self.feet)
                    .rotationEffect(hop.lean, anchor: Self.feet)
                    .visualEffect { view, proxy in view.offset(y: -hop.lift * proxy.size.height) }
            } keyframes: { _ in
                KeyframeTrack(\.height) {
                    CubicKeyframe(0.9, duration: 0.12)
                    CubicKeyframe(1.05, duration: 0.14)
                    CubicKeyframe(1, duration: 0.18)
                    CubicKeyframe(0.93, duration: 0.1)
                    SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.width) {
                    CubicKeyframe(1.06, duration: 0.12)
                    CubicKeyframe(0.97, duration: 0.14)
                    CubicKeyframe(1, duration: 0.18)
                    CubicKeyframe(1.05, duration: 0.1)
                    SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.lift) {
                    CubicKeyframe(0, duration: 0.12)
                    CubicKeyframe(0.13, duration: 0.17)
                    CubicKeyframe(0, duration: 0.17)
                    CubicKeyframe(0, duration: 0.4)
                }
                KeyframeTrack(\.lean) {
                    CubicKeyframe(.zero, duration: 0.12)
                    CubicKeyframe(.degrees(hops.isMultiple(of: 2) ? 4 : -4), duration: 0.17)
                    CubicKeyframe(.zero, duration: 0.17)
                }
            }
            .onChange(of: cheer) { _, _ in hops += 1 }
            .task(id: motion) { await live() }
    }

    private nonisolated static let feet = UnitPoint(x: 0.5, y: 0.94)

    private func live() async {
        if motion == .walking {
            withAnimation(.easeInOut(duration: 0.36).repeatForever(autoreverses: true)) { steps = true }
            withAnimation(.easeInOut(duration: 0.36).repeatForever(autoreverses: true)) {
                joints.legs = .degrees(-26)
                joints.arm = .degrees(-20)
                joints.companion = 1
            }
        } else {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breathes = true }
        }
        var turn = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 1.4...2.8)))
            guard !Task.isCancelled else { return }
            await blink()
            guard motion == .lively else { continue }
            turn += 1
            // Mostly calm: a gesture on roughly every second pause.
            switch turn % 5 {
            case 1: await wave()
            case 3: hops += 1
            case 4: await flutter()
            default: break
            }
        }
    }

    private func blink() async {
        withAnimation(.easeIn(duration: 0.07)) { joints.blink = 0.08 }
        try? await Task.sleep(for: .milliseconds(110))
        withAnimation(.easeOut(duration: 0.1)) { joints.blink = 1 }
    }

    private func wave() async {
        guard pose == .wave || pose == .jump else { return }
        for angle in [16.0, -8, 16, -8, 0] {
            withAnimation(.easeInOut(duration: 0.2)) { joints.arm = .degrees(angle) }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func flutter() async {
        for lift in [1.0, 0.2, 1, 0] {
            withAnimation(.easeInOut(duration: 0.22)) { joints.companion = lift }
            try? await Task.sleep(for: .milliseconds(220))
        }
    }
}

/// A round close-up for lists, votes and map markers.
struct BuddyAvatar: View {
    /// Nil shows the person's own Buddy.
    var look: BuddyLook?
    var size: CGFloat = 44
    var background: Color?

    @Environment(BuddyLookStore.self) private var store: BuddyLookStore?
    @Environment(TrailTheme.self) private var theme

    var body: some View {
        let look = look ?? store?.look ?? .classic
        BuddyPortrait(look: look)
            .padding(size * 0.03)
            .frame(width: size, height: size)
            .background(background ?? theme.surface, in: Circle())
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

struct BuddyPortrait: View {
    let look: BuddyLook

    var body: some View {
        let art = BuddyArt.shared
        let dye = art.dye(look.color)
        let box = look.headwear == nil ? art.plainPortrait : art.hatPortrait
        let stand = CGAffineTransform(translationX: 100, y: 176).rotated(by: -2.5 * .pi / 180).translatedBy(x: -100, y: -176)
        let face = art.faces["happy"]
        let shapes = art.body + (face?.face ?? []) + (face?.eyes ?? [])
            + (look.outfit.flatMap { art.outfits[$0.rawValue] } ?? [])
            + (look.headwear.flatMap { art.heads[$0.rawValue] } ?? [])
        BuddyShapes(
            key: "portrait/\(look.color.rawValue)/\(look.outfit?.rawValue ?? "")/\(look.headwear?.rawValue ?? "")",
            shapes: shapes, dye: dye, box: box, transform: stand
        )
        .equatable()
        .aspectRatio(box.width / box.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
