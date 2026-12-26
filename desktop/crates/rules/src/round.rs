use crate::{Audience, EffectKind, Notion, Random, Vec2, distance_to_segment, heading};
use std::f32::consts::PI;

/// A straight part of a thread.
#[derive(Clone, Copy, Debug)]
pub struct Segment {
    pub a: Vec2,
    pub b: Vec2,
    pub radius: f32,
    pub owner: usize,
    /// The distance that the owner had travelled at each end.
    pub arc_start: f32,
    pub arc_end: f32,
}

#[derive(Clone, Copy, Debug)]
pub struct Effect {
    pub kind: EffectKind,
    pub notion: Notion,
    pub remaining: f32,
}

#[derive(Clone, Copy, Debug)]
pub struct Button {
    pub notion: Notion,
    pub position: Vec2,
    pub age: f32,
}

#[derive(Clone, Debug)]
pub struct Needle {
    pub position: Vec2,
    pub angle: f32,
    pub alive: bool,
    pub effects: Vec<Effect>,
    pub travelled: f32,
    /// True while the needle skips a stitch and leaves no thread.
    pub skips: bool,
    /// -1 steers left, 0 goes straight, and 1 steers right.
    pub input: i32,
    previous_input: i32,
    until_toggle: f32,
    open: Option<Segment>,
}

impl Needle {
    fn new(position: Vec2, angle: f32, until_toggle: f32) -> Self {
        Self { position, angle, alive: true, effects: vec![], travelled: 0.0, skips: false, input: 0, previous_input: 0, until_toggle, open: None }
    }

    fn count(&self, kind: EffectKind) -> f32 {
        self.effects.iter().filter(|e| e.kind == kind).count() as f32
    }

    pub fn has(&self, kind: EffectKind) -> bool {
        self.effects.iter().any(|e| e.kind == kind)
    }
}

#[derive(Clone, Debug)]
pub enum Event {
    Snapped { player: usize, at: Vec2 },
    Scored { player: usize },
    Picked { player: usize, notion: Notion, at: Vec2 },
    ButtonFell { at: Vec2 },
    CrossedHem { player: usize, from: Vec2, to: Vec2 },
    Ripped(Vec<Segment>),
    Finished { survivor: Option<usize> },
}

#[derive(Clone, Copy, Debug)]
pub struct Rules {
    pub size: Vec2,
    pub speed: f32,
    pub turn_rate: f32,
    pub radius: f32,
    pub buttons: bool,
}

impl Rules {
    pub fn new(buttons: bool) -> Self {
        Self { size: Vec2::new(1600.0, 1000.0), speed: 132.0, turn_rate: 2.75, radius: 4.0, buttons }
    }
}

/// The side of one square in the collision grid.
const CELL: f32 = 40.0;
const BUTTON_LIMIT: usize = 12;

/// One round on one piece of cloth. The app calls [`Round::step`] at a fixed rate.
#[derive(Clone, Debug)]
pub struct Round {
    pub rules: Rules,
    pub needles: Vec<Needle>,
    pub segments: Vec<Segment>,
    pub buttons: Vec<Button>,
    pub lamp_out_remaining: f32,
    pub finished: bool,
    pub elapsed: f32,
    events: Vec<Event>,
    random: Random,
    until_button: f32,
    /// The numbers of the segments in each square of the cloth.
    grid: Vec<Vec<u32>>,
    columns: i32,
    rows: i32,
}

impl Round {
    pub const TICK: f32 = 1.0 / 120.0;
    pub const BUTTON_RADIUS: f32 = 21.0;

    pub fn new(players: usize, rules: Rules, seed: u64) -> Self {
        let mut round = Self::empty(rules, seed);
        for _ in 0..players {
            let needle = round.make_needle();
            round.needles.push(needle);
        }
        round
    }

