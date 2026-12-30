//! Tests the menus without a window, and writes an image of each screen.
//!
//! Usage: `cargo run --release -p loose-threads --example snapshots -- <folder>`

use egui::{Event, Modifiers, PointerButton, Pos2, RawInput, Rect, pos2, vec2};
use loose_audio::{Audio, Track};
use loose_rules::{Level, Notion};
use loose_threads::screen::{Interface, Screen};
use loose_threads::session::{Panel, Phase, Session};
use loose_threads::settings::{Key, Length, Role, Store};
use loose_threads::ui::{self, Pictures, Wish};
use loose_threads::update::{Place, Release, Step, Updates};
use std::path::PathBuf;
use std::time::Instant;
use winit::keyboard::{Key as Meaning, KeyCode, NamedKey};

struct Stage {
    session: Session,
    screen: Screen,
    ctx: egui::Context,
    pictures: Pictures,
    /// The size of the window in points, and the number of pixels in one point.
    size: (f32, f32),
    points: f32,
    time: f64,
    folder: PathBuf,
}

impl Stage {
    fn frame(&mut self, events: Vec<Event>) -> (Interface, Option<Wish>) {
        self.time += 1.0 / 60.0;
        let mut input = RawInput { screen_rect: Some(Rect::from_min_size(Pos2::ZERO, vec2(self.size.0, self.size.1))), time: Some(self.time), events, focused: true, ..Default::default() };
        input.viewports.entry(egui::ViewportId::ROOT).or_default().native_pixels_per_point = Some(self.points);
        let (output, wish) = ui::run(&self.ctx, input, &mut self.session, &mut self.pictures);
        let points = output.pixels_per_point;
        (Interface { shapes: self.ctx.tessellate(output.shapes, points), textures: output.textures_delta, points }, wish)
    }

    fn pixels(&self) -> (u32, u32) {
        ((self.size.0 * self.points) as u32, (self.size.1 * self.points) as u32)
    }

    /// Draws two pictures, because some parts of the interface need the sizes of the first one.
    fn shoot(&mut self, name: &str) {
        let size = self.pixels();
        let (first, _) = self.frame(vec![]);
        self.screen.capture(&self.session, first, size, 10.0).expect("The device draws a picture.");
        let (second, _) = self.frame(vec![]);
        let picture = self.screen.capture(&self.session, second, size, 10.0).expect("The device draws a picture.");
        // The window has no transparency, so the images have none.
        let picture = image::DynamicImage::from(picture).into_rgb8();
        picture.save(self.folder.join(format!("{name}.png"))).expect("The folder accepts files.");
    }

    /// Runs the interface with some events. The textures go to the device, so the next picture has them.
    /// The picture is small, because nobody looks at it.
    fn send(&mut self, events: Vec<Event>) -> Option<Wish> {
        let (interface, wish) = self.frame(events);
        self.screen.capture(&self.session, interface, (320, 215), 0.0).expect("The device draws a picture.");
        wish
    }

    /// Clicks at a point of the design size of 1280 x 860.
    fn click(&mut self, x: f32, y: f32) -> Option<Wish> {
        let pos = pos2(x * self.size.0 / 1280.0, y * self.size.1 / 860.0);
        let button = |pressed| Event::PointerButton { pos, button: PointerButton::Primary, pressed, modifiers: Modifiers::NONE };
        self.send(vec![Event::PointerMoved(pos)]);
        self.send(vec![button(true)]);
        let wish = self.send(vec![button(false)]);
        self.send(vec![Event::PointerGone]);
        wish
    }

    fn press(&mut self, code: KeyCode, meaning: Meaning) -> bool {
        let is_used = self.session.key_down(Key::new(code, &meaning), false);
        self.session.key_up(code);
        is_used
    }

    fn space(&mut self) {
        self.press(KeyCode::Space, Meaning::Named(NamedKey::Space));
    }

    fn play(&mut self, seconds: f32) {
        for _ in 0..(seconds * 60.0) as usize {
            self.session.advance(1.0 / 60.0);
        }
    }

    fn play_until(&mut self, limit: f32, is_ready: impl Fn(&Session) -> bool) -> bool {
        for _ in 0..(limit * 60.0) as usize {
            if is_ready(&self.session) {
                return true;
            }
            self.session.advance(1.0 / 60.0);
        }
        is_ready(&self.session)
    }

    /// Starts new matches until one round has at least four living needles after some seconds.
    fn full_round(&mut self, seconds: f32) {
        loop {
            self.session.quit_to_menu();
            self.session.start_match();
            self.space();
            self.play(seconds);
            if self.session.phase == Phase::Playing && self.session.round.needles.iter().filter(|n| n.alive).count() >= 4 {
                return;
            }
        }
    }
}

