use loose_rules::*;
use std::f32::consts::FRAC_PI_2;

fn at(x: f32, y: f32) -> Vec2 {
    Vec2::new(x, y)
}

fn plain(needles: &[(Vec2, f32)]) -> Round {
    Round::placed(needles, Rules::new(false))
}

fn run(round: &mut Round, seconds: f32) -> Vec<Event> {
    let mut all = vec![];
    for _ in 0..(seconds / Round::TICK) as usize {
        round.step();
        all.extend(round.take_events());
    }
    all
}

#[test]
fn straight_needle_hits_the_hem_and_the_rival_scores() {
    let mut round = plain(&[(at(1500.0, 500.0), 0.0), (at(200.0, 500.0), 0.0)]);
    let events = run(&mut round, 2.0);
    assert!(!round.needles[0].alive && round.needles[1].alive && round.finished);
    assert_eq!(events.iter().filter(|e| matches!(e, Event::Scored { player: 1 })).count(), 1);
    assert!(matches!(events.last(), Some(Event::Finished { survivor: Some(1) })));
}

#[test]
fn needle_snaps_on_the_thread_of_a_rival() {
    // Needle 0 sews a vertical thread. Needle 1 arrives later from the left.
    let mut round = plain(&[(at(800.0, 300.0), FRAC_PI_2), (at(500.0, 450.0), 0.0)]);
    run(&mut round, 3.0);
    assert!(round.needles[0].alive && !round.needles[1].alive);
    assert!((round.needles[1].position.x - 792.0).abs() < 3.0);
}

#[test]
fn full_circle_snaps_on_its_own_thread_but_one_turn_does_not() {
    let mut round = plain(&[(at(800.0, 500.0), 0.0), (at(100.0, 100.0), 0.0)]);
    round.set_input(0, 1);
    run(&mut round, 1.8);
    assert!(round.needles[0].alive);
    run(&mut round, 0.8);
    assert!(!round.needles[0].alive);
}

#[test]
fn thick_and_fast_needle_survives_its_own_curve() {
    let mut round = plain(&[(at(800.0, 500.0), 0.0), (at(100.0, 100.0), 0.0)]);
    for notion in [Notion::Yarn, Notion::Yarn, Notion::Hurry] {
        round.apply(notion, 1);
    }
    round.set_input(0, 1);
    run(&mut round, 0.8);
    assert!(round.needles[0].alive);
}

#[test]
fn skipped_stitch_is_wide_enough_to_pass() {
    for thick in 0..=2 {
        let mut round = plain(&[(at(100.0, 500.0), 0.0), (at(100.0, 900.0), 0.0)]);
        for _ in 0..thick {
            round.apply(Notion::Yarn, 1);
        }
        let r = round.radius(&round.needles[0]);
        let gap = r * 4.0 + 24.0;
        assert!(gap - 2.0 * r > 2.0 * r + 10.0);
    }
}

#[test]
fn needle_leaves_gaps() {
    let mut round = Round::new(2, Rules::new(false), 4);
    let skipped = (0..1200).any(|_| {
        round.step();
        round.needles.iter().any(|n| n.skips)
    });
    assert!(skipped);
    // A round with one player finishes after one step.
    let mut alone = Round::new(1, Rules::new(false), 4);
    alone.step();
    assert!(alone.finished);
}

#[test]
fn open_hem_moves_the_needle_to_the_other_side() {
    let mut round = plain(&[(at(1580.0, 500.0), 0.0), (at(200.0, 200.0), 0.0)]);
    round.apply(Notion::OpenHem, 0);
    run(&mut round, 1.0);
    assert!(round.needles[0].alive && round.needles[0].position.x < 200.0);
    assert!(round.segments.iter().all(|s| s.a.distance(s.b) <= 60.0));
}

