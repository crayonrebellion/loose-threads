use loose_audio::{Effect, RATE, Track};

/// A peak above 1 causes distortion, and a very low peak means that the sound is silent.
fn check(name: &str, samples: &[f32]) {
    let peak = samples.iter().fold(0.0f32, |peak, x| peak.max(x.abs()));
    assert!(samples.iter().all(|x| x.is_finite()) && peak > 0.05 && peak <= 1.0, "{name} has the peak {peak}");
}

#[test]
fn sounds_have_a_correct_level() {
    for effect in Effect::ALL {
        check(effect.file_name(), &effect.render());
    }
}

#[test]
fn songs_are_long_and_have_the_same_loudness() {
    // The songs need much time, so the test calculates them at the same time.
    std::thread::scope(|scope| {
        for track in Track::ALL {
            scope.spawn(move || {
                let song = track.render();
                check(track.title(), &song);
                assert!(song.len() as f64 / RATE > 120.0);
                let level = (song.iter().map(|x| x * x).sum::<f32>() / song.len() as f32).sqrt();
                assert!((0.09..0.13).contains(&level), "{} has the level {level}", track.title());
                assert_eq!(Track::from_id(track.id()), Some(track));
            });
        }
    });
}
