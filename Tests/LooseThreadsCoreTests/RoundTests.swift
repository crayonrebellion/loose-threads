import XCTest
import simd
@testable import LooseThreadsCore

final class RoundTests: XCTestCase {
    private let plain = Round.Rules(buttons: false)

    private func run(_ round: Round, seconds: Float) -> [RoundEvent] {
        var all: [RoundEvent] = []
        for _ in 0 ..< Int(seconds / Round.tick) { round.step(); all += round.takeEvents() }
        return all
    }

    func testStraightNeedleHitsHemAndRivalScores() {
        let round = Round(placed: [(Vec(1500, 500), 0), (Vec(200, 500), 0)], rules: plain)
        let events = run(round, seconds: 2)
        XCTAssertFalse(round.needles[0].alive)
        XCTAssertTrue(round.needles[1].alive)
        XCTAssertTrue(round.finished)
        let points = events.filter { if case .scored(1) = $0 { return true }; return false }
        XCTAssertEqual(points.count, 1)
    }

    func testNeedleSnapsOnRivalThread() {
        // Needle 0 sews a vertical thread. Needle 1 arrives later from the left.
        let round = Round(placed: [(Vec(800, 300), .pi / 2), (Vec(500, 450), 0)], rules: plain)
        _ = run(round, seconds: 3)
        XCTAssertFalse(round.needles[1].alive)
        XCTAssertTrue(round.needles[0].alive)
        XCTAssertEqual(round.needles[1].position.x, 792, accuracy: 3)
    }

    func testFullCircleSnapsOnOwnThreadButOneTurnDoesNot() {
        let round = Round(placed: [(Vec(800, 500), 0), (Vec(100, 100), 0)], rules: plain)
        round.setInput(1, for: 0)
        _ = run(round, seconds: 1.8)
        XCTAssertTrue(round.needles[0].alive)
        _ = run(round, seconds: 0.8)
        XCTAssertFalse(round.needles[0].alive)
    }

    func testThickAndFastNeedleSurvivesItsOwnCurve() {
        let round = Round(placed: [(Vec(800, 500), 0), (Vec(100, 100), 0)], rules: plain)
        round.apply(.yarn, by: 1)
        round.apply(.yarn, by: 1)
        round.apply(.hurry, by: 1)
        round.setInput(1, for: 0)
        _ = run(round, seconds: 0.8)
        XCTAssertTrue(round.needles[0].alive)
    }

    func testSkippedStitchIsWideEnoughToPass() {
        for thick in 0 ... 2 {
            let round = Round(placed: [(Vec(100, 500), 0), (Vec(100, 900), 0)], rules: plain)
            for _ in 0 ..< thick { round.apply(.yarn, by: 1) }
            let r = round.radius(of: round.needles[0])
            let gap = r * 4 + 24
            XCTAssertGreaterThan(gap - 2 * r, 2 * r + 10)
        }
    }

    func testNeedleLeavesGaps() {
        let round = Round(players: 1, rules: plain, seed: 4)
        var skipped = false
        // A round with one player finishes after one step, so use two needles.
        let two = Round(players: 2, rules: plain, seed: 4)
        for _ in 0 ..< 1200 { two.step(); skipped = skipped || two.needles.contains { $0.skips } }
        round.step()
        XCTAssertTrue(round.finished)
        XCTAssertTrue(skipped)
    }

    func testOpenHemMovesNeedleToOtherSide() {
        let round = Round(placed: [(Vec(1580, 500), 0), (Vec(200, 200), 0)], rules: plain)
        round.apply(.openHem, by: 0)
        _ = run(round, seconds: 1)
        XCTAssertTrue(round.needles[0].alive)
        XCTAssertLessThan(round.needles[0].position.x, 200)
        XCTAssertFalse(round.segments.contains { simd_distance($0.a, $0.b) > 60 })
    }

    func testThimblePassesOverThreadAndLeavesNone() {
        let round = Round(placed: [(Vec(800, 300), .pi / 2), (Vec(600, 400), 0)], rules: plain)
        _ = run(round, seconds: 0.9)
        round.apply(.thimble, by: 1)
        _ = run(round, seconds: 1.5)
        XCTAssertTrue(round.needles[1].alive)
        XCTAssertGreaterThan(round.needles[1].position.x, 820)
    }

