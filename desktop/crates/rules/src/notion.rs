/// Who feels the effect of a button.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Audience {
    Me,
    Rivals,
    Everyone,
}

/// An effect that changes one needle for a limited time.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum EffectKind {
    Fast,
    Slow,
    Thin,
    Thick,
    Thimble,
    Zigzag,
    Wrap,
    Flipped,
}

/// The sewing buttons that a needle can collect in Fancy mode.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Notion {
    Quickstitch,
    Basting,
    Silk,
    Thimble,
    Zigzag,
    OpenHem,
    Hurry,
    Drag,
    Yarn,
    InsideOut,
    CrossStitch,
    SeamRipper,
    NoHems,
    ButtonJar,
    Moths,
    LampOut,
}

impl Notion {
    pub const ALL: [Notion; 16] = [
        Notion::Quickstitch,
        Notion::Basting,
        Notion::Silk,
        Notion::Thimble,
        Notion::Zigzag,
        Notion::OpenHem,
        Notion::Hurry,
        Notion::Drag,
        Notion::Yarn,
        Notion::InsideOut,
        Notion::CrossStitch,
        Notion::SeamRipper,
        Notion::NoHems,
        Notion::ButtonJar,
        Notion::Moths,
        Notion::LampOut,
    ];

    pub fn audience(self) -> Audience {
        use Notion::*;
        match self {
            Quickstitch | Basting | Silk | Thimble | Zigzag | OpenHem => Audience::Me,
            Hurry | Drag | Yarn | InsideOut | CrossStitch => Audience::Rivals,
            SeamRipper | NoHems | ButtonJar | Moths | LampOut => Audience::Everyone,
        }
    }

    /// The needle effect, or `None` when the button changes the cloth itself.
    pub fn effect(self) -> Option<EffectKind> {
        use Notion::*;
        match self {
            Quickstitch | Hurry => Some(EffectKind::Fast),
            Basting | Drag => Some(EffectKind::Slow),
            Silk => Some(EffectKind::Thin),
            Yarn => Some(EffectKind::Thick),
            Thimble => Some(EffectKind::Thimble),
            Zigzag | CrossStitch => Some(EffectKind::Zigzag),
            OpenHem | NoHems => Some(EffectKind::Wrap),
            InsideOut => Some(EffectKind::Flipped),
            SeamRipper | ButtonJar | Moths | LampOut => None,
        }
    }

    /// The length of the effect in seconds.
    pub fn duration(self) -> f32 {
        use Notion::*;
        match self {
            Quickstitch => 4.0,
            Hurry | Thimble => 3.5,
            Basting | Drag | Zigzag | CrossStitch => 5.0,
            Silk | OpenHem | NoHems | LampOut => 8.0,
            Yarn => 6.0,
            InsideOut => 4.5,
            SeamRipper | ButtonJar | Moths => 0.0,
        }
    }

    pub fn title(self) -> &'static str {
        use Notion::*;
        match self {
            Quickstitch => "Quickstitch",
            Basting => "Basting",
            Silk => "Silk",
            Thimble => "Thimble",
            Zigzag => "Zigzag",
            OpenHem => "Open Hem",
            Hurry => "Hurry",
            Drag => "Drag",
            Yarn => "Yarn",
            InsideOut => "Inside Out",
            CrossStitch => "Cross-stitch",
            SeamRipper => "Seam Ripper",
            NoHems => "No Hems",
            ButtonJar => "Button Jar",
            Moths => "Moths",
            LampOut => "Lamp Out",
        }
    }

    pub fn summary(self) -> &'static str {
        use Notion::*;
        match self {
            Quickstitch => "You move faster.",
            Basting => "You move slower.",
            Silk => "Your thread becomes thin.",
            Thimble => "You pass over all threads.",
            Zigzag => "You turn at right angles.",
            OpenHem => "You cross the hem to the other side.",
            Hurry => "Rivals move faster.",
            Drag => "Rivals move slower.",
            Yarn => "Rival threads become thick.",
            InsideOut => "Rival controls are reversed.",
            CrossStitch => "Rivals turn at right angles.",
            SeamRipper => "All threads come out of the cloth.",
            NoHems => "Everyone can cross the hem.",
            ButtonJar => "More buttons fall on the cloth.",
            Moths => "Moths eat holes in the threads.",
            LampOut => "Only the needles give light.",
        }
    }
}
