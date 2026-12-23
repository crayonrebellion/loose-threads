import simd

/// A computer player. It compares a few possible curves and follows the safest one.
public struct Bot {
    private var random: SeededRandom
    private var ticks = 0
    private var output = 0

    public init(seed: UInt64) {
        random = SeededRandom(seed: seed)
        ticks = Int(seed % 6)
    }

    private struct Plan { var turn: Int; var seconds: Float }
    private static let curves: [Plan] = [
        Plan(turn: 0, seconds: 0),
        Plan(turn: -1, seconds: 0.18), Plan(turn: 1, seconds: 0.18),
        Plan(turn: -1, seconds: 0.5), Plan(turn: 1, seconds: 0.5),
        Plan(turn: -1, seconds: 9), Plan(turn: 1, seconds: 9),
    ]
    private static let corners = [Plan(turn: 0, seconds: 0), Plan(turn: -1, seconds: 0), Plan(turn: 1, seconds: 0)]

    public mutating func decide(for player: Int, in round: Round) -> Int {
        ticks += 1
        guard ticks % 6 == 0 else { return output }
        let n = round.needles[player]
        let zigzag = n.has(.zigzag)
        // The needle turns a corner on each key press, so the bot must release the key first.
        if zigzag && output != 0 { output = 0; return 0 }

        let goal = round.buttons
            .map { ($0.position, simd_distance($0.position, n.position)) }
            .filter { $0.1 < 420 }
            .min { $0.1 < $1.1 }?.0

        var best = 0
        var bestScore = -Float.infinity
        for plan in zigzag ? Self.corners : Self.curves {
            var score = rate(plan, n, player, round, zigzag: zigzag, goal: goal)
            score += Float.random(in: 0 ... 14, using: &random)
            if plan.turn == output { score += 6 }
            if score > bestScore { bestScore = score; best = plan.turn }
        }
        // Reversed controls confuse a bot some of the time, as they confuse a person.
        if n.has(.flipped), Float.random(in: 0 ... 1, using: &random) > 0.12 { best = -best }
        output = best
        return output
    }

    private func rate(_ plan: Plan, _ n: Needle, _ player: Int, _ round: Round, zigzag: Bool, goal: Vec?) -> Float {
        let stride: Float = 6
        let reach: Float = 330
        let dt = stride / round.speed(of: n)
        let rate = round.turnRate(of: n)
        let r = round.radius(of: n)
        let size = round.rules.size
        var p = n.position
        var angle = n.angle
        if zigzag { angle += Float(plan.turn) * .pi / 2 }
        var travelled: Float = 0
        var time: Float = 0
        var tight: Float = 0
        var nearestGoal = Float.infinity
        while travelled < reach {
            if !zigzag && time < plan.seconds { angle += Float(plan.turn) * rate * dt }
            p += heading(angle) * stride
            if n.has(.wrap) {
                if p.x < 0 { p.x += size.x } else if p.x > size.x { p.x -= size.x }
                if p.y < 0 { p.y += size.y } else if p.y > size.y { p.y -= size.y }
            }
            travelled += stride
            time += dt
            if round.isBlocked(p, radius: r, player: player, travelled: n.travelled + travelled) { break }
            if round.isBlocked(p, radius: r + 9, player: player, travelled: n.travelled + travelled) { tight += 1 }
            for (i, rival) in round.needles.enumerated() where i != player && rival.alive {
                let ahead = rival.position + heading(rival.angle) * min(travelled, 120)
                if simd_distance(ahead, p) < 26 { tight += 3 }
            }
            if let goal { nearestGoal = min(nearestGoal, simd_distance(goal, p)) }
        }
        var score = travelled - tight * 5
        if goal != nil && travelled >= reach { score += max(0, 120 - nearestGoal * 0.4) }
        return score
    }
}
