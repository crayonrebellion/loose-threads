use crate::effects::Effects;
use crate::look::{DYES, Rgb, audience_rgb};
use crate::settings::{Key, Role, Seat, Settings, Store};
use crate::update::{Step, Updates};
use loose_audio::{Audio, Effect as Sound};
use loose_rules::{Audience, Bot, EffectKind, Event, Level, Match, Notion, Random, Round, Rules, Vec2};
use std::collections::HashSet;
use winit::keyboard::KeyCode;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    Menu,
    Ready,
    Playing,
    Paused,
    RoundOver,
    MatchOver,
}

/// The key that the player wants to change.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct Capture {
    pub seat: usize,
    pub is_left: bool,
}

/// A panel in front of the menu.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Panel {
    Guide,
    Music,
}

/// Owns the match, reads the keyboard, and connects the rules to the graphics and the sounds.
pub struct Session {
    pub phase: Phase,
    pub settings: Settings,
    pub capture: Option<Capture>,
    /// The seat whose name the player types now, and the text.
    pub naming: Option<usize>,
    pub draft: String,
    pub notice: Option<String>,
    pub survivor: Option<usize>,
    pub panel: Option<Panel>,
    pub round: Round,
    pub effects: Effects,
    pub score: Match,
    pub audio: Audio,
    pub updates: Updates,
    store: Store,
    /// The settings that the file has.
    saved: Settings,
    /// The seat of each player in the round.
    active: Vec<usize>,
    bots: Vec<Bot>,
    pressed: HashSet<KeyCode>,
    clock: f32,
    demo_rest: f32,
    /// The time before the player can continue. It prevents an accidental start of the next round.
    until_continue: f32,
    random: Random,
}

const ENTER: [KeyCode; 2] = [KeyCode::Enter, KeyCode::NumpadEnter];

/// The game uses these keys, so a player cannot steer with them.
fn is_reserved(code: KeyCode) -> bool {
    use KeyCode::*;
    matches!(code, Space | Escape | Enter | NumpadEnter | Tab | KeyP | F11 | SuperLeft | SuperRight)
}

impl Session {
    pub fn new(store: Store, audio: Audio) -> Self {
        let settings = store.load();
        let mut random = Random::from_system();
        let round = Round::new(5, Rules::new(true), random.number());
        let mut session = Self {
            phase: Phase::Menu,
            saved: settings.clone(),
            settings,
            capture: None,
            naming: None,
            draft: String::new(),
            notice: None,
            survivor: None,
            panel: None,
            round,
            effects: Effects::default(),
            score: Match::new(2, 20),
            audio,
            updates: Updates::default(),
            store,
            active: vec![],
            bots: vec![],
            pressed: HashSet::new(),
            clock: 0.0,
            demo_rest: 0.0,
            until_continue: 0.0,
            random,
        };
        session.start_demo();
        session.apply_settings();
        session
    }

    /// Gives the settings to the audio, and writes them to the file after a change.
    fn apply_settings(&mut self) {
        (self.audio.track, self.audio.music_on, self.audio.effects_on) = (self.settings.track, self.settings.music_on, self.settings.sound_on);
        if self.settings != self.saved {
            self.store.save(&self.settings);
            self.saved = self.settings.clone();
        }
    }

    pub fn seat_of(&self, player: usize) -> usize {
        self.active.get(player).copied().unwrap_or(player)
    }

    pub fn player_count(&self) -> usize {
        self.active.len()
    }

    pub fn color(&self, player: usize) -> Rgb {
        DYES[self.seat_of(player)].rgb
    }

    pub fn seat_name(&self, seat: usize) -> &str {
        self.settings.seats[seat].name.as_deref().unwrap_or(DYES[seat].name)
    }

    pub fn name(&self, player: usize) -> &str {
        self.seat_name(self.seat_of(player))
    }

    pub fn is_bot(&self, player: usize) -> bool {
        self.settings.seats[self.seat_of(player)].role == Role::Bot
    }

