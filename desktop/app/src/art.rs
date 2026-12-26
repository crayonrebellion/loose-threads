//! Pictures that the game makes from lines and curves: the title, the spools, and the button icons.

use crate::look::{BLACK, CREAM, INK, Rgb, SLAB, audience_rgb};
use egui::{Color32, ColorImage};
use loose_rules::{Audience, Notion};
use skrifa::instance::{LocationRef, Size};
use skrifa::outline::{DrawSettings, OutlinePen};
use skrifa::{FontRef, MetadataProvider};
use std::f64::consts::TAU;
use vello_cpu::color::{AlphaColor, Srgb};
use vello_cpu::kurbo::{Affine, BezPath, Cap, Circle, Join, Rect, RoundedRect, Shape, Stroke};
use vello_cpu::{Pixmap, RenderContext, Resources};

fn color([r, g, b]: Rgb, opacity: f32) -> AlphaColor<Srgb> {
    AlphaColor::new([r, g, b, opacity])
}

/// Draws on a clear surface. The result has multiplied colors.
fn draw((width, height): (u16, u16), paint: impl FnOnce(&mut RenderContext)) -> Pixmap {
    let (mut context, mut picture) = (RenderContext::new(width, height), Pixmap::new(width, height));
    paint(&mut context);
    context.flush();
    context.render(&mut picture, &mut Resources::new());
    picture
}

fn image(picture: Pixmap) -> ColorImage {
    let size = [picture.width() as usize, picture.height() as usize];
    ColorImage::from_rgba_premultiplied(size, picture.data_as_u8_slice())
}

fn round_stroke(width: f64) -> Stroke {
    Stroke::new(width).with_caps(Cap::Round).with_join(Join::Round)
}

// The title

struct Pen {
    path: BezPath,
    x: f64,
}

impl Pen {
    fn point(&self, x: f32, y: f32) -> (f64, f64) {
        (self.x + x as f64, -y as f64)
    }
}

impl OutlinePen for Pen {
    fn move_to(&mut self, x: f32, y: f32) {
        self.path.move_to(self.point(x, y));
    }
    fn line_to(&mut self, x: f32, y: f32) {
        self.path.line_to(self.point(x, y));
    }
    fn quad_to(&mut self, cx: f32, cy: f32, x: f32, y: f32) {
        self.path.quad_to(self.point(cx, cy), self.point(x, y));
    }
    fn curve_to(&mut self, ax: f32, ay: f32, bx: f32, by: f32, x: f32, y: f32) {
        self.path.curve_to(self.point(ax, ay), self.point(bx, by), self.point(x, y));
    }
    fn close(&mut self) {
        self.path.close_path();
    }
}

/// The outlines of the letters. Each letter gets some more space, because the stitches need it.
fn lettering(text: &str) -> BezPath {
    let font = FontRef::new(SLAB).expect("The game contains a correct font.");
    let (size, place) = (Size::new(200.0), LocationRef::default());
    let (letters, outlines, metrics) = (font.charmap(), font.outline_glyphs(), font.glyph_metrics(size, place));
    let mut pen = Pen { path: BezPath::new(), x: 0.0 };
    for letter in text.chars().filter_map(|c| letters.map(c)) {
        if let Some(outline) = outlines.get(letter) {
            let _ = outline.draw(DrawSettings::unhinted(size, place), &mut pen);
        }
        pen.x += metrics.advance_width(letter).unwrap_or(0.0) as f64 + 7.0;
    }
    pen.path
}

