/// Who feels the effect of a button.
public enum Audience: Int, Sendable { case me, rivals, everyone }

/// An effect that changes one needle for a limited time.
public enum EffectKind: Sendable { case fast, slow, thin, thick, thimble, zigzag, wrap, flipped }

/// The sewing buttons that a needle can collect in Fancy mode.
public enum Notion: Int, CaseIterable, Sendable {
    case quickstitch, basting, silk, thimble, zigzag, openHem
    case hurry, drag, yarn, insideOut, crossStitch
    case seamRipper, noHems, buttonJar, moths, lampOut

    public var audience: Audience {
        switch self {
        case .quickstitch, .basting, .silk, .thimble, .zigzag, .openHem: return .me
        case .hurry, .drag, .yarn, .insideOut, .crossStitch: return .rivals
        case .seamRipper, .noHems, .buttonJar, .moths, .lampOut: return .everyone
        }
    }

    /// The needle effect, or nil when the button changes the cloth itself.
    public var effect: EffectKind? {
        switch self {
        case .quickstitch, .hurry: return .fast
        case .basting, .drag: return .slow
        case .silk: return .thin
        case .yarn: return .thick
        case .thimble: return .thimble
        case .zigzag, .crossStitch: return .zigzag
        case .openHem, .noHems: return .wrap
        case .insideOut: return .flipped
        case .seamRipper, .buttonJar, .moths, .lampOut: return nil
        }
    }

    public var duration: Float {
        switch self {
        case .quickstitch: return 4
        case .hurry: return 3.5
        case .basting, .drag: return 5
        case .silk, .openHem: return 8
        case .thimble: return 3.5
        case .zigzag, .crossStitch: return 5
        case .yarn: return 6
        case .insideOut: return 4.5
        case .noHems, .lampOut: return 8
        case .seamRipper, .buttonJar, .moths: return 0
        }
    }

    public var title: String {
        switch self {
        case .quickstitch: return "Quickstitch"
        case .basting: return "Basting"
        case .silk: return "Silk"
        case .thimble: return "Thimble"
        case .zigzag: return "Zigzag"
        case .openHem: return "Open Hem"
        case .hurry: return "Hurry"
        case .drag: return "Drag"
        case .yarn: return "Yarn"
        case .insideOut: return "Inside Out"
        case .crossStitch: return "Cross-stitch"
        case .seamRipper: return "Seam Ripper"
        case .noHems: return "No Hems"
        case .buttonJar: return "Button Jar"
        case .moths: return "Moths"
        case .lampOut: return "Lamp Out"
        }
    }

    public var summary: String {
        switch self {
        case .quickstitch: return "You move faster."
        case .basting: return "You move slower."
        case .silk: return "Your thread becomes thin."
        case .thimble: return "You pass over all threads."
        case .zigzag: return "You turn at right angles."
        case .openHem: return "You cross the hem to the other side."
        case .hurry: return "Rivals move faster."
        case .drag: return "Rivals move slower."
        case .yarn: return "Rival threads become thick."
        case .insideOut: return "Rival controls are reversed."
        case .crossStitch: return "Rivals turn at right angles."
        case .seamRipper: return "All threads come out of the cloth."
        case .noHems: return "Everyone can cross the hem."
        case .buttonJar: return "More buttons fall on the cloth."
        case .moths: return "Moths eat holes in the threads."
        case .lampOut: return "Only the needles give light."
        }
    }
}