    /// The buttons that change a needle now, with the part of the time that remains. The list has a maximum of three.
    pub fn timers(&self, player: usize) -> Vec<(Notion, f32)> {
        let effects = &self.round.needles[player].effects;
        effects[effects.len().saturating_sub(3)..].iter().map(|e| (e.notion, e.remaining / e.notion.duration())).collect()
    }

    fn tap(&self) {
        self.audio.play(Sound::Tap, 1.0, 0.0);
    }

    // Updates

    /// The message about a new version. It shows only on the menu, and it waits until nobody types and no panel is open.
    pub fn update(&self) -> Option<Step> {
        let is_free = self.phase == Phase::Menu && self.naming.is_none() && self.capture.is_none() && self.panel.is_none();
        is_free.then(|| self.updates.step()).filter(|step| *step != Step::None)
    }

    /// The game does not show this version again, but it shows the version after it.
    pub fn skip_update(&mut self) {
        if let Step::Ready(release) = self.updates.step() {
            self.settings.skipped_version = Some(release.version);
        }
        self.updates.close();
        self.tap();
    }

    // Menu actions

    pub fn begin_naming(&mut self, seat: usize) {
        self.finish_naming();
        (self.capture, self.notice) = (None, None);
        self.draft = self.seat_name(seat).into();
        self.naming = Some(seat);
        self.tap();
    }

    /// Stores the typed name. An empty name gives the usual name again.
    pub fn finish_naming(&mut self) {
        if let Some(seat) = self.naming.take() {
            self.settings.seats[seat].name = Seat::clean(&self.draft).filter(|name| name != DYES[seat].name);
        }
    }

    pub fn set_role(&mut self, role: Role, seat: usize) {
        self.finish_naming();
        self.settings.seats[seat].role = role;
        (self.capture, self.notice) = (None, None);
        self.tap();
    }

    pub fn begin_capture(&mut self, seat: usize, is_left: bool) {
        self.finish_naming();
        (self.capture, self.notice) = (Some(Capture { seat, is_left }), None);
        self.tap();
    }

    pub fn open(&mut self, panel: Panel) {
        self.finish_naming();
        self.capture = None;
        self.panel = Some(panel);
    }

    pub fn start_match(&mut self) {
        self.finish_naming();
        let seats: Vec<usize> = (0..6).filter(|i| self.settings.seats[*i].role != Role::Off).collect();
        if seats.len() < 2 {
            self.notice = Some("Add a second player to start. A player can be a person or a bot.".into());
            return;
        }
        (self.capture, self.notice, self.panel) = (None, None, None);
        self.score = Match::new(seats.len(), self.settings.length as u32);
        self.active = seats;
        self.prepare_round();
    }

    pub fn quit_to_menu(&mut self) {
        self.phase = Phase::Menu;
        self.audio.intensity = 0.5;
        self.start_demo();
    }

    pub fn pause(&mut self) {
        if self.phase == Phase::Playing {
            self.phase = Phase::Paused;
            self.audio.intensity = 0.35;
        }
    }

    /// The game ends: the match stops, the audio stops, and the file gets the settings.
    pub fn shut_down(&mut self) {
        self.finish_naming();
        self.pause();
        self.apply_settings();
        self.audio.shut_down();
    }

    pub fn window_lost_focus(&mut self) {
        self.pressed.clear();
        self.pause();
    }

    fn prepare_round(&mut self) {
        self.start_round(self.active.len(), self.settings.is_fancy, self.settings.bot_level);
        self.survivor = None;
        self.phase = Phase::Ready;
        self.audio.intensity = 0.6;
    }

    /// Bots play behind the menu.
    fn start_demo(&mut self) {
        self.active = (0..5).collect();
        self.random.shuffle(&mut self.active);
        self.start_round(5, true, Level::Hard);
        self.demo_rest = 2.2;
    }