    /// Makes a round with needles at fixed positions and angles. These needles skip no stitches. The tests use it.
    pub fn placed(needles: &[(Vec2, f32)], rules: Rules) -> Self {
        let mut round = Self::empty(rules, 1);
        round.needles = needles.iter().map(|(position, angle)| Needle::new(*position, *angle, 100_000.0)).collect();
        round
    }

    fn empty(rules: Rules, seed: u64) -> Self {
        let (columns, rows) = ((rules.size.x / CELL).ceil() as i32, (rules.size.y / CELL).ceil() as i32);
        Self {
            rules,
            needles: vec![],
            segments: vec![],
            buttons: vec![],
            lamp_out_remaining: 0.0,
            finished: false,
            elapsed: 0.0,
            events: vec![],
            random: Random::new(seed),
            until_button: 1.5,
            grid: vec![vec![]; (columns * rows) as usize],
            columns,
            rows,
        }
    }

    pub fn set_input(&mut self, player: usize, value: i32) {
        self.needles[player].input = value;
    }

    pub fn take_events(&mut self) -> Vec<Event> {
        std::mem::take(&mut self.events)
    }

    /// The threads that the needles sew at this moment.
    pub fn open_segments(&self) -> impl Iterator<Item = &Segment> {
        self.needles.iter().filter_map(|n| n.open.as_ref())
    }

    // Values that effects change

    pub fn speed(&self, n: &Needle) -> f32 {
        let factor = 1.55f32.powf(n.count(EffectKind::Fast)) * 0.6f32.powf(n.count(EffectKind::Slow));
        self.rules.speed * factor.clamp(0.36, 2.4)
    }

    pub fn radius(&self, n: &Needle) -> f32 {
        let factor = 2f32.powf(n.count(EffectKind::Thick)) * 0.5f32.powf(n.count(EffectKind::Thin));
        self.rules.radius * factor.clamp(0.4, 4.0)
    }

    /// Fast needles turn at a higher rate, so that their curves stay useful.
    pub fn turn_rate(&self, n: &Needle) -> f32 {
        self.rules.turn_rate * (self.speed(n) / self.rules.speed).powf(0.7)
    }

    // Simulation

    pub fn step(&mut self) {
        if self.finished {
            return;
        }
        let dt = Self::TICK;
        self.elapsed += dt;
        for i in 0..self.needles.len() {
            if self.needles[i].alive {
                self.move_needle(i, dt);
            }
        }

        let lost: Vec<usize> = (0..self.needles.len()).filter(|i| self.needles[*i].alive && self.is_snagged(*i)).collect();
        for i in &lost {
            self.close_thread(*i);
            self.needles[*i].alive = false;
            self.events.push(Event::Snapped { player: *i, at: self.needles[*i].position });
        }
        for _ in &lost {
            let living = self.needles.iter().enumerate().filter(|(_, n)| n.alive);
            self.events.extend(living.map(|(player, _)| Event::Scored { player }));
        }

        if self.rules.buttons {
            self.update_buttons(dt);
        }
        self.lamp_out_remaining = (self.lamp_out_remaining - dt).max(0.0);

        let mut living = (0..self.needles.len()).filter(|i| self.needles[*i].alive);
        let survivor = living.next();
        if living.next().is_none() {
            self.finished = true;
            self.events.push(Event::Finished { survivor });
        }
    }

