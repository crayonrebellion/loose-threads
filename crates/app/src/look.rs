//! The colors, the fonts, and the sizes of the game.

use egui::{Color32, FontData, FontDefinitions, FontFamily, FontId, Rgba};
use loose_rules::Audience;
use std::sync::Arc;

pub type Rgb = [f32; 3];

/// The six needles. Each name is a traditional textile dye or cloth.
pub struct Dye {
    pub name: &'static str,
    pub rgb: Rgb,
}

pub const DYES: [Dye; 6] = [
    Dye { name: "Madder", rgb: [0.95, 0.31, 0.27] },
    Dye { name: "Woad", rgb: [0.33, 0.68, 0.98] },
    Dye { name: "Weld", rgb: [0.99, 0.80, 0.22] },
    Dye { name: "Nettle", rgb: [0.45, 0.83, 0.42] },
    Dye { name: "Orchil", rgb: [0.86, 0.48, 0.95] },
    Dye { name: "Linen", rgb: [0.95, 0.92, 0.85] },
];

pub fn audience_rgb(audience: Audience) -> Rgb {
    match audience {
        Audience::Me => [0.62, 0.86, 0.72],
        Audience::Rivals => [0.96, 0.56, 0.46],
        Audience::Everyone => [0.93, 0.86, 0.70],
    }
}

pub const INK: Rgb = [0.045, 0.062, 0.12];
pub const CREAM: Rgb = [0.95, 0.92, 0.85];
pub const OCHRE: Rgb = [0.88, 0.63, 0.28];
pub const SOFT: Rgb = [0.66, 0.70, 0.80];
pub const BLACK: Rgb = [0.0; 3];

/// Makes a color of the interface. The opacity goes from 0 to 1.
pub fn paint(rgb: Rgb, opacity: f32) -> Color32 {
    let [r, g, b] = rgb.map(|x| (x * 255.0).round() as u8);
    Color32::from_rgba_unmultiplied(r, g, b, (opacity.clamp(0.0, 1.0) * 255.0).round() as u8)
}

/// A color between two colors.
pub fn blend(from: Rgb, to: Rgb, part: f32) -> Rgb {
    let color = Rgba::from_rgb(from[0], from[1], from[2]) * (1.0 - part) + Rgba::from_rgb(to[0], to[1], to[2]) * part;
    [color.r(), color.g(), color.b()]
}

pub const SLAB: &[u8] = include_bytes!("../fonts/Rokkitt-ExtraBold.ttf");
const MEDIUM: &[u8] = include_bytes!("../fonts/NunitoSans-Medium.ttf");
const BOLD: &[u8] = include_bytes!("../fonts/NunitoSans-Bold.ttf");

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Type {
    Body,
    Heavy,
    /// The font of the title and of the large words.
    Slab,
}

impl Type {
    /// The letters of the slab font are small in their square, so this font needs a larger size.
    pub fn font(self, size: f32) -> FontId {
        match self {
            Type::Body => FontId::new(size, FontFamily::Proportional),
            Type::Heavy => FontId::new(size, FontFamily::Name("heavy".into())),
            Type::Slab => FontId::new(size * 1.17, FontFamily::Name("slab".into())),
        }
    }

    /// The height of a capital letter, as a part of the font size.
    pub fn capital(self) -> f32 {
        if self == Type::Slab { 0.583 } else { 0.705 }
    }
}

pub fn fonts() -> FontDefinitions {
    let mut fonts = FontDefinitions::empty();
    for (name, data) in [("slab", SLAB), ("medium", MEDIUM), ("bold", BOLD)] {
        fonts.font_data.insert(name.into(), Arc::new(FontData::from_static(data)));
    }
    let mut add = |family: FontFamily, names: &[&str]| fonts.families.insert(family, names.iter().map(|n| (*n).into()).collect());
    add(FontFamily::Proportional, &["medium"]);
    add(FontFamily::Monospace, &["medium"]);
    add(FontFamily::Name("heavy".into()), &["bold"]);
    // The slab font has only Latin letters. The other font has more alphabets.
    add(FontFamily::Name("slab".into()), &["slab", "bold"]);
    fonts
}

/// The interface has one design size of 1280 x 860 points. All text and spaces grow or shrink with the window.
pub fn scale(size: glam::Vec2) -> f32 {
    (size.x / 1280.0).min(size.y / 860.0).clamp(0.7, 2.5)
}

/// The height of the score strip above the cloth, in points.
pub fn strip(size: glam::Vec2) -> f32 {
    116.0 * scale(size)
}