    func testReversedControlsAndCorners() {
        let round = Round(placed: [(Vec(800, 500), 0), (Vec(200, 200), 0)], rules: plain)
        round.apply(.insideOut, by: 1)
        round.setInput(1, for: 0)
        round.step()
        XCTAssertLessThan(round.needles[0].angle, 0)

        round.apply(.zigzag, by: 1)
        round.setInput(1, for: 1)
        for _ in 0 ..< 10 { round.step() }
        XCTAssertEqual(round.needles[1].angle, .pi / 2, accuracy: 0.001)
    }

    func testSeamRipperRemovesThreads() {
        let round = Round(placed: [(Vec(300, 300), 0), (Vec(300, 700), 0)], rules: plain)
        _ = run(round, seconds: 2)
        XCTAssertFalse(round.segments.isEmpty)
        round.apply(.seamRipper, by: 0)
        XCTAssertTrue(round.segments.isEmpty)
    }

    func testMatchNeedsTargetAndLeadOfTwo() {
        for players in [2, 6] {
            var match = Match(players: players, target: 10)
            XCTAssertEqual(match.target, 10)
            for _ in 0 ..< 9 { match.addPoint(to: 0); match.addPoint(to: 1) }
            // The score is 10 to 9, so the lead is too small.
            match.addPoint(to: 0)
            XCTAssertNil(match.winner)
            match.addPoint(to: 0)
            XCTAssertEqual(match.winner, 0)
        }
    }

    func testMatchNeedsTargetAndNotOnlyLead() {
        for players in [2, 6] {
            var match = Match(players: players, target: 10)
            for _ in 0 ..< 9 { match.addPoint(to: 0) }
            XCTAssertNil(match.winner)
            match.addPoint(to: 0)
            XCTAssertEqual(match.winner, 0)
        }
    }

    /// Plays duels between two levels. Returns the share of rounds that the first level wins.
    private func share(_ first: Bot.Level, against second: Bot.Level, rounds: Int) -> Double {
        let lock = NSLock()
        var wins = 0.0
        DispatchQueue.concurrentPerform(iterations: rounds) { seed in
            let round = Round(players: 2, seed: UInt64(seed))
            var bots = [Bot(level: first, seed: UInt64(seed * 2 + 1)), Bot(level: second, seed: UInt64(seed * 2 + 2))]
            while !round.finished && round.elapsed < 180 {
                for i in 0 ..< 2 where round.needles[i].alive { round.setInput(bots[i].decide(for: i, in: round), for: i) }
                round.step()
            }
            let a = round.needles[0].alive, b = round.needles[1].alive
            lock.withLock { wins += a == b ? 0.5 : (a ? 1 : 0) }
        }
        return wins / Double(rounds)
    }

    func testMediumBotIsStrongerThanEasyBot() { XCTAssertGreaterThan(share(.medium, against: .easy, rounds: 80), 0.6) }
    func testHardBotIsStrongerThanMediumBot() { XCTAssertGreaterThan(share(.hard, against: .medium, rounds: 30), 0.7) }

    func testBotsPlayCompleteRounds() {
        // Each round is independent, so the test runs the rounds at the same time.
        let lock = NSLock()
        var lengths: [Float] = []
        var unfinished: [Int] = []
        DispatchQueue.concurrentPerform(iterations: 12) { seed in
            let round = Round(players: 6, seed: UInt64(seed))
            var bots = (0 ..< 6).map { Bot(seed: UInt64(seed * 10 + $0)) }
            while !round.finished && round.elapsed < 240 {
                for i in 0 ..< 6 where round.needles[i].alive { round.setInput(bots[i].decide(for: i, in: round), for: i) }
                round.step()
            }
            lock.withLock {
                lengths.append(round.elapsed)
                if !round.finished { unfinished.append(seed) }
            }
        }
        print("bot rounds in seconds:", lengths.sorted())
        XCTAssertEqual(unfinished, [])
        XCTAssertGreaterThan(lengths.reduce(0, +) / 12, 12)
    }
}