    fn move_needle(&mut self, i: usize, dt: f32) {
        let mut n = self.needles[i].clone();
        for effect in &mut n.effects {
            effect.remaining -= dt;
        }
        n.effects.retain(|e| e.remaining > 0.0);

        let old_angle = n.angle;
        let turn = if n.has(EffectKind::Flipped) { -n.input } else { n.input } as f32;
        if n.has(EffectKind::Zigzag) {
            if n.input != 0 && n.input != n.previous_input {
                n.angle += turn * PI / 2.0;
            }
        } else {
            n.angle += turn * self.turn_rate(&n) * dt;
        }
        n.previous_input = n.input;

        let start = n.position;
        let distance = self.speed(&n) * dt;
        n.position += heading(n.angle) * distance;
        n.travelled += distance;

        let r = self.radius(&n);
        n.until_toggle -= distance;
        if n.until_toggle <= 0.0 {
            n.skips = !n.skips;
            n.until_toggle = if n.skips { r * 4.0 + 24.0 } else { self.random.between(170.0..=430.0) };
        }

        let sews = !n.skips && !n.has(EffectKind::Thimble);
        if let Some(open) = &mut n.open {
            let length = open.arc_end - open.arc_start;
            let turned = n.angle != old_angle;
            if !sews || open.radius != r || length >= 24.0 || (length >= 5.0 && turned) || (n.angle - old_angle).abs() > 0.5 {
                self.store(*open);
                n.open = None;
            } else {
                open.b = n.position;
                open.arc_end = n.travelled;
            }
        }
        if sews && n.open.is_none() {
            n.open = Some(Segment { a: start, b: n.position, radius: r, owner: i, arc_start: n.travelled - distance, arc_end: n.travelled });
        }

        if n.has(EffectKind::Wrap) {
            let p = self.wrapped(n.position);
            if p != n.position {
                if let Some(open) = n.open.take() {
                    self.store(open);
                }
                self.events.push(Event::CrossedHem { player: i, from: n.position, to: p });
                n.position = p;
            }
        }
        self.needles[i] = n;
    }

    /// Moves a position outside the cloth to the opposite side.
    pub(crate) fn wrapped(&self, mut p: Vec2) -> Vec2 {
        let size = self.rules.size;
        if p.x < 0.0 {
            p.x += size.x;
        } else if p.x > size.x {
            p.x -= size.x;
        }
        if p.y < 0.0 {
            p.y += size.y;
        } else if p.y > size.y {
            p.y -= size.y;
        }
        p
    }

    fn close_thread(&mut self, i: usize) {
        if let Some(open) = self.needles[i].open.take() {
            self.store(open);
        }
    }

    fn is_snagged(&self, i: usize) -> bool {
        let n = &self.needles[i];
        self.is_blocked(n.position, self.radius(n), i, n.travelled)
    }

    /// Tells if a needle at this position would hit a hem or a thread.
    pub fn is_blocked(&self, p: Vec2, r: f32, player: usize, travelled: f32) -> bool {
        let (n, size) = (&self.needles[player], self.rules.size);
        if !n.has(EffectKind::Wrap) && (p.x < r || p.y < r || p.x > size.x - r || p.y > size.y - r) {
            return true;
        }
        if n.has(EffectKind::Thimble) {
            return false;
        }
        // A needle always touches the thread directly behind it, so the test ignores that part.
        let touches = |s: &Segment| {
            let is_own_end = s.owner == player && s.arc_end > travelled - 3.0 * (r + s.radius);
            !is_own_end && distance_to_segment(p, s.a, s.b) < r + s.radius
        };
        self.open_segments().any(touches) || self.cells(p - r, p + r).any(|cell| self.grid[cell].iter().any(|s| touches(&self.segments[*s as usize])))
    }

    // Buttons

    fn update_buttons(&mut self, dt: f32) {
        for button in &mut self.buttons {
            button.age += dt;
        }
        self.until_button -= dt;
        if self.until_button <= 0.0 {
            self.drop_button();
            self.until_button = self.random.between(1.4..=3.6);
        }
        for i in 0..self.needles.len() {
            if !self.needles[i].alive {
                continue;
            }
            let reach = Self::BUTTON_RADIUS + self.radius(&self.needles[i]);
            while let Some(found) = self.buttons.iter().position(|b| b.position.distance(self.needles[i].position) < reach) {
                let button = self.buttons.remove(found);
                self.events.push(Event::Picked { player: i, notion: button.notion, at: button.position });
                self.apply(button.notion, i);
            }
        }
    }

