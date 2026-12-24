import AppKit
import LooseThreadsCore
import SwiftUI
import simd

/// The six needles. Each name is a traditional textile dye or cloth.
struct Dye {
    let name: String
    let rgb: SIMD3<Float>
    var color: Color { Color(red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z)) }

    static let all = [
        Dye(name: "Madder", rgb: [0.95, 0.31, 0.27]),
        Dye(name: "Woad", rgb: [0.33, 0.68, 0.98]),
        Dye(name: "Weld", rgb: [0.99, 0.80, 0.22]),
        Dye(name: "Nettle", rgb: [0.45, 0.83, 0.42]),
        Dye(name: "Orchil", rgb: [0.86, 0.48, 0.95]),
        Dye(name: "Linen", rgb: [0.95, 0.92, 0.85]),
    ]
}

extension Audience {
    var rgb: SIMD3<Float> {
        switch self {
        case .me: return [0.62, 0.86, 0.72]
        case .rivals: return [0.96, 0.56, 0.46]
        case .everyone: return [0.93, 0.86, 0.70]
        }
    }
    var color: Color { Color(red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z)) }
}

extension Notion {
    var symbol: String {
        switch self {
        case .quickstitch, .hurry: return "hare.fill"
        case .basting, .drag: return "tortoise.fill"
        case .silk: return "arrow.down.right.and.arrow.up.left"
        case .yarn: return "arrow.up.left.and.arrow.down.right"
        case .thimble: return "shield.fill"
        case .zigzag, .crossStitch: return "arrow.turn.up.right"
        case .openHem: return "arrow.left.arrow.right"
        case .noHems: return "arrow.up.and.down.and.arrow.left.and.right"
        case .insideOut: return "arrow.triangle.2.circlepath"
        case .seamRipper: return "scissors"
        case .buttonJar: return "plus"
        case .moths: return "ladybug.fill"
        case .lampOut: return "lightbulb.slash.fill"
        }
    }
}

enum Palette {
    static let ink = Color(red: 0.045, green: 0.062, blue: 0.12)
    static let cream = Color(red: 0.95, green: 0.92, blue: 0.85)
    static let ochre = Color(red: 0.88, green: 0.63, blue: 0.28)
    static let soft = Color(red: 0.66, green: 0.70, blue: 0.80)
}

enum Type {
    static func body(_ size: CGFloat, heavy: Bool = false) -> Font {
        .custom(heavy ? "AvenirNext-DemiBold" : "AvenirNext-Medium", size: size)
    }
    static func slab(_ size: CGFloat) -> Font { .custom("Rockwell-Bold", size: size) }
}

/// The interface has one design size. All text and spaces grow or shrink with the window.
enum Layout {
    static let design = CGSize(width: 1280, height: 860)

    static func scale(_ size: CGSize) -> CGFloat {
        min(max(min(size.width / design.width, size.height / design.height), 0.7), 2.5)
    }

    /// The height of the score strip above the cloth, in points.
    static func strip(_ size: CGSize) -> CGFloat { 116 * scale(size) }
}

private struct ScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
extension EnvironmentValues {
    var scale: CGFloat {
        get { self[ScaleKey.self] }
        set { self[ScaleKey.self] = newValue }
    }
}
