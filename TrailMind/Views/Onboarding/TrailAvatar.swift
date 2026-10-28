import SwiftUI
import UIKit

/// The ten profile avatars. Each shows its 3D artwork from the asset catalog
/// (`Avatar01`…`Avatar10`) once added, and a tinted symbol until then.
struct TrailAvatar: Identifiable, Equatable, Sendable {
    let id: String
    let assetName: String
    let germanName: String
    let englishName: String
    let symbol: String
    let accent: Color

    func name(german: Bool) -> String { german ? germanName : englishName }

    static let all: [TrailAvatar] = [
        TrailAvatar(id: "gams", assetName: "Avatar01", germanName: "Gams", englishName: "Chamois",
                    symbol: "mountain.2.fill", accent: Color(red: 0.44, green: 0.68, blue: 0.84)),
        TrailAvatar(id: "fuchs", assetName: "Avatar02", germanName: "Fuchs", englishName: "Fox",
                    symbol: "pawprint.fill", accent: Color(red: 0.86, green: 0.47, blue: 0.24)),
        TrailAvatar(id: "uhu", assetName: "Avatar03", germanName: "Uhu", englishName: "Eagle owl",
                    symbol: "bird.fill", accent: Color(red: 0.30, green: 0.42, blue: 0.80)),
        TrailAvatar(id: "murmeltier", assetName: "Avatar04", germanName: "Murmeltier", englishName: "Marmot",
                    symbol: "sun.max.fill", accent: Color(red: 0.88, green: 0.48, blue: 0.62)),
        TrailAvatar(id: "baer", assetName: "Avatar05", germanName: "Braunbär", englishName: "Brown bear",
                    symbol: "tree.fill", accent: Color(red: 0.70, green: 0.22, blue: 0.30)),
        TrailAvatar(id: "dachs", assetName: "Avatar06", germanName: "Dachs", englishName: "Badger",
                    symbol: "flashlight.on.fill", accent: Color(red: 0.58, green: 0.50, blue: 0.80)),
        TrailAvatar(id: "gipfel", assetName: "Avatar07", germanName: "Gipfel", englishName: "Summit",
                    symbol: "flag.fill", accent: Color(red: 0.95, green: 0.45, blue: 0.16)),
        TrailAvatar(id: "huette", assetName: "Avatar08", germanName: "Hütte", englishName: "Mountain hut",
                    symbol: "house.lodge.fill", accent: Color(red: 0.84, green: 0.65, blue: 0.18)),
        TrailAvatar(id: "wanderschuh", assetName: "Avatar09", germanName: "Wanderschuh", englishName: "Trail boot",
                    symbol: "shoeprints.fill", accent: Color(red: 0.36, green: 0.55, blue: 0.24)),
        TrailAvatar(id: "laterne", assetName: "Avatar10", germanName: "Laterne", englishName: "Lantern",
                    symbol: "lamp.table.fill", accent: Color(red: 0.36, green: 0.74, blue: 0.62))
    ]

    static func avatar(id: String?) -> TrailAvatar? {
        all.first { $0.id == id }
    }
}

struct TrailAvatarView: View {
    let avatar: TrailAvatar
    var size: CGFloat = 64

    var body: some View {
        Group {
            if UIImage(named: avatar.assetName) != nil {
                Image(avatar.assetName)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: avatar.symbol)
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(avatar.accent.gradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