/// Makes a felt patch word with a stitched edge. The word fits into the width and the height.
/// The picture has a border on each side for the shade. The second value is its width in pixels.
pub fn applique(text: &str, rgb: Rgb, width: f32, height: f32) -> (ColorImage, f32) {
    let (h, mut path) = (height as f64, lettering(text));
    let (bounds, border) = (path.bounding_box(), (h * 0.22).ceil());
    let fit = (width as f64 / bounds.width()).min(h / bounds.height());
    path.apply_affine(Affine::translate((border, border)) * Affine::scale(fit) * Affine::translate((-bounds.x0, -bounds.y0)));
    let size = |length: f64| (length * fit + border * 2.0).ceil() as u16;
    let size = (size(bounds.width()), size(bounds.height()));

    let shade = draw(size, |g| {
        g.set_transform(Affine::translate((h * 0.02, h * 0.05)));
        g.set_paint(color(BLACK, 0.62));
        g.fill_path(&path);
    });
    let word = draw(size, |g| {
        g.set_paint(color(rgb, 1.0));
        g.fill_path(&path);
        g.push_clip_path(&path);
        g.set_paint(color(BLACK, 0.28));
        g.set_stroke(Stroke::new(h * 0.08));
        g.stroke_path(&path);
        g.pop_clip();
        g.set_paint(color(CREAM, 1.0));
        g.set_stroke(round_stroke(h * 0.021).with_dashes(0.0, [h * 0.066, h * 0.06]));
        g.stroke_path(&path);
    });
    let word = image(word);
    let shades = blurred(&shade, (h * 0.035).max(1.0) as usize);
    let pixels = word.pixels().iter().zip(shades).map(|(pixel, opacity)| Color32::from_black_alpha(opacity).blend(*pixel)).collect();
    (ColorImage::new(word.resolution(), pixels), border as f32)
}

/// The opacity of a picture after a soft blur.
fn blurred(picture: &Pixmap, radius: usize) -> Vec<u8> {
    let (width, height) = (picture.width() as usize, picture.height() as usize);
    let mut values: Vec<f32> = picture.data().iter().map(|p| p.a as f32).collect();
    let mut smooth = |count: usize, length: usize, step: usize, next: usize| {
        for line in 0..count {
            let old: Vec<f32> = (0..length).map(|i| values[line * next + i * step]).collect();
            for i in 0..length {
                let near = &old[i.saturating_sub(radius)..(i + radius + 1).min(length)];
                values[line * next + i * step] = near.iter().sum::<f32>() / (radius * 2 + 1) as f32;
            }
        }
    };
    // Two equal averages in each direction make a soft edge.
    for _ in 0..2 {
        smooth(height, width, 1, width);
        smooth(width, height, width, 1);
    }
    values.iter().map(|x| x.round() as u8).collect()
}

/// A spool of thread, seen from the side.
pub fn spool(rgb: Rgb, size: u16) -> ColorImage {
    let s = size as f64;
    let part = |x: f64, y: f64, width: f64, height: f64| Rect::new(x * s, y * s, (x + width) * s, (y + height) * s);
    image(draw((size, size), |g| {
        g.set_paint(color([0.80, 0.62, 0.42], 1.0));
        for y in [0.0, 0.83] {
            g.fill_path(&RoundedRect::from_rect(part(0.08, y, 0.84, 0.17), s * 0.045).to_path(0.05));
        }
        let body = part(0.18, 0.17, 0.64, 0.66);
        g.set_paint(color(rgb, 1.0));
        g.fill_rect(&body);
        g.push_clip_rect(&body);
        g.set_paint(color(BLACK, 0.28));
        g.set_stroke(Stroke::new(s / 44.0));
        for i in 0..7 {
            let y = body.y0 + body.height() * (i as f64 + 0.2) / 6.0;
            let mut turn = BezPath::new();
            turn.move_to((body.x0, y + s * 0.045));
            turn.line_to((body.x1, y - s * 0.045));
            g.stroke_path(&turn);
        }
        g.pop_clip();
    }))
}

// The icons

/// Original line icons on a grid of 24 x 24. The browser game has the same icons in `web/src/client/icons.ts`.
fn icon(notion: Notion) -> &'static str {
    use Notion::*;
    match notion {
        Quickstitch | Hurry => "M5 6l6 6-6 6M13 6l6 6-6 6",
        Basting | Drag => "M3 15h14a4 4 0 0 0 4-4M5 15a6 6 0 0 1 12 0M7 15v3M15 15v3M21 11h.01",
        Silk => "M12 2v6M9 6l3 3 3-3M12 22v-6M9 18l3-3 3 3M4 12h16",
        Yarn => "M12 9V3M9 5l3-3 3 3M12 15v6M9 19l3 3 3-3M4 12h16",
        Thimble => "M7 20l1.6-12a3.4 3.4 0 0 1 6.8 0L17 20zM6 20h12M10 10h.01M14 10h.01M12 13h.01M9.6 16h.01M14.4 16h.01",
        Zigzag | CrossStitch => "M4 19h8V7h8M16.5 3.5L20 7l-3.500 3.500",
        OpenHem => "M3 12h18M7 8l-4 4 4 4M17 8l4 4-4 4",
        NoHems => "M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3",
        InsideOut => "M4 9h14M14 5l4 4-4 4M20 16H6M10 12l-4 4 4 4",
        SeamRipper => "M6 9a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM8.200 8.200L20 19M8.200 15.800L20 5",
        ButtonJar => "M12 4v16M4 12h16",
        Moths => "M12 7v12M12 9C9 3 3 4 3 8s4 6 9 4M12 9c3-6 9-5 9-1s-4 6-9 4M12 13c-4 0-6 2-5 5s4 2 5-1M12 13c4 0 6 2 5 5s-4 2-5-1M12 7l-2-3M12 7l2-3",
        LampOut => "M9 18h6M10 21h4M8.500 15A6 6 0 1 1 15.500 15v1h-7zM4 3l16 18",
    }
}

