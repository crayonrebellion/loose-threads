//! Tests the state of the game without a window.

use loose_audio::{Audio, Track};
use loose_rules::Level;
use loose_threads::session::{Phase, Session};
use loose_threads::settings::{Key, Length, Role, Seat, Settings, Store};
use loose_threads::update::{Release, Step};
use std::fs;
use winit::keyboard::{Key as Meaning, KeyCode, NamedKey};

fn session() -> Session {
    Session::new(Store::default(), Audio::silent())
}

fn press(session: &mut Session, code: KeyCode) {
    session.key_down(Key::new(code, &Meaning::Named(NamedKey::F35)), false);
    session.key_up(code);
}

#[test]
fn settings_stay_the_same_in_the_file() {
    let folder = std::env::temp_dir().join(format!("loose-threads-test-{}", std::process::id()));
    let store = Store { file: Some(folder.join("deep/settings.json")) };
    assert_eq!(store.load(), Settings::default(), "The game starts without a file.");
    let mut session = Session::new(store.clone(), Audio::silent());
    let settings = &mut session.settings;
    (settings.length, settings.bot_level, settings.track) = (Length::Long, Level::Easy, Track::SundayQuilt);
    settings.seats[3].name = Some("Đorđe".into());
    session.advance(0.01);
    assert_eq!(store.load(), session.settings);

    fs::write(store.file.as_ref().unwrap(), "{ \"seats\": 7").unwrap();
    assert_eq!(store.load(), Settings::default(), "A damaged file does not stop the game.");
    // A file from an older version has fewer values.
    fs::write(store.file.as_ref().unwrap(), "{ \"length\": \"Short\" }").unwrap();
    assert_eq!(store.load(), Settings { length: Length::Short, ..Settings::default() });
    fs::remove_dir_all(folder).unwrap();
}

#[test]
fn names_are_clean() {
    assert_eq!(Seat::clean("  Ana\nMarija  Petrović "), Some("Ana Marija".into()));
    assert_eq!(Seat::clean(" \n "), None);
    let mut session = session();
    session.begin_naming(0);
    session.draft = "Madder".into();
    session.finish_naming();
    assert_eq!(session.settings.seats[0].name, None, "The usual name needs no storage.");
    session.begin_naming(0);
    session.draft = "Mia".into();
    press(&mut session, KeyCode::Escape);
    assert_eq!(session.seat_name(0), "Madder");
}

#[test]
fn a_new_version_waits_for_a_free_menu() {
    let mut session = session();
    let ready = Step::Ready(Release { version: "9.8.7".into(), ..Default::default() });
    session.updates.set(ready.clone());
    session.begin_naming(0);
    assert_eq!(session.update(), None, "The message does not stop a player who types.");
    session.finish_naming();
    assert_eq!(session.update(), Some(ready.clone()));
    press(&mut session, KeyCode::Space);
    assert!(session.phase == Phase::Menu && session.update() == Some(ready.clone()), "Only a click starts an update.");
    session.skip_update();
    assert_eq!((session.update(), session.settings.skipped_version.as_deref()), (None, Some("9.8.7")));
    session.start_match();
    session.updates.set(ready);
    assert_eq!(session.update(), None, "The message does not show in a match.");
}

#[test]
fn match_needs_two_players() {
    let mut session = session();
    for seat in &mut session.settings.seats[1..] {
        seat.role = Role::Off;
    }
    press(&mut session, KeyCode::Space);
    assert!(session.phase == Phase::Menu && session.notice.is_some());
    session.set_role(Role::Bot, 5);
    press(&mut session, KeyCode::Enter);
    assert!(session.phase == Phase::Ready && session.player_count() == 2 && session.name(1) == "Linen");
    press(&mut session, KeyCode::Space);
    press(&mut session, KeyCode::KeyP);
    assert_eq!(session.phase, Phase::Paused);
    press(&mut session, KeyCode::Escape);
    assert_eq!(session.phase, Phase::Menu);
}

#[test]
fn two_persons_can_steer_at_the_same_time() {
    let mut session = session();
    session.set_role(Role::Person, 1);
    session.set_role(Role::Off, 2);
    session.start_match();
    press(&mut session, KeyCode::Space);
    let start: Vec<f32> = session.round.needles.iter().map(|n| n.angle).collect();
    session.key_down(Key::new(KeyCode::ArrowLeft, &Meaning::Named(NamedKey::ArrowLeft)), false);
    session.key_down(Key::new(KeyCode::KeyS, &Meaning::Character("s".into())), false);
    for _ in 0..20 {
        session.advance(1.0 / 120.0);
    }
    assert!(session.round.needles[0].angle < start[0] && session.round.needles[1].angle > start[1]);
    session.window_lost_focus();
    let paused = session.round.elapsed;
    session.advance(0.1);
    assert_eq!(session.round.elapsed, paused);
}

#[test]
fn full_match_with_bots_ends() {
    let mut session = session();
    session.settings.length = Length::Short;
    for seat in &mut session.settings.seats {
        seat.role = Role::Bot;
    }
    session.start_match();
    for _ in 0..200_000 {
        match session.phase {
            Phase::Ready | Phase::RoundOver => press(&mut session, KeyCode::Space),
            Phase::MatchOver => break,
            _ => {}
        }
        session.advance(0.02);
    }
    assert_eq!(session.phase, Phase::MatchOver);
    let winner = session.score.winner().expect("The match has a winner.");
    assert!(session.score.scores[winner] >= 10);
}