    fn drop_button(&mut self) {
        if self.buttons.len() >= BUTTON_LIMIT {
            return;
        }
        for _ in 0..20 {
            let position = self.random_position(60.0);
            let near_needle = self.needles.iter().any(|n| n.alive && n.position.distance(position) < 110.0);
            let near_button = self.buttons.iter().any(|b| b.position.distance(position) < 70.0);
            if near_needle || near_button {
                continue;
            }
            let notion = Notion::ALL[self.random.below(Notion::ALL.len() as u64) as usize];
            self.buttons.push(Button { notion, position, age: 0.0 });
            self.events.push(Event::ButtonFell { at: position });
            return;
        }
    }

    /// Starts the effect of a button that this player collected.
    pub fn apply(&mut self, notion: Notion, player: usize) {
        if let Some(kind) = notion.effect() {
            for (i, needle) in self.needles.iter_mut().enumerate().filter(|(_, n)| n.alive) {
                let affected = match notion.audience() {
                    Audience::Me => i == player,
                    Audience::Rivals => i != player,
                    Audience::Everyone => true,
                };
                if affected {
                    needle.effects.push(Effect { kind, notion, remaining: notion.duration() });
                }
            }
            return;
        }
        match notion {
            Notion::SeamRipper => self.remove_threads(|_| true),
            Notion::ButtonJar => (0..4).for_each(|_| self.drop_button()),
            Notion::LampOut => self.lamp_out_remaining = notion.duration(),
            Notion::Moths => {
                let holes: Vec<(Vec2, f32)> = (0..6).map(|_| (self.random_position(80.0), self.random.between(70.0..=130.0))).collect();
                self.remove_threads(|s| holes.iter().any(|(center, radius)| ((s.a + s.b) / 2.0).distance(*center) < *radius));
            }
            _ => {}
        }
    }

    fn remove_threads(&mut self, is_eaten: impl Fn(&Segment) -> bool) {
        for i in 0..self.needles.len() {
            self.close_thread(i);
        }
        let (removed, kept): (Vec<_>, Vec<_>) = std::mem::take(&mut self.segments).into_iter().partition(is_eaten);
        self.grid.iter_mut().for_each(Vec::clear);
        for segment in kept {
            self.store(segment);
        }
        self.events.push(Event::Ripped(removed));
    }

    // Helpers

    fn store(&mut self, s: Segment) {
        let number = self.segments.len() as u32;
        for cell in self.cells(s.a.min(s.b) - s.radius, s.a.max(s.b) + s.radius) {
            self.grid[cell].push(number);
        }
        self.segments.push(s);
    }

    /// The squares of the grid between two corners.
    fn cells(&self, low: Vec2, high: Vec2) -> impl Iterator<Item = usize> + use<> {
        let (x0, x1) = (((low.x / CELL) as i32).max(0), ((high.x / CELL) as i32).min(self.columns - 1));
        let (y0, y1) = (((low.y / CELL) as i32).max(0), ((high.y / CELL) as i32).min(self.rows - 1));
        let columns = self.columns;
        (y0..=y1).flat_map(move |y| (x0..=x1).map(move |x| (y * columns + x) as usize))
    }

    fn random_position(&mut self, margin: f32) -> Vec2 {
        let size = self.rules.size;
        let x = self.random.between(margin..=size.x - margin);
        Vec2::new(x, self.random.between(margin..=size.y - margin))
    }

    fn make_needle(&mut self) -> Needle {
        let mut position = self.random_position(170.0);
        for _ in 0..60 {
            if self.needles.iter().any(|n| n.position.distance(position) < 260.0) {
                position = self.random_position(170.0);
            }
        }
        let inward = self.rules.size / 2.0 - position;
        let angle = inward.y.atan2(inward.x) + self.random.between(-1.1..=1.1);
        Needle::new(position, angle, self.random.between(170.0..=430.0))
    }
}