    fn start_round(&mut self, players: usize, buttons: bool, level: Level) {
        self.round = Round::new(players, Rules::new(buttons), self.random.number());
        self.bots = (0..players).map(|_| Bot::new(level, self.random.number())).collect();
        self.effects = Effects::default();
        self.clock = 0.0;
    }

    // Keyboard

    /// Returns true when the game used the key.
    pub fn key_down(&mut self, key: Key, repeats: bool) -> bool {
        let code = key.code;
        if let Some(seat) = self.naming {
            // The text field gets all keys except these.
            match code {
                KeyCode::Escape => self.naming = None,
                KeyCode::Tab => self.begin_naming((seat + 1) % 6),
                _ if ENTER.contains(&code) => self.finish_naming(),
                _ => return false,
            }
            return true;
        }
        if repeats {
            return true;
        }
        self.pressed.insert(code);
        if let Some(slot) = self.capture {
            self.bind(key, slot);
            return true;
        }
        // Only a click starts an update, because a child can press a key by accident.
        if let Some(step) = self.update() {
            if code == KeyCode::Escape && step != Step::Installed {
                self.updates.close();
            }
            return true;
        }
        use KeyCode::{Escape, KeyP, Space};
        let can_continue = self.until_continue <= 0.0;
        match (self.phase, code) {
            (Phase::Menu, Escape) => self.panel = None,
            (Phase::Menu, _) if code == Space || ENTER.contains(&code) => self.start_match(),
            (Phase::Ready, Space) => {
                self.phase = Phase::Playing;
                self.audio.play(Sound::Start, 1.0, 0.0);
                self.audio.intensity = 1.0;
            }
            (Phase::Playing, Space | Escape | KeyP) => self.pause(),
            (Phase::Paused, Space | KeyP) => {
                self.phase = Phase::Playing;
                self.audio.intensity = 1.0;
            }
            (Phase::RoundOver, Space) if can_continue => self.prepare_round(),
            (Phase::MatchOver, Space) if can_continue => self.quit_to_menu(),
            (Phase::Paused | Phase::Ready | Phase::RoundOver | Phase::MatchOver, Escape) => self.quit_to_menu(),
            _ => {}
        }
        true
    }

    pub fn key_up(&mut self, code: KeyCode) {
        self.pressed.remove(&code);
    }

    fn bind(&mut self, key: Key, slot: Capture) {
        if key.code == KeyCode::Escape {
            self.capture = None;
            return;
        }
        if is_reserved(key.code) {
            self.notice = Some("The game uses that key. Press a different key.".into());
            return;
        }
        for (i, seat) in self.settings.seats.iter().enumerate().filter(|(i, s)| s.role == Role::Person || *i == slot.seat) {
            let is_taken = |side: &Key, is_left: bool| side.code == key.code && !(i == slot.seat && slot.is_left == is_left);
            if is_taken(&seat.left, true) || is_taken(&seat.right, false) {
                self.notice = Some(format!("{} already uses the key {}. Press a different key.", self.seat_name(i), key.label));
                return;
            }
        }
        let seat = &mut self.settings.seats[slot.seat];
        *if slot.is_left { &mut seat.left } else { &mut seat.right } = key;
        self.notice = None;
        self.tap();
        // After the left key, the game asks for the right key.
        self.capture = slot.is_left.then_some(Capture { seat: slot.seat, is_left: false });
    }

    // Time

    pub fn advance(&mut self, dt: f32) {
        self.apply_settings();
        self.audio.update();
        if self.phase == Phase::Paused {
            return;
        }
        self.effects.update(dt);
        self.until_continue -= dt;
        if matches!(self.phase, Phase::Playing | Phase::Menu) && !self.round.finished {
            self.clock += dt;
            while self.clock >= Round::TICK && !self.round.finished {
                self.clock -= Round::TICK;
                self.steer();
                self.round.step();
                for event in self.round.take_events() {
                    self.handle(event);
                }
            }
        } else if self.phase == Phase::Menu {
            self.demo_rest -= dt;
            if self.demo_rest <= 0.0 {
                self.start_demo();
            }
        }
    }