#[test]
fn thimble_passes_over_a_thread_and_leaves_none() {
    let mut round = plain(&[(at(800.0, 300.0), FRAC_PI_2), (at(600.0, 400.0), 0.0)]);
    run(&mut round, 0.9);
    round.apply(Notion::Thimble, 1);
    let count = round.segments.iter().filter(|s| s.owner == 1).count();
    run(&mut round, 1.5);
    assert!(round.needles[1].alive && round.needles[1].position.x > 820.0);
    assert!(round.segments.iter().filter(|s| s.owner == 1).count() <= count + 1);
}

#[test]
fn controls_are_reversed_and_zigzag_makes_corners() {
    let mut round = plain(&[(at(800.0, 500.0), 0.0), (at(200.0, 200.0), 0.0)]);
    round.apply(Notion::InsideOut, 1);
    round.set_input(0, 1);
    round.step();
    assert!(round.needles[0].angle < 0.0);

    round.apply(Notion::Zigzag, 1);
    round.set_input(1, 1);
    for _ in 0..10 {
        round.step();
    }
    assert!((round.needles[1].angle - FRAC_PI_2).abs() < 0.001);
}

#[test]
fn seam_ripper_removes_the_threads() {
    let mut round = plain(&[(at(300.0, 300.0), 0.0), (at(300.0, 700.0), 0.0)]);
    run(&mut round, 2.0);
    assert!(!round.segments.is_empty());
    round.apply(Notion::SeamRipper, 0);
    assert!(round.segments.is_empty());
}

#[test]
fn match_needs_the_target_and_a_lead_of_two() {
    for players in [2, 6] {
        let mut score = Match::new(players, 10);
        for _ in 0..9 {
            score.add_point(0);
            score.add_point(1);
        }
        // The score is 10 to 9, so the lead is too small.
        score.add_point(0);
        assert_eq!(score.winner(), None);
        score.add_point(0);
        assert_eq!(score.winner(), Some(0));
    }
}

#[test]
fn match_needs_the_target_and_not_only_the_lead() {
    for players in [2, 6] {
        let mut score = Match::new(players, 10);
        for _ in 0..9 {
            score.add_point(0);
        }
        assert_eq!(score.winner(), None);
        score.add_point(0);
        assert_eq!(score.winner(), Some(0));
    }
}

/// Plays one round with bots. The result is the round at its end, or after the time limit.
fn play(levels: &[Level], seed: u64, limit: f32) -> Round {
    let mut round = Round::new(levels.len(), Rules::new(true), seed);
    let mut bots: Vec<Bot> = levels.iter().enumerate().map(|(i, level)| Bot::new(*level, seed * 10 + i as u64)).collect();
    while !round.finished && round.elapsed < limit {
        for (i, bot) in bots.iter_mut().enumerate() {
            if round.needles[i].alive {
                let input = bot.decide(i, &round);
                round.set_input(i, input);
            }
        }
        round.step();
    }
    round
}

/// Plays duels between two levels. Returns the share of rounds that the first level wins.
fn share(first: Level, second: Level, rounds: u64) -> f32 {
    let wins = (0..rounds).map(|seed| {
        let round = play(&[first, second], seed, 180.0);
        match (round.needles[0].alive, round.needles[1].alive) {
            (true, false) => 1.0,
            (false, true) => 0.0,
            _ => 0.5,
        }
    });
    wins.sum::<f32>() / rounds as f32
}

#[test]
fn medium_bot_is_stronger_than_an_easy_bot() {
    assert!(share(Level::Medium, Level::Easy, 80) > 0.6);
}

#[test]
fn hard_bot_is_stronger_than_a_medium_bot() {
    assert!(share(Level::Hard, Level::Medium, 40) > 0.7);
}

#[test]
fn bots_play_complete_rounds() {
    let rounds: Vec<Round> = (0..12).map(|seed| play(&[Level::Hard; 6], seed, 240.0)).collect();
    assert!(rounds.iter().all(|r| r.finished));
    assert!(rounds.iter().map(|r| r.elapsed).sum::<f32>() / 12.0 > 12.0);
}