/// Draws an icon in the center of a square.
fn draw_icon(g: &mut RenderContext, notion: Notion, center: (f64, f64), side: f64) {
    let path = BezPath::from_svg(icon(notion)).expect("The game contains correct icons.");
    g.set_transform(Affine::translate(center) * Affine::scale(side / 24.0) * Affine::translate((-12.0, -12.0)));
    g.set_stroke(round_stroke(2.6));
    g.stroke_path(&path);
    g.reset_transform();
}

/// The side of one icon in the sheet, in pixels.
pub const ICON_SIDE: u32 = 256;

/// Draws the 16 icons into one sheet with four columns and four rows. The result has only the opacity.
pub fn icon_sheet() -> Vec<u8> {
    let side = ICON_SIDE as u16;
    let sheet = draw((side * 4, side * 4), |g| {
        g.set_paint(color(CREAM, 1.0));
        for (i, notion) in Notion::ALL.into_iter().enumerate() {
            let place = |i: usize| (i as f64 + 0.5) * side as f64;
            draw_icon(g, notion, (place(i % 4), place(i / 4)), side as f64);
        }
    });
    sheet.data().iter().map(|p| p.a).collect()
}

/// A button for the guide and the score strip. The outline tells who feels the effect.
pub fn badge(notion: Notion, size: u16) -> ColorImage {
    let s = size as f64;
    let center = (s / 2.0, s / 2.0);
    // The outline stays one half of a pixel away from the edge.
    let r = s / 2.0 - 0.5;
    let outline = match notion.audience() {
        Audience::Me => Circle::new(center, r).to_path(0.05),
        Audience::Rivals => {
            let mut path = BezPath::new();
            for i in 0..120 {
                let angle = i as f64 / 120.0 * TAU;
                let reach = r * (0.93 + 0.07 * (angle * 10.0).cos());
                let point = (center.0 + angle.cos() * reach, center.1 + angle.sin() * reach);
                if i == 0 { path.move_to(point) } else { path.line_to(point) }
            }
            path.close_path();
            path
        }
        Audience::Everyone => RoundedRect::from_rect(Rect::from_center_size(center, (r * 2.0, r * 2.0)), s * 0.24).to_path(0.05),
    };
    image(draw((size, size), |g| {
        g.set_paint(color(audience_rgb(notion.audience()), 1.0));
        g.fill_path(&outline);
        g.set_paint(color(INK, 1.0));
        draw_icon(g, notion, center, s * 0.7);
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_icon_is_visible_and_stays_in_its_square() {
        let (sheet, side) = (icon_sheet(), ICON_SIDE as usize);
        for i in 0..16 {
            let value = |x: usize, y: usize| sheet[(i / 4 * side + y) * side * 4 + i % 4 * side + x] as usize;
            let sum: usize = (0..side * side).map(|n| value(n % side, n / side)).sum();
            assert!(sum > side * side * 12, "The icon {i} is not visible.");
            assert!((0..side).all(|n| value(n, 0) + value(0, n) + value(n, side - 1) + value(side - 1, n) == 0), "The icon {i} is too large.");
        }
    }

    #[test]
    fn title_fits_into_its_area() {
        for (text, width) in [("Loose", 840.0), ("Threads", 840.0), ("Loose", 100.0)] {
            let (picture, border) = applique(text, CREAM, width, 192.0);
            assert!(picture.width() as f32 <= width + border * 2.0 + 1.0 && picture.height() as f32 <= 192.0 + border * 2.0 + 1.0);
        }
    }
}