    fn steer(&mut self) {
        for i in 0..self.round.needles.len() {
            if !self.round.needles[i].alive {
                continue;
            }
            let input = if self.phase == Phase::Menu || self.is_bot(i) {
                self.bots[i].decide(i, &self.round)
            } else {
                let seat = &self.settings.seats[self.seat_of(i)];
                self.pressed.contains(&seat.right.code) as i32 - self.pressed.contains(&seat.left.code) as i32
            };
            self.round.set_input(i, input);
        }
    }

    /// Plays the sound of an event. The game behind the menu is silent.
    fn play(&self, sound: Sound, volume: f32, at: Option<Vec2>) {
        if self.phase != Phase::Menu {
            self.audio.play(sound, volume, at.map_or(0.0, |p| (p.x / self.round.rules.size.x - 0.5) * 1.3));
        }
    }

    fn handle(&mut self, event: Event) {
        let is_demo = self.phase == Phase::Menu;
        match event {
            Event::Snapped { player, at } => {
                self.effects.snap(at, self.color(player));
                self.play(Sound::Snap, 1.0, Some(at));
            }
            Event::Scored { player } if !is_demo => self.score.add_point(player),
            Event::Scored { .. } => {}
            Event::Picked { notion, at, .. } => {
                let color = audience_rgb(notion.audience());
                self.effects.ring(at, color, 74.0, 0.45);
                self.effects.burst(at, color, 16, 300.0);
                match (notion, notion.audience()) {
                    // The event for the removed threads has its own sound.
                    (Notion::SeamRipper | Notion::Moths, _) => {}
                    (Notion::LampOut, _) => self.play(Sound::Lamp, 1.0, Some(at)),
                    (_, Audience::Me) => self.play(Sound::PickMe, 0.75, Some(at)),
                    (_, Audience::Rivals) => self.play(Sound::PickRivals, 0.75, Some(at)),
                    (_, Audience::Everyone) => self.play(Sound::PickEveryone, 0.75, Some(at)),
                }
            }
            Event::ButtonFell { at } => self.play(Sound::Fall, 0.5, Some(at)),
            Event::CrossedHem { player, from, to } => {
                let color = self.color(player);
                self.effects.ring(from, color, 46.0, 0.35);
                self.effects.ring(to, color, 46.0, 0.35);
                self.play(Sound::Hem, 0.6, Some(to));
            }
            Event::Ripped(segments) => {
                let active = &self.active;
                self.effects.rip(segments, |owner| DYES[active[owner]].rgb);
                self.play(Sound::Rip, 1.0, None);
            }
            Event::Finished { survivor } if !is_demo => {
                self.survivor = survivor;
                self.until_continue = 0.7;
                self.audio.intensity = 0.5;
                if let Some(winner) = self.score.winner() {
                    self.phase = Phase::MatchOver;
                    self.play(Sound::Victory, 1.0, None);
                    self.celebrate(self.color(winner));
                } else {
                    self.phase = Phase::RoundOver;
                    self.play(Sound::Point, 1.0, None);
                }
            }
            Event::Finished { .. } => {}
        }
        if is_demo {
            self.effects.trauma = 0.0;
        }
    }

    fn celebrate(&mut self, color: Rgb) {
        for i in 0..9 {
            let x = self.round.rules.size.x * (i as f32 + 0.5) / 9.0;
            let y = self.random.between(150.0..=850.0);
            self.effects.burst(Vec2::new(x, y), color, 45, 520.0);
        }
    }

    /// True when a needle can cross the hems. The stitches of the hems then move.
    pub fn has_open_hem(&self) -> bool {
        self.round.needles.iter().any(|n| n.alive && n.has(EffectKind::Wrap))
    }

    pub fn is_dark(&self) -> bool {
        self.phase != Phase::Menu && self.round.lamp_out_remaining > 0.0 && !self.round.finished
    }
}
