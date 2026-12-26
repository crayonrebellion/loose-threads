//! Tests the exit of the game in a real window. The program starts a match, and then it closes the window or quits.
//!
//! Usage: `cargo run --release -p loose-threads --example exit -- close` or `-- quit`, with the option `--full-screen`.

use loose_audio::Audio;
use loose_threads::session::{Phase, Session};
use loose_threads::settings::{Key, Role, Store};
use loose_threads::window::App;
use std::time::Instant;
use winit::keyboard::{Key as Meaning, KeyCode, NamedKey};

#[cfg(target_os = "macos")]
fn leave(closes: bool) {
    use objc2::runtime::AnyObject;
    use objc2::{MainThreadMarker, msg_send, sel};
    use objc2_app_kit::NSApplication;
    if !closes {
        return loose_threads::mac::quit();
    }
    let app = NSApplication::sharedApplication(MainThreadMarker::new().expect("The window has the main thread."));
    for window in app.windows() {
        let _: () = unsafe { msg_send![&*window, performSelector: sel!(performClose:), withObject: None::<&AnyObject>, afterDelay: 0.0f64] };
    }
}

#[cfg(not(target_os = "macos"))]
fn leave(_: bool) {
    println!("This test needs macOS.");
    std::process::exit(0);
}

fn main() {
    let has = |word: &str| std::env::args().any(|a| a == word);
    let (closes, is_full) = (has("close"), has("--full-screen"));
    let mut session = Session::new(Store::default(), Audio::new());
    for seat in &mut session.settings.seats {
        seat.role = Role::Bot;
    }
    let mut app = App::new(session);
    app.starts_full_screen = is_full;
    let (start, mut last, mut step, mut times) = (Instant::now(), Instant::now(), 0, vec![]);
    app.hook = Some(Box::new(move |session, window| {
        let time = start.elapsed().as_secs_f32();
        if step == 1 {
            times.push(last.elapsed().as_secs_f32() * 1000.0);
        }
        last = Instant::now();
        if step == 0 && time > 2.5 {
            for _ in 0..2 {
                session.key_down(Key::new(KeyCode::Space, &Meaning::Named(NamedKey::Space)), false);
            }
            step = 1;
        } else if step == 1 && time > 4.5 {
            times.sort_by(f32::total_cmp);
            let (count, size) = (times.len(), window.inner_size());
            println!("match runs: {}, full screen: {}, {} x {}", session.phase != Phase::Menu, window.fullscreen().is_some(), size.width, size.height);
            println!("{:.0} pictures each second, longest time {:.1} ms", count as f32 / 2.0, times[count - 1]);
            leave(closes);
            step = 2;
        }
    }));
    let result = app.run();
    println!("the event loop ended: {result:?}");
}
