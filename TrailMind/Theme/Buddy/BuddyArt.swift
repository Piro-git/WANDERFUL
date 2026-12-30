import SwiftUI

/// The figure's flat vector parts, exported by `docs/design/mascot/export_app.py`.
/// Colour, clothes, companion and pose are separate layers, so every combination
/// comes from one small file.
struct BuddyArt {
    struct Shape {
        enum Paint { case fixed(Color), body, flank, cheek }
        let path: Path
        let fill: Paint?
        let stroke: Paint?
        let style: StrokeStyle
        let opacity: Double
    }
    struct Dye { let body, flank, cheek: Color }
    struct Face { let face, eyes: [Shape] }
    struct Pose {
        let stand: CGAffineTransform
        let face: String
        let shadow, back, front: [Shape]
        let parts, friends: [String: [Shape]]
    }

    let box: CGRect
    let plainPortrait, hatPortrait: CGRect
    let dyes: [String: Dye]
    let body: [Shape]
    let faces: [String: Face]
    let poses: [String: Pose]
    let heads, outfits: [String: [Shape]]

    static let shared: BuddyArt = {
        guard let url = Bundle.main.url(forResource: "BuddyArt", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            assertionFailure("BuddyArt.json is missing or damaged")
            return BuddyArt(File.empty)
        }
        return BuddyArt(file)
    }()

    private init(_ file: File) {
        func rect(_ v: [Double]) -> CGRect { v.count == 4 ? CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) : .init(x: 0, y: 0, width: 200, height: 210) }
        func shapes(_ list: [Entry]) -> [Shape] { list.map(\.shape) }
        box = rect(file.box)
        plainPortrait = rect(file.portrait["plain"] ?? [])
        hatPortrait = rect(file.portrait["hat"] ?? [])
        dyes = file.colors.compactMapValues { $0.count == 3 ? Dye(body: Color(hex: $0[0]), flank: Color(hex: $0[1]), cheek: Color(hex: $0[2])) : nil }
        body = shapes(file.body)
        faces = file.faces.mapValues { Face(face: shapes($0.face), eyes: shapes($0.eyes)) }
        poses = file.poses.mapValues { pose in
            let m = pose.stand
            return Pose(
                stand: m.count == 6 ? CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5]) : .identity,
                face: pose.face, shadow: shapes(pose.shadow), back: shapes(pose.back), front: shapes(pose.front),
                parts: pose.parts.mapValues(shapes), friends: pose.friends.mapValues(shapes)
            )
        }
        heads = file.heads.mapValues(shapes)
        outfits = file.outfits.mapValues(shapes)
    }

    func dye(_ color: BuddyColor) -> Dye {
        dyes[color.rawValue] ?? Dye(body: .green, flank: .green, cheek: .pink)
    }

    // MARK: File format

    private struct File: Decodable {
        struct FaceFile: Decodable { let face, eyes: [Entry] }
        struct PoseFile: Decodable {
            let stand: [Double]
            let face: String
            let shadow, back, front: [Entry]
            let parts, friends: [String: [Entry]]
        }
        let box: [Double]
        let portrait: [String: [Double]]
        let colors: [String: [String]]
        let body: [Entry]
        let faces: [String: FaceFile]
        let poses: [String: PoseFile]
        let heads, outfits: [String: [Entry]]
        static let empty = File(box: [], portrait: [:], colors: [:], body: [], faces: [:], poses: [:], heads: [:], outfits: [:])
    }

    /// `[path, fill, stroke, width, dash, opacity]`, shortened from the end.
    private struct Entry: Decodable {
        let shape: Shape
        init(from decoder: Decoder) throws {
            var values = try decoder.unkeyedContainer()
            let path = try values.decode(String.self)
            func paint(_ name: String?) -> Shape.Paint? {
                switch name {
                case nil: nil
                case "body": .body
                case "flank": .flank
                case "cheek": .cheek
                case let hex?: .fixed(Color(hex: hex))
                }
            }
            let fill = values.isAtEnd ? nil : try values.decodeIfPresent(String.self)
            let stroke = values.isAtEnd ? nil : try values.decodeIfPresent(String.self)
            let width = values.isAtEnd ? nil : try values.decodeIfPresent(Double.self)
            let dash = values.isAtEnd ? nil : try values.decodeIfPresent([Double].self)
            let opacity = values.isAtEnd ? nil : try values.decodeIfPresent(Double.self)
            shape = Shape(
                path: Path(flat: path), fill: paint(fill), stroke: paint(stroke),
                style: StrokeStyle(lineWidth: width ?? 0, lineCap: .round, lineJoin: .round, dash: (dash ?? []).map { CGFloat($0) }),
                opacity: opacity ?? 1
            )
        }
    }
}

private extension Color {
    init(hex: String) {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        self.init(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

private extension Path {
    /// Reads absolute M, L, C, Q and Z commands.
    init(flat text: String) {
        self.init()
        var numbers: [CGFloat] = []
        var command: Character?
        var token = ""
        func point(_ index: Int) -> CGPoint { CGPoint(x: numbers[index], y: numbers[index + 1]) }
        func endNumber() {
            if let value = Double(token) { numbers.append(value) }
            token = ""
        }
        func run(_ path: inout Path) {
            switch (command, numbers.count) {
            case ("M", 2): path.move(to: point(0))
            case ("L", 2): path.addLine(to: point(0))
            case ("C", 6): path.addCurve(to: point(4), control1: point(0), control2: point(2))
            case ("Q", 4): path.addQuadCurve(to: point(2), control: point(0))
            case ("Z", _): path.closeSubpath()
            default: break
            }
            numbers.removeAll(keepingCapacity: true)
        }
        for character in text {
            if character.isLetter {
                endNumber()
                run(&self)
                command = character
            } else if character == " " {
                endNumber()
            } else {
                token.append(character)
            }
        }
        endNumber()
        run(&self)
    }
}

/// Draws a list of parts in the figure's coordinates.
struct BuddyShapes: View, Equatable {
    let key: String
    let shapes: [BuddyArt.Shape]
    let dye: BuddyArt.Dye
    let box: CGRect
    var transform: CGAffineTransform = .identity

    // The parts are constants; the key names them.
    static func == (a: BuddyShapes, b: BuddyShapes) -> Bool { a.key == b.key && a.box == b.box && a.transform == b.transform }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / box.width, y: size.height / box.height)
            context.translateBy(x: -box.minX, y: -box.minY)
            context.concatenate(transform)
            for shape in shapes {
                context.opacity = shape.opacity
                if let fill = shape.fill { context.fill(shape.path, with: .color(color(fill))) }
                if let stroke = shape.stroke { context.stroke(shape.path, with: .color(color(stroke)), style: shape.style) }
            }
        }
    }

    private func color(_ paint: BuddyArt.Shape.Paint) -> Color {
        switch paint {
        case .fixed(let color): color
        case .body: dye.body
        case .flank: dye.flank
        case .cheek: dye.cheek
        }
    }
}
