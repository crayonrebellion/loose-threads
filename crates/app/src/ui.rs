//! The menus, the score strip, and the messages. All sizes are for a window of 1280 x 860 points and multiply by `k`.

use crate::look::{self, BLACK, CREAM, DYES, INK, OCHRE, Rgb, SOFT, Type, audience_rgb, blend, paint};
use crate::session::{Capture, Panel, Phase, Session};
use crate::settings::{Length, Role, Seat};
use crate::update::Step;
use crate::{TITLE, art};
use egui::text::{CCursor, CCursorRange, LayoutJob, TextFormat};
use egui::text_edit::TextEditState;
use egui::{Align2, Color32, ColorImage, CornerRadius, CursorIcon, Frame, Galley, Id, Margin, Pos2, Rect, Response, Role as Kind, Sense, Shadow, Shape, Stroke, StrokeKind, TextEdit, TextureHandle, TextureOptions, Ui, Vec2, WidgetInfo, pos2, vec2};
use loose_audio::Track;
use loose_rules::{Audience, Level, Match, Notion};
use std::collections::HashMap;
use std::f32::consts::{FRAC_PI_2, TAU};
use std::sync::Arc;
use winit::keyboard::KeyCode;

/// A request from the interface to the window.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Wish {
    FullScreen,
    Quit,
}

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
enum Picture {
    /// The number of the title line, and its largest width in pixels.
    Title(usize, u32),
    Spool(usize),
    /// The number of the button in `Notion::ALL`.
    Badge(usize),
}

/// Pictures that the interface made for the present size of the window.
#[derive(Default)]
pub struct Pictures {
    ready: HashMap<(Picture, u32), (TextureHandle, f32)>,
}

impl Pictures {
    fn get(&mut self, ctx: &egui::Context, picture: Picture, size: u32) -> (TextureHandle, f32) {
        // Each new window size needs new pictures, so the old pictures must go.
        if self.ready.len() > 80 {
            self.ready.clear();
        }
        let entry = self.ready.entry((picture, size));
        let made = entry.or_insert_with(|| {
            let (image, border): (ColorImage, f32) = match picture {
                Picture::Title(line, width) => art::applique(TITLE[line], DYES[line].rgb, width as f32, size as f32),
                Picture::Spool(dye) => (art::spool(DYES[dye].rgb, size as u16), 0.0),
                Picture::Badge(notion) => (art::badge(Notion::ALL[notion], size as u16), 0.0),
            };
            (ctx.load_texture("picture", image, TextureOptions::LINEAR), border)
        });
        made.clone()
    }
}

/// Prepares the fonts and the colors of the interface.
pub fn prepare(ctx: &egui::Context) {
    ctx.set_fonts(look::fonts());
    ctx.set_theme(egui::Theme::Dark);
    ctx.all_styles_mut(|style| {
        style.visuals.selection.bg_fill = paint(OCHRE, 0.45);
        style.visuals.selection.stroke = Stroke::new(1.0, paint(CREAM, 1.0));
        style.visuals.text_cursor.stroke = Stroke::new(2.0, paint(OCHRE, 1.0));
        style.interaction.selectable_labels = false;
    });
}

/// Draws the interface for the present state of the game.
pub fn show(ui: &mut Ui, session: &mut Session, pictures: &mut Pictures) -> Option<Wish> {
    let area = ui.max_rect();
    let k = look::scale(glam::Vec2::new(area.width(), area.height()));
    let mut kit = Kit { ui, pictures, k, area, wish: None };
    if session.phase == Phase::Menu {
        kit.menu(session);
        match session.panel {
            Some(Panel::Guide) => kit.guide(session),
            Some(Panel::Music) => kit.music(session),
            None => {}
        }
        if let Some(step) = session.update() {
            kit.update(session, step);
        }
    } else {
        kit.score_strip(session);
        kit.message(session);
    }
    kit.wish
}

/// The horizontal place of a text at a point.
#[derive(Clone, Copy)]
enum Side {
    Left,
    Center,
    Right,
}

struct Kit<'a> {
    ui: &'a mut Ui,
    pictures: &'a mut Pictures,
    k: f32,
    area: Rect,
    wish: Option<Wish>,
}