fn check(name: &str, is_correct: bool) {
    println!("{} {name}", if is_correct { "ok    " } else { "FAILED" });
    if !is_correct {
        std::process::exit(1);
    }
}

fn letter(text: &str) -> Meaning {
    Meaning::Character(text.into())
}

fn main() {
    let folder = PathBuf::from(std::env::args().nth(1).unwrap_or_else(|| "snapshots".into()));
    std::fs::create_dir_all(&folder).expect("The game can make the folder.");
    let (screen, device) = Screen::without_window().expect("The computer has a graphics device.");
    println!("{device}");
    let ctx = egui::Context::default();
    ui::prepare(&ctx);
    let store = Store { file: Some(folder.join("settings.json")) };
    let _ = std::fs::remove_file(folder.join("settings.json"));
    let session = Session::new(store.clone(), Audio::silent());
    let mut stage = Stage { session, screen, ctx, pictures: Pictures::default(), size: (1280.0, 860.0), points: 2.0, time: 0.0, folder };
    test(&mut stage, &store);
}

fn test(stage: &mut Stage, store: &Store) {
    stage.play(6.0);
    stage.shoot("01-menu");

    // The label about a new version. The keys do not start a match or an update.
    let ready = || Step::Ready(Release { version: "9.8.7".into(), ..Default::default() });
    stage.session.updates.set(ready());
    stage.shoot("01-update-page");
    stage.space();
    check("a key does not start a match or an update", stage.session.phase == Phase::Menu && stage.session.updates.step() == ready());
    stage.click(640.0 + 90.0, 430.0 + 113.0);
    check("Later closes the label", stage.session.updates.step() == Step::None && stage.session.settings.skipped_version.is_none());
    stage.session.updates = Updates::new("", Place::Installed, PathBuf::new());
    stage.session.updates.set(ready());
    stage.shoot("01-update-ready");
    stage.click(690.0, 165.0);
    check("the menu below the label gets no clicks", stage.session.naming.is_none());
    stage.click(640.0 - 60.0, 430.0 + 113.0);
    check("the game remembers the version that the players skip", stage.session.updates.step() == Step::None && stage.session.settings.skipped_version.as_deref() == Some("9.8.7"));
    stage.session.updates.set(Step::Loading(0.4));
    stage.shoot("01-update-loading");
    stage.click(640.0, 430.0 + 113.0);
    check("Stop closes the label", stage.session.updates.step() == Step::None);
    stage.session.updates.set(Step::Failed("The download stopped. Look at your internet connection, and try again.".into()));
    stage.shoot("01-update-failed");
    stage.press(KeyCode::Escape, Meaning::Named(NamedKey::Escape));
    check("Escape closes the label", stage.session.updates.step() == Step::None);

    // Names
    stage.click(690.0, 165.0);
    check("a click on a name starts the change", stage.session.naming == Some(0));
    stage.send(vec![]);
    check("the letters go to the text field", !stage.press(KeyCode::KeyK, letter("k")));
    stage.send(vec![Event::Text("Katarina the Great".into())]);
    check("the first letter replaces the old name, and the length has a limit", stage.session.draft == "Katarina the");
    stage.shoot("02-name");
    stage.press(KeyCode::Tab, Meaning::Named(NamedKey::Tab));
    check("Tab goes to the next name", stage.session.naming == Some(1) && stage.session.seat_name(0) == "Katarina the");
    stage.send(vec![]);
    stage.send(vec![Event::Text("Жељко".into())]);
    stage.press(KeyCode::Enter, Meaning::Named(NamedKey::Enter));
    check("Return stores the name", stage.session.naming.is_none() && stage.session.seat_name(1) == "Жељко");
    stage.click(690.0, 254.0);
    stage.send(vec![Event::Text("Ana".into())]);
    stage.click(300.0, 830.0);
    check("a click beside the field stores the name", stage.session.naming.is_none() && stage.session.seat_name(1) == "Ana");
    stage.session.settings.seats[1].name = Some("Жељко".into());
    stage.session.begin_naming(2);
    stage.session.draft = "   ".into();
    stage.session.finish_naming();
    check("an empty name gives the usual name", stage.session.seat_name(2) == "Weld");

    // Keys
    stage.click(1083.0, 169.0);
    check("a click on a key waits for a new key", stage.session.capture.is_some());
    stage.shoot("03-key");
    stage.press(KeyCode::Space, Meaning::Named(NamedKey::Space));
    check("a player cannot use Space", stage.session.notice.is_some() && stage.session.capture.is_some());
    stage.press(KeyCode::KeyZ, letter("z"));
    stage.press(KeyCode::KeyZ, letter("z"));
    check("one key has only one direction", stage.session.notice.is_some() && stage.session.capture.is_some());
    stage.press(KeyCode::ShiftRight, Meaning::Named(NamedKey::Shift));
    let keys = &stage.session.settings.seats[0];
    check("a player gets two new keys", stage.session.capture.is_none() && keys.left.label == "Z" && keys.right.code == KeyCode::ShiftRight);

    // Panels and options
    stage.session.open(Panel::Guide);
    stage.shoot("04-guide");
    stage.press(KeyCode::Escape, Meaning::Named(NamedKey::Escape));
    stage.session.open(Panel::Music);
    stage.click(500.0, 340.0);
    check("a click selects a song", stage.session.settings.track == Track::NightShift && stage.session.panel == Some(Panel::Music));
    stage.shoot("05-music");
    stage.click(100.0, 100.0);
    check("a click beside the panel closes it", stage.session.panel.is_none());
    stage.click(183.0, 350.0);
    check("a click selects the plain mode", !stage.session.settings.is_fancy);
    stage.session.settings.is_fancy = true;
    let mut wishes = vec![];
    for x in (300..1000).step_by(40) {
        wishes.extend(stage.click(x as f32, 778.0));
        stage.session.panel = None;
    }
    stage.session.settings.sound_on = true;
    check("the lower buttons ask for full screen and for the exit", wishes.contains(&Wish::FullScreen) && wishes.contains(&Wish::Quit));

    // The match
    for (i, seat) in stage.session.settings.seats.iter_mut().enumerate() {
        seat.role = if i == 0 { Role::Person } else { Role::Bot };
    }
    (stage.session.settings.length, stage.session.settings.bot_level) = (Length::Short, Level::Medium);
    stage.click(270.0, 670.0);
    check("a click starts the match", stage.session.phase == Phase::Ready);
    stage.shoot("06-ready");
    stage.space();
    let start = stage.session.round.needles[0].angle;
    stage.session.key_down(Key::new(KeyCode::ShiftRight, &Meaning::Named(NamedKey::Shift)), false);
    stage.play(0.3);
    check("the key of a person steers the needle", stage.session.round.needles[0].angle > start + 0.5);
    stage.session.window_lost_focus();
    check("the game stops when the window is not active", stage.session.phase == Phase::Paused);
    stage.shoot("07-paused");
    stage.space();
    for notion in [Notion::Quickstitch, Notion::NoHems, Notion::Yarn] {
        stage.session.round.apply(notion, 1);
    }
    stage.play(1.0);
    stage.shoot("08-playing");
    stage.session.round.apply(Notion::LampOut, 1);
    stage.play(0.2);
    stage.shoot("09-lamp-out");
    check("the round ends", stage.play_until(200.0, |s| s.phase == Phase::RoundOver));
    stage.play(0.2);
    stage.shoot("10-round-over");
    let mut rounds = 1;
    while stage.session.phase != Phase::MatchOver && rounds < 60 {
        stage.play(0.8);
        stage.space();
        stage.space();
        stage.play_until(200.0, |s| matches!(s.phase, Phase::RoundOver | Phase::MatchOver));
        rounds += 1;
    }
    let scores = &stage.session.score.scores;
    check(&format!("the match ends after {rounds} rounds with the scores {scores:?}"), stage.session.phase == Phase::MatchOver);
    stage.play(0.25);
    stage.shoot("11-match-over");
    stage.play(1.0);
    stage.space();
    check("Space goes back to the menu", stage.session.phase == Phase::Menu);
    check("the file keeps the settings", store.load() == stage.session.settings);

    // Other window sizes
    for (name, size, points) in [("12-small", (1000.0, 680.0), 1.0), ("13-wide", (1920.0, 800.0), 1.0), ("14-large", (2560.0, 1440.0), 1.5)] {
        (stage.size, stage.points) = (size, points);
        stage.play(2.0);
        stage.shoot(name);
        stage.full_round(3.0);
        stage.shoot(&format!("{name}-match"));
        stage.session.quit_to_menu();
    }

    // Speed
    (stage.size, stage.points) = ((1280.0, 860.0), 2.0);
    stage.full_round(8.0);
    let (start, mut count) = (Instant::now(), 0);
    while start.elapsed().as_secs_f32() < 2.0 {
        count += 1;
        stage.session.advance(0.0);
        let (interface, _) = stage.frame(vec![]);
        stage.screen.capture(&stage.session, interface, (2560, 1720), 0.016).expect("The device draws a picture.");
    }
    println!("one picture of 2560 x 1720 needs {:.1} ms with the copy from the device", start.elapsed().as_secs_f64() / count as f64 * 1000.0);
}