impl Kit<'_> {
    // Texts

    fn layout(&self, text: &str, kind: Type, size: f32) -> Arc<Galley> {
        self.ui.painter().layout_no_wrap(text.into(), kind.font(size), Color32::PLACEHOLDER)
    }

    fn width(&self, text: &str, kind: Type, size: f32) -> f32 {
        self.layout(text, kind, size).size().x
    }

    /// The distance from the top of a line of text to the center of its capital letters.
    fn capital_center(galley: &Galley, kind: Type, size: f32) -> f32 {
        let baseline = galley.rows.first().map_or(0.0, |row| row.pos.y + row.glyphs.first().map_or(0.0, |g| g.pos.y));
        baseline - kind.font(size).size * kind.capital() / 2.0
    }

    /// Draws one line of text. The point is at the center of the capital letters. Returns the width.
    fn text(&self, at: Pos2, side: Side, text: &str, kind: Type, size: f32, color: Color32) -> f32 {
        let galley = self.layout(text, kind, size);
        let width = galley.size().x;
        let x = at.x - match side { Side::Left => 0.0, Side::Center => width / 2.0, Side::Right => width };
        self.ui.painter().galley(pos2(x, at.y - Self::capital_center(&galley, kind, size)), galley, color);
        width
    }

    fn paragraph(&self, text: &str, size: f32, width: f32, line: f32, color: Color32) -> Arc<Galley> {
        let mut job = LayoutJob::default();
        job.wrap.max_width = width;
        job.append(text, 0.0, TextFormat { line_height: Some(line), ..TextFormat::simple(Type::Body.font(size), color) });
        self.ui.painter().layout_job(job)
    }

    /// The largest size that is not more than `size` and that keeps the text in the width.
    fn fitted(&self, text: &str, kind: Type, size: f32, width: f32) -> f32 {
        size * (width / self.width(text, kind, size).max(1.0)).min(1.0)
    }

    // Shapes

    fn fill(&self, rect: Rect, radius: f32, color: Color32) {
        self.ui.painter().rect_filled(rect, CornerRadius::from(radius * self.k), color);
    }

    fn picture(&mut self, picture: Picture, rect: Rect) {
        let points = self.ui.ctx().pixels_per_point();
        let size = (rect.height() * points).round().max(1.0);
        let (texture, border) = self.pictures.get(self.ui.ctx(), picture, size as u32);
        // The picture starts at a complete pixel, so it stays sharp.
        let corner = (rect.min.to_vec2() * points).round() - Vec2::splat(border);
        let rect = Rect::from_min_size((corner / points).to_pos2(), texture.resolution_vec2() / points);
        self.ui.painter().image(texture.id(), rect, Rect::from_min_max(Pos2::ZERO, pos2(1.0, 1.0)), Color32::WHITE);
    }

    fn dimmed_picture(&mut self, picture: Picture, rect: Rect, opacity: f32) {
        let old = self.ui.opacity();
        self.ui.set_opacity(old * opacity);
        self.picture(picture, rect);
        self.ui.set_opacity(old);
    }

    /// Draws stitches along a straight line. The length of the gaps changes, so the line starts and ends with a stitch.
    fn stitches(&self, from: Pos2, to: Pos2, width: f32, stitch: f32, gap: f32, color: Color32) {
        let length = from.distance(to);
        let count = ((length + gap) / (stitch + gap)).round().max(1.0);
        let (step, half) = ((length - stitch) / (count - 1.0).max(1.0), Vec2::splat(width / 2.0));
        let direction = (to - from) / length;
        for i in 0..count as usize {
            let start = from + direction * step * i as f32;
            let rect = Rect::from_two_pos(start, start + direction * stitch).expand2(half);
            self.ui.painter().rect_filled(rect, CornerRadius::from(width / 2.0), color);
        }
    }

    /// A woven cloth label with stitches along its edge. All panels of the interface use it.
    fn label(&self, rect: Rect, tint: Rgb) {
        let k = self.k;
        let shadow = Shadow { offset: [0, (8.0 * k) as i8], blur: (36.0 * k) as u8, spread: 0, color: paint(BLACK, 0.5) };
        self.ui.painter().add(shadow.as_shape(rect, CornerRadius::from(7.0 * k)));
        self.fill(rect, 7.0, paint(INK, 0.98));
        let (r, color) = (rect.shrink(9.0 * k), paint(tint, 0.75));
        for (from, to) in [(r.left_top(), r.right_top()), (r.right_top(), r.right_bottom()), (r.left_bottom(), r.right_bottom()), (r.left_top(), r.left_bottom())] {
            // The stitches stay away from the corners, so they do not touch.
            let inset = (to - from).normalized() * 5.0 * k;
            self.stitches(from + inset, to - inset, 2.0 * k, 8.0 * k, 7.0 * k, color);
        }
    }

    // Controls

    /// Makes an area that the player can click.
    fn area(&self, rect: Rect, name: &str, is_selected: bool) -> Response {
        let response = self.ui.interact(rect, self.ui.scope_id().with(name), Sense::click()).on_hover_cursor(CursorIcon::PointingHand);
        response.widget_info(|| WidgetInfo::selected(Kind::Button, true, is_selected, name));
        response
    }

    /// A button with a dark background. `x` is the left side. Returns the response and the width.
    fn quiet_button(&self, at: Pos2, text: &str) -> (Response, f32) {
        let k = self.k;
        let width = self.width(text, Type::Body, 18.0 * k) + 48.0 * k;
        let rect = Rect::from_min_size(at, vec2(width, 50.0 * k));
        let response = self.area(rect, text, false);
        let is_active = response.hovered() || response.is_pointer_button_down_on();
        self.fill(rect, 7.0, paint(INK, if is_active { 1.0 } else { 0.85 }));
        if is_active {
            self.ui.painter().rect_stroke(rect, CornerRadius::from(7.0 * k), Stroke::new(1.5 * k, paint(OCHRE, 0.7)), StrokeKind::Inside);
        }
        self.text(rect.center(), Side::Center, text, Type::Body, 18.0 * k, paint(CREAM, 1.0));
        (response, width)
    }

    /// The important button of a label. The point is its center. Returns true after a click.
    fn main_button(&self, center: Pos2, text: &str) -> bool {
        let k = self.k;
        let rect = Rect::from_center_size(center, vec2(self.width(text, Type::Slab, 28.0 * k) + 84.0 * k, 64.0 * k));
        let response = self.area(rect, text, false);
        self.fill(rect, 7.0, paint(if response.hovered() { blend(OCHRE, CREAM, 0.25) } else { OCHRE }, 1.0));
        self.text(rect.center(), Side::Center, text, Type::Slab, 28.0 * k, paint(INK, 1.0));
        response.clicked()
    }

    /// One row with a title and some options. Returns the number of the option that the player clicked.
    fn choice(&self, at: Pos2, title: &str, options: &[&str], selected: usize) -> Option<usize> {
        let k = self.k;
        let middle = at.y + 26.0 * k;
        self.text(pos2(at.x, middle), Side::Left, title, Type::Body, 19.0 * k, paint(SOFT, 1.0));
        let width = |i: usize| self.width(options[i], if i == selected { Type::Heavy } else { Type::Body }, 19.0 * k) + 36.0 * k;
        let total: f32 = (0..options.len()).map(width).sum::<f32>() + (6.0 + 2.0 * options.len() as f32) * k;
        let mut x = at.x + 84.0 * k;
        self.fill(Rect::from_min_size(pos2(x, at.y), vec2(total, 52.0 * k)), 9.0, paint(INK, 0.9));
        x += 4.0 * k;
        let mut clicked = None;
        for (i, name) in options.iter().enumerate() {
            let rect = Rect::from_min_size(pos2(x, at.y + 4.0 * k), vec2(width(i), 44.0 * k));
            let (is_on, response) = (i == selected, self.area(rect, &format!("{title}: {name}"), i == selected));
            if is_on || response.hovered() {
                self.fill(rect, 6.0, paint(CREAM, if is_on { 1.0 } else { 0.1 }));
            }
            let (kind, color) = if is_on { (Type::Heavy, paint(INK, 1.0)) } else { (Type::Body, paint(CREAM, 0.85)) };
            self.text(rect.center(), Side::Center, name, kind, 19.0 * k, color);
            if response.clicked() {
                clicked = Some(i);
            }
            x = rect.right() + 2.0 * k;
        }
        clicked
    }

    // The menu

    fn menu(&mut self, session: &mut Session) {
        let k = self.k;
        // A click beside the controls ends the change of a name. The background comes first, so the controls stay in front of it.
        if self.ui.interact(self.area, self.ui.scope_id().with("background"), Sense::click()).clicked() {
            session.finish_naming();
        }
        self.ui.painter().rect_filled(self.area, 0.0, paint(INK, 0.66));

        let (left, right, high) = (420.0 * k, 680.0 * k, 638.0 * k);
        let corner = self.area.center() - vec2(left + 72.0 * k + right, high + 94.0 * k - 16.0 * k) / 2.0;
        self.options(session, Rect::from_min_size(corner, vec2(left, high)));

        let panel = Rect::from_center_size(pos2(corner.x + left + 72.0 * k + right / 2.0, corner.y + high / 2.0), vec2(right, 573.0 * k));
        self.label(panel, OCHRE);
        for seat in 0..6 {
            let top = panel.top() + (20.0 + 89.0 * seat as f32) * k;
            let row = Rect::from_min_size(pos2(panel.left() + 36.0 * k, top), vec2(right - 72.0 * k, 88.0 * k));
            self.seat_row(session, seat, row);
            if seat < 5 {
                self.ui.painter().hline(row.x_range(), row.bottom(), Stroke::new(1.0, paint(CREAM, 0.09)));
            }
        }
        self.bottom_row(session, corner.y + high + 44.0 * k);
    }

    fn options(&mut self, session: &mut Session, column: Rect) {
        let k = self.k;
        // A soft shade keeps the text clear when threads pass behind it.
        let shade = Shadow { offset: [0; 2], blur: (52.0 * k) as u8, spread: 0, color: paint(INK, 0.85) };
        self.ui.painter().add(shade.as_shape(column.expand(26.0 * k), CornerRadius::ZERO));
        let points = self.ui.ctx().pixels_per_point();
        for (line, top) in [(0, 0.0), (1, 116.0)] {
            let rect = Rect::from_min_size(column.min + vec2(0.0, top * k), vec2(column.width(), 96.0 * k));
            self.picture(Picture::Title(line, (rect.width() * points) as u32), rect);
        }

        let settings = &mut session.settings;
        let row = |i: usize| column.min + vec2(0.0, (252.0 + 66.0 * i as f32) * k);
        if let Some(i) = self.choice(row(0), "Mode", &["Plain", "Fancy"], settings.is_fancy as usize) {
            settings.is_fancy = i == 1;
        }
        let place = |found: Option<usize>| found.unwrap_or(0);
        let lengths = Length::ALL.map(Length::title);
        let lengths: Vec<&str> = lengths.iter().map(String::as_str).collect();
        if let Some(i) = self.choice(row(1), "Match", &lengths, place(Length::ALL.iter().position(|l| *l == settings.length))) {
            settings.length = Length::ALL[i];
        }
        if let Some(i) = self.choice(row(2), "Bots", &["Easy", "Medium", "Hard"], place(Level::ALL.iter().position(|l| *l == settings.bot_level))) {
            settings.bot_level = Level::ALL[i];
        }

        let (text, color) = match &session.notice {
            Some(notice) => (notice.clone(), OCHRE),
            None => (Self::prompt(session), SOFT),
        };
        let galley = self.paragraph(&text, 18.0 * k, column.width(), 30.0 * k, paint(color, 1.0));
        self.ui.painter().galley(column.min + vec2(0.0, 462.0 * k), galley, Color32::WHITE);

        let button = Rect::from_min_size(pos2(column.left(), column.bottom() - 78.0 * k), vec2(column.width(), 78.0 * k));
        let response = self.area(button, "Start to sew", false);
        self.fill(button, 7.0, paint(if response.hovered() { blend(OCHRE, CREAM, 0.25) } else { OCHRE }, 1.0));
        let (word, key) = (self.width("Start to sew", Type::Slab, 30.0 * k), self.width("Space", Type::Heavy, 17.0 * k));
        let x = button.center().x - (word + 18.0 * k + key) / 2.0;
        self.text(pos2(x, button.center().y), Side::Left, "Start to sew", Type::Slab, 30.0 * k, paint(INK, 1.0));
        self.text(pos2(x + word + 18.0 * k, button.center().y), Side::Left, "Space", Type::Heavy, 17.0 * k, paint(INK, 0.65));
        if response.clicked() {
            session.start_match();
        }
    }

    fn prompt(session: &Session) -> String {
        if let Some(Capture { seat, is_left }) = session.capture {
            return format!("Press the {} key for {}. Escape cancels.", if is_left { "left" } else { "right" }, session.seat_name(seat));
        }
        if session.naming.is_some() {
            return format!("Type a name of up to {} characters. Press {} to save it.", Seat::NAME_LIMIT, if cfg!(target_os = "macos") { "Return" } else { "Enter" });
        }
        let mode = if session.settings.is_fancy { "Collect buttons for special effects." } else { "This mode has no buttons." };
        format!("{mode} The first player with {} points and a lead of {} wins.", session.settings.length as u32, Match::LEAD)
    }

    fn bottom_row(&mut self, session: &mut Session, top: f32) {
        let k = self.k;
        let music = if session.settings.music_on { format!("Music: {}", session.settings.track.title()) } else { "Music: Off".into() };
        let sound = if session.settings.sound_on { "Sound on" } else { "Sound off" };
        let names = ["Button guide", &music, sound, "Full screen", "Quit"];
        let total: f32 = names.iter().map(|n| self.width(n, Type::Body, 18.0 * k) + 48.0 * k).sum::<f32>() + 16.0 * k * (names.len() - 1) as f32;
        let mut x = self.area.center().x - total / 2.0;
        for (i, name) in names.iter().enumerate() {
            let (response, width) = self.quiet_button(pos2(x, top), name);
            x += width + 16.0 * k;
            if !response.clicked() {
                continue;
            }
            match i {
                0 => session.open(Panel::Guide),
                1 => session.open(Panel::Music),
                2 => session.settings.sound_on = !session.settings.sound_on,
                3 => self.wish = Some(Wish::FullScreen),
                _ => self.wish = Some(Wish::Quit),
            }
        }
    }

    fn seat_row(&mut self, session: &mut Session, seat: usize, row: Rect) {
        let (k, y) = (self.k, row.center().y);
        let role = session.settings.seats[seat].role;
        let spool = Rect::from_min_size(pos2(row.left(), y - 22.0 * k), Vec2::splat(44.0 * k));
        self.dimmed_picture(Picture::Spool(seat), spool, if role == Role::Off { 0.4 } else { 1.0 });
        self.name_tag(session, seat, Rect::from_center_size(pos2(row.left() + 137.0 * k, y), vec2(142.0 * k, 46.0 * k)));

        let mut x = row.left() + 218.0 * k;
        for option in Role::ALL {
            let rect = Rect::from_min_size(pos2(x, y - 21.0 * k), vec2(76.0 * k, 42.0 * k));
            let is_on = option == role;
            let response = self.area(rect, &format!("Player {}: {}", seat + 1, option.title()), is_on);
            if is_on || response.hovered() {
                self.fill(rect, 6.0, paint(CREAM, if is_on { 0.17 } else { 0.07 }));
            }
            let (kind, color) = if is_on { (Type::Heavy, paint(CREAM, 1.0)) } else { (Type::Body, paint(SOFT, 0.85)) };
            self.text(rect.center(), Side::Center, option.title(), kind, 18.0 * k, color);
            if response.clicked() {
                session.set_role(option, seat);
            }
            x += 78.0 * k;
        }
        if role == Role::Person {
            for (is_left, x) in [(true, 142.0), (false, 66.0)] {
                self.key_cap(session, seat, is_left, Rect::from_min_size(pos2(row.right() - x * k, y - 25.0 * k), vec2(66.0 * k, 50.0 * k)));
            }
        }
    }

    fn key_cap(&mut self, session: &mut Session, seat: usize, is_left: bool, rect: Rect) {
        let k = self.k;
        let waits = session.capture == Some(Capture { seat, is_left });
        let keys = &session.settings.seats[seat];
        let key = if is_left { &keys.left } else { &keys.right };
        let side = if is_left { "left" } else { "right" };
        let name = format!("Player {}, {side} key: {}", seat + 1, key.label);
        let response = self.area(rect, &name, false).on_hover_text(format!("Change the {side} key"));
        let opacity = if response.hovered() { 0.2 } else { 0.13 };
        self.fill(rect, 7.0, if waits { paint(OCHRE, 1.0) } else { paint(CREAM, opacity) });
        let edge = Rect::from_min_max(pos2(rect.left() + 4.0 * k, rect.bottom() - 3.0 * k), pos2(rect.right() - 4.0 * k, rect.bottom()));
        self.fill(edge, 0.0, paint(BLACK, 0.3));
        let color = paint(if waits { INK } else { CREAM }, 1.0);
        let arrow = match key.code {
            KeyCode::ArrowLeft => Some(vec2(-1.0, 0.0)),
            KeyCode::ArrowRight => Some(vec2(1.0, 0.0)),
            KeyCode::ArrowUp => Some(vec2(0.0, -1.0)),
            KeyCode::ArrowDown => Some(vec2(0.0, 1.0)),
            _ => None,
        };
        if let Some(way) = arrow.filter(|_| !waits) {
            // The fonts have no arrows.
            let (center, stroke) = (rect.center() - vec2(0.0, k), Stroke::new(2.4 * k, color));
            let (tip, side) = (center + way * 9.0 * k, way.rot90() * 6.0 * k);
            self.ui.painter().line_segment([center - way * 9.0 * k, tip], stroke);
            self.ui.painter().line(vec![tip - way * 6.0 * k + side, tip, tip - way * 6.0 * k - side], stroke);
        } else {
            let text = if waits { "Press" } else { &key.label };
            let size = if text.chars().count() > 2 { 16.0 } else { 22.0 } * k;
            self.text(rect.center(), Side::Center, text, Type::Heavy, self.fitted(text, Type::Heavy, size, 56.0 * k), color);
        }
        if response.clicked() {
            session.begin_capture(seat, is_left);
        }
    }

    /// The name of a player. A click changes it into a text field.
    fn name_tag(&mut self, session: &mut Session, seat: usize, rect: Rect) {
        let k = self.k;
        let edits = session.naming == Some(seat);
        let is_off = session.settings.seats[seat].role == Role::Off;
        let color = paint(DYES[seat].rgb, if is_off && !edits { 0.55 } else { 1.0 });
        if edits {
            self.name_field(session, seat, rect, color);
        } else {
            let name = session.seat_name(seat).to_string();
            let response = self.area(rect, &format!("Player {}, name: {name}", seat + 1), false).on_hover_text("Change the name");
            // Long names get a smaller font, so that the full name stays visible.
            let size = self.fitted(&name, Type::Slab, 29.0 * k, 134.0 * k);
            self.text(pos2(rect.left(), rect.center().y), Side::Left, &name, Type::Slab, size, color);
            if response.clicked() {
                session.begin_naming(seat);
            }
        }
        // The stitched line shows that the name can change.
        let (color, width) = if edits { (paint(OCHRE, 1.0), 2.4) } else { (paint(CREAM, 0.28), 1.6) };
        self.stitches(rect.left_bottom(), rect.right_bottom(), width * k, 5.0 * k, 5.0 * k, color);
    }

    fn name_field(&mut self, session: &mut Session, seat: usize, rect: Rect, color: Color32) {
        let id = Id::unique(("name", seat));
        let size = self.fitted(&session.draft, Type::Slab, 29.0 * self.k, 134.0 * self.k);
        let sample = self.layout("H", Type::Slab, size);
        let top = rect.center().y - Self::capital_center(&sample, Type::Slab, size);
        let place = Rect::from_min_size(pos2(rect.left(), top), vec2(rect.width() + 8.0 * self.k, sample.size().y));
        let field = TextEdit::singleline(&mut session.draft).id(id).font(Type::Slab.font(size)).text_color(color).char_limit(Seat::NAME_LIMIT);
        let field = field.frame(Frame::NONE).margin(Margin::ZERO).desired_width(place.width()).align(Align2::LEFT_TOP);
        let is_new = TextEditState::load(self.ui.ctx(), id).is_none();
        let response = self.ui.put(place, field);
        if is_new {
            // The complete name is selected at the start, so the first letter replaces it.
            response.request_focus();
            let mut state = TextEditState::load(self.ui.ctx(), id).unwrap_or_default();
            state.cursor.set_char_range(Some(CCursorRange::two(CCursor::new(0), CCursor::new(session.draft.chars().count()))));
            state.store(self.ui.ctx(), id);
        } else if response.lost_focus() {
            session.finish_naming();
        }
    }

    /// Forgets the text field of the last name, so the next change starts with a new field.
    pub fn forget_fields(ctx: &egui::Context, naming: Option<usize>) {
        for seat in (0..6).filter(|seat| naming != Some(*seat)) {
            ctx.data_mut(|data| data.remove::<TextEditState>(Id::unique(("name", seat))));
        }
    }

    // Panels in front of the menu

    /// Draws a panel in the center. Returns its content area, and closes the panel after a click beside it.
    fn front_panel(&mut self, session: &mut Session, title: &str, size: Vec2) -> Rect {
        let k = self.k;
        let is_outside = self.ui.interact(self.area, self.ui.scope_id().with("behind the panel"), Sense::click()).clicked();
        self.ui.painter().rect_filled(self.area, 0.0, paint(BLACK, 0.62));
        let panel = Rect::from_center_size(self.area.center(), size * k);
        self.ui.interact(panel, self.ui.scope_id().with("panel"), Sense::click());
        self.label(panel, OCHRE);
        let inner = panel.shrink(48.0 * k);
        self.text(pos2(inner.left(), inner.top() + 25.0 * k), Side::Left, title, Type::Slab, 38.0 * k, paint(CREAM, 1.0));
        let width = self.width("Close", Type::Body, 18.0 * k) + 48.0 * k;
        let (close, _) = self.quiet_button(pos2(inner.right() - width, inner.top()), "Close");
        if is_outside || close.clicked() {
            session.panel = None;
        }
        inner
    }

    /// The list of songs. A click plays the song immediately, so the player can compare the songs.
    fn music(&mut self, session: &mut Session) {
        let k = self.k;
        let inner = self.front_panel(session, "Music", vec2(720.0, 630.0));
        let songs = Track::ALL.into_iter().map(|t| (Some(t), t.title(), t.mood()));
        for (i, (track, title, detail)) in songs.chain([(None, "Off", "The game plays without music.")]).enumerate() {
            let rect = Rect::from_min_size(inner.min + vec2(0.0, (76.0 + 94.0 * i as f32) * k), vec2(inner.width(), 82.0 * k));
            let dye = if track.is_some() { i } else { 5 };
            let is_on = track == session.settings.music_on.then_some(session.settings.track);
            let response = self.area(rect, &format!("{title}. {detail}"), is_on);
            self.fill(rect, 7.0, paint(CREAM, if is_on { 1.0 } else if response.hovered() { 0.12 } else { 0.05 }));
            let y = rect.center().y;
            self.picture(Picture::Spool(dye), Rect::from_min_size(pos2(rect.left() + 20.0 * k, y - 22.0 * k), Vec2::splat(44.0 * k)));
            let x = rect.left() + 84.0 * k;
            self.text(pos2(x, y - 14.0 * k), Side::Left, title, Type::Slab, 25.0 * k, if is_on { paint(INK, 1.0) } else { paint(DYES[dye].rgb, 1.0) });
            self.text(pos2(x, y + 16.0 * k), Side::Left, detail, Type::Body, 17.0 * k, if is_on { paint(INK, 0.8) } else { paint(SOFT, 1.0) });
            if response.clicked() {
                session.settings.music_on = track.is_some();
                session.settings.track = track.unwrap_or(session.settings.track);
            }
        }
    }

    /// Explains each button. The outline of a button tells who feels the effect.
    fn guide(&mut self, session: &mut Session) {
        let k = self.k;
        let inner = self.front_panel(session, "Button guide", vec2(1190.0, 738.0));
        let width = (inner.width() - 72.0 * k) / 3.0;
        let columns = [("Round: for you", Audience::Me), ("Scalloped: for rivals", Audience::Rivals), ("Square: for everyone", Audience::Everyone)];
        for (i, (title, audience)) in columns.into_iter().enumerate() {
            let left = inner.left() + (width + 36.0 * k) * i as f32;
            self.text(pos2(left, inner.top() + 94.0 * k), Side::Left, title, Type::Heavy, 21.0 * k, paint(audience_rgb(audience), 1.0));
            let mut top = inner.top() + 130.0 * k;
            for (number, notion) in Notion::ALL.into_iter().enumerate().filter(|(_, n)| n.audience() == audience) {
                let summary = self.paragraph(notion.summary(), 16.5 * k, width - 72.0 * k, 22.0 * k, paint(SOFT, 1.0));
                let height = (26.0 * k + summary.size().y).max(60.0 * k);
                let middle = top + height / 2.0;
                self.picture(Picture::Badge(number), Rect::from_min_size(pos2(left, middle - 27.0 * k), Vec2::splat(54.0 * k)));
                let first = middle - (26.0 * k + summary.size().y) / 2.0;
                self.text(pos2(left + 72.0 * k, first + 11.0 * k), Side::Left, notion.title(), Type::Heavy, 20.0 * k, paint(CREAM, 1.0));
                self.ui.painter().galley(pos2(left + 72.0 * k, first + 26.0 * k), summary, Color32::WHITE);
                top += height + 24.0 * k;
            }
        }
    }

    /// The label about a new version of the game. It covers the menu.
    fn update(&mut self, session: &mut Session, step: Step) {
        let k = self.k;
        // The controls below the label must not get the clicks.
        self.ui.interact(self.area, self.ui.scope_id().with("cover"), Sense::click_and_drag());
        self.ui.painter().rect_filled(self.area, 0.0, paint(BLACK, 0.62));
        let center = self.area.center();
        self.label(Rect::from_center_size(center, vec2(700.0, 340.0) * k), OCHRE);
        let title = |text: &str| {
            self.text(center - vec2(0.0, 104.0) * k, Side::Center, text, Type::Slab, self.fitted(text, Type::Slab, 42.0 * k, 600.0 * k), paint(CREAM, 1.0));
        };
        let line = |text: &str| {
            let mut job = LayoutJob { halign: egui::Align::Center, ..Default::default() };
            job.wrap.max_width = 630.0 * k;
            job.append(text, 0.0, TextFormat { line_height: Some(28.0 * k), ..TextFormat::simple(Type::Body.font(19.0 * k), paint(SOFT, 1.0)) });
            self.ui.painter().galley(center - vec2(0.0, 64.0) * k, self.ui.painter().layout_job(job), Color32::WHITE);
        };
        // Draws the small buttons in one row, and returns the number of the button that the player clicked.
        let small = |names: &[&str]| {
            let total: f32 = names.iter().map(|n| self.width(n, Type::Body, 18.0 * k) + 48.0 * k).sum::<f32>() + 16.0 * k * (names.len() - 1) as f32;
            let (mut x, mut clicked) = (center.x - total / 2.0, None);
            for (i, name) in names.iter().enumerate() {
                let (response, width) = self.quiet_button(pos2(x, center.y + 88.0 * k), name);
                x += width + 16.0 * k;
                clicked = clicked.or(response.clicked().then_some(i));
            }
            clicked
        };
        match step {
            Step::None => {}
            Step::Ready(release) => {
                title(&format!("{} {} is here", crate::NAME, release.version));
                let can_install = session.updates.can_install();
                line(&if can_install {
                    format!("You have version {}. The update keeps your settings.", env!("CARGO_PKG_VERSION"))
                } else {
                    format!("You have version {}. Get the new one from our page.", env!("CARGO_PKG_VERSION"))
                });
                if self.main_button(center + vec2(0.0, 32.0) * k, if can_install { "Update" } else { "Open the page" }) {
                    if can_install { session.updates.install() } else { session.updates.open_page() }
                }
                match small(&["Skip this version", "Later"]) {
                    Some(0) => session.skip_update(),
                    Some(_) => session.updates.close(),
                    None => {}
                }
            }
            Step::Loading(part) => {
                title("The new version is on its way");
                line("The game starts again when it is ready.");
                let bar = Rect::from_center_size(center + vec2(0.0, 24.0) * k, vec2(520.0, 26.0) * k);
                self.fill(bar, 7.0, paint(CREAM, 0.13));
                self.fill(Rect::from_min_size(bar.min, vec2((bar.width() * part).max(14.0 * k), bar.height())), 7.0, paint(OCHRE, 1.0));
                if small(&["Stop"]).is_some() {
                    session.updates.close();
                }
            }
            Step::Installed => {
                title("The new version is ready");
                line("The game starts again now.");
            }
            Step::Failed(problem) => {
                title("The update did not work");
                line(&problem);
                if self.main_button(center + vec2(0.0, 32.0) * k, "Open the page") {
                    session.updates.open_page();
                }
                if small(&["Later"]).is_some() {
                    session.updates.close();
                }
            }
        }
    }

    // The match

    fn score_strip(&mut self, session: &Session) {
        let k = self.k;
        let (left, right) = (self.area.left() + 40.0 * k, self.area.right() - 40.0 * k);
        let middle = self.area.top() + 69.0 * k;
        let target = format!("First to {}", session.score.target);
        let space = self.width(&target, Type::Slab, 26.0 * k);
        self.text(pos2(right, middle - 14.0 * k), Side::Right, &target, Type::Slab, 26.0 * k, paint(CREAM, 1.0));
        self.text(pos2(right, middle + 15.0 * k), Side::Right, &format!("with a lead of {}", Match::LEAD), Type::Body, 16.0 * k, paint(SOFT, 1.0));

        let width = ((right - left - space - 10.0 * k) / session.player_count() as f32).min(210.0 * k);
        for player in 0..session.player_count() {
            let x = left + width * player as f32;
            let opacity = if session.round.needles[player].alive { 1.0 } else { 0.38 };
            self.ui.set_opacity(opacity);
            self.score(session, player, pos2(x, middle), width);
            self.ui.set_opacity(1.0);
        }
    }

    fn score(&mut self, session: &Session, player: usize, at: Pos2, width: f32) {
        let k = self.k;
        self.picture(Picture::Spool(session.seat_of(player)), Rect::from_min_size(at - vec2(0.0, 24.0 * k), Vec2::splat(48.0 * k)));
        let x = at.x + 60.0 * k;
        let bot = if session.is_bot(player) { self.width("bot", Type::Body, 15.0 * k) + 6.0 * k } else { 0.0 };
        let name = session.name(player);
        let size = self.fitted(name, Type::Heavy, 18.0 * k, width - 74.0 * k - bot);
        let end = x + self.text(pos2(x, at.y - 22.0 * k), Side::Left, name, Type::Heavy, size, paint(session.color(player), 1.0));
        if bot > 0.0 {
            self.text(pos2(end + 6.0 * k, at.y - 21.0 * k), Side::Left, "bot", Type::Body, 15.0 * k, paint(SOFT, 1.0));
        }

        // A new point makes the number jump for a short time.
        let points = session.score.scores[player];
        let late = self.ui.ctx().animate_value_with_time(Id::unique(("score", player)), points as f32, 0.3);
        let jump = (points as f32 - late).clamp(0.0, 1.0);
        let color = paint(blend(CREAM, session.color(player), jump), 1.0);
        let number = self.text(pos2(x, at.y + (9.0 - 6.0 * jump) * k), Side::Left, &points.to_string(), Type::Slab, 38.0 * k, color);
        for (i, (notion, part)) in session.timers(player).into_iter().enumerate() {
            let center = pos2(x + number + (22.0 + 28.0 * i as f32) * k, at.y + 9.0 * k);
            self.picture(Picture::Badge(notion as usize), Rect::from_center_size(center, Vec2::splat(20.0 * k)));
            let steps = (part * 36.0).ceil() as usize;
            let point = |i: usize| center + Vec2::angled(i as f32 / 36.0 * TAU - FRAC_PI_2) * 12.2 * k;
            self.ui.painter().add(Shape::line((0..=steps).map(point).collect(), Stroke::new(1.8 * k, paint(CREAM, 1.0))));
        }
    }

    fn message(&mut self, session: &Session) {
        let menu = ("Esc", "menu");
        match session.phase {
            Phase::Ready => self.bar("Threads ready", &[("Space", "start"), menu], None),
            Phase::Paused => self.card("Paused", "The needles wait for you.", &[("Space", "continue"), menu], None),
            Phase::RoundOver => {
                let title = session.survivor.map_or("Nobody survived".into(), |p| format!("{} wins the round", session.name(p)));
                self.bar(&title, &[("Space", "next round"), menu], session.survivor.map(|p| session.color(p)));
            }
            Phase::MatchOver => {
                let winner = session.score.winner().unwrap_or(0);
                let detail = format!("Final score: {} points", session.score.scores[winner]);
                self.card(&format!("{} wins the match", session.name(winner)), &detail, &[("Space", "menu")], Some(session.color(winner)));
            }
            Phase::Menu | Phase::Playing => {}
        }
    }

    /// A low bar at the lower edge. It stays below the area where the needles start, so it covers no needle.
    fn bar(&self, title: &str, keys: &[(&str, &str)], tint: Option<Rgb>) {
        let k = self.k;
        let (word, hints) = (self.width(title, Type::Slab, 32.0 * k), self.hints(None, keys));
        let size = vec2(word + hints + 132.0 * k, 88.0 * k);
        let rect = Rect::from_min_size(pos2(self.area.center().x - size.x / 2.0, self.area.bottom() - 114.0 * k), size);
        self.label(rect, tint.unwrap_or(OCHRE));
        let start = pos2(rect.left() + 44.0 * k, rect.center().y);
        self.text(start, Side::Left, title, Type::Slab, 32.0 * k, paint(tint.unwrap_or(CREAM), 1.0));
        self.hints(Some(start + vec2(word + 44.0 * k, 0.0)), keys);
    }

    fn card(&self, title: &str, detail: &str, keys: &[(&str, &str)], tint: Option<Rgb>) {
        let (k, center) = (self.k, self.area.center());
        let hints = self.hints(None, keys);
        let width = self.width(title, Type::Slab, 46.0 * k).max(self.width(detail, Type::Body, 21.0 * k)).max(hints);
        self.label(Rect::from_center_size(center, vec2(width + 144.0 * k, 262.0 * k)), tint.unwrap_or(OCHRE));
        self.text(center - vec2(0.0, 56.0 * k), Side::Center, title, Type::Slab, 46.0 * k, paint(tint.unwrap_or(CREAM), 1.0));
        self.text(center - vec2(0.0, 2.0 * k), Side::Center, detail, Type::Body, 21.0 * k, paint(SOFT, 1.0));
        self.hints(Some(center + vec2(-hints / 2.0, 62.0 * k)), keys);
    }

    /// Draws the keys and their actions. Without a point, it only returns the width.
    fn hints(&self, at: Option<Pos2>, keys: &[(&str, &str)]) -> f32 {
        let k = self.k;
        let mut x = 0.0;
        for (key, action) in keys {
            let cap = self.width(key, Type::Heavy, 18.0 * k) + 30.0 * k;
            if let Some(at) = at {
                let rect = Rect::from_min_size(at + vec2(x, -19.0 * k), vec2(cap, 38.0 * k));
                self.fill(rect, 6.0, paint(CREAM, 0.15));
                self.text(rect.center(), Side::Center, key, Type::Heavy, 18.0 * k, paint(CREAM, 1.0));
                self.text(pos2(rect.right() + 11.0 * k, at.y), Side::Left, action, Type::Body, 20.0 * k, paint(CREAM, 1.0));
            }
            x += cap + 41.0 * k + self.width(action, Type::Body, 20.0 * k);
        }
        x - 30.0 * k
    }
}

/// Runs the interface for one picture.
pub fn run(ctx: &egui::Context, input: egui::RawInput, session: &mut Session, pictures: &mut Pictures) -> (egui::FullOutput, Option<Wish>) {
    let mut wish = None;
    Kit::forget_fields(ctx, session.naming);
    let output = ctx.run_ui(input, |ui| wish = show(ui, session, pictures).or(wish));
    (output, wish)
}
