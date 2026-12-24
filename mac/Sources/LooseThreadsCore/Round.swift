import simd

public struct Segment: Sendable {
    public var a: Vec
    public var b: Vec
    public var radius: Float
    public var owner: Int
    /// The distance that the owner had travelled at each end.
    public var arcStart: Float
    public var arcEnd: Float
}

public struct Effect: Sendable {
    public var kind: EffectKind
    public var notion: Notion
    public var remaining: Float
}

public struct Button: Sendable {
    public var notion: Notion
    public var position: Vec
    public var age: Float
}

public struct Needle: Sendable {
    public internal(set) var position: Vec
    public internal(set) var angle: Float
    public internal(set) var alive = true
    public internal(set) var effects: [Effect] = []
    public internal(set) var travelled: Float = 0
    /// True while the needle skips a stitch and leaves no thread.
    public internal(set) var skips = false
    /// -1 steers left, 0 goes straight, and 1 steers right.
    public var input = 0

    var previousInput = 0
    var untilToggle: Float
    var open: Segment?

    func count(_ kind: EffectKind) -> Int { effects.reduce(0) { $0 + ($1.kind == kind ? 1 : 0) } }
    public func has(_ kind: EffectKind) -> Bool { effects.contains { $0.kind == kind } }
}

public enum RoundEvent: Sendable {
    case snapped(player: Int, at: Vec)
    case scored(player: Int)
    case picked(player: Int, notion: Notion, at: Vec)
    case buttonFell(at: Vec)
    case crossedHem(player: Int, from: Vec, to: Vec)
    case ripped([Segment])
    case finished(survivor: Int?)
}

/// One round on one piece of cloth. The app calls `step` at a fixed rate.
public final class Round {
    public struct Rules: Sendable {
        public var size = Vec(1600, 1000)
        public var speed: Float = 132
        public var turnRate: Float = 2.75
        public var radius: Float = 4
        public var buttons = true
        public init(buttons: Bool = true) { self.buttons = buttons }
    }

    public static let tick: Float = 1.0 / 120
    public static let buttonRadius: Float = 21
    static let buttonLimit = 12

    public let rules: Rules
    public private(set) var needles: [Needle] = []
    public private(set) var segments: [Segment] = []
    public private(set) var buttons: [Button] = []
    public private(set) var lampOutRemaining: Float = 0
    public private(set) var finished = false
    public private(set) var elapsed: Float = 0

    private var events: [RoundEvent] = []
    private var random: SeededRandom
    private var untilButton: Float = 1.5
    private var grid: [[Int32]]
    private let cell: Float = 40
    private let columns: Int
    private let rows: Int

    public init(players: Int, rules: Rules = Rules(), seed: UInt64 = .random(in: 0 ... .max)) {
        self.rules = rules
        random = SeededRandom(seed: seed)
        columns = Int((rules.size.x / cell).rounded(.up))
        rows = Int((rules.size.y / cell).rounded(.up))
        grid = Array(repeating: [], count: columns * rows)
        for _ in 0 ..< players { needles.append(makeNeedle()) }
    }

    /// Makes a round with needles at fixed positions. The tests use it.
    init(placed: [(Vec, Float)], rules: Rules, seed: UInt64 = 1) {
        self.rules = rules
        random = SeededRandom(seed: seed)
        columns = Int((rules.size.x / cell).rounded(.up))
        rows = Int((rules.size.y / cell).rounded(.up))
        grid = Array(repeating: [], count: columns * rows)
        needles = placed.map { Needle(position: $0.0, angle: $0.1, untilToggle: 100_000) }
    }

    public func setInput(_ value: Int, for player: Int) { needles[player].input = value }

    public func takeEvents() -> [RoundEvent] {
        defer { events.removeAll(keepingCapacity: true) }
        return events
    }

    /// The threads that the needles sew at this moment.
    public var openSegments: [Segment] { needles.compactMap(\.open) }

    // MARK: Values that effects change

    public func speed(of n: Needle) -> Float {
        let factor = powf(1.55, Float(n.count(.fast))) * powf(0.6, Float(n.count(.slow)))
        return rules.speed * min(max(factor, 0.36), 2.4)
    }

    public func radius(of n: Needle) -> Float {
        let factor = powf(2, Float(n.count(.thick))) * powf(0.5, Float(n.count(.thin)))
        return rules.radius * min(max(factor, 0.4), 4)
    }

    /// Fast needles turn at a higher rate, so that their curves stay useful.
    public func turnRate(of n: Needle) -> Float {
        rules.turnRate * powf(speed(of: n) / rules.speed, 0.7)
    }

    // MARK: Simulation

    public func step() {
        guard !finished else { return }
        let dt = Self.tick
        elapsed += dt
        for i in needles.indices where needles[i].alive { move(i, dt) }

        let lost = needles.indices.filter { needles[$0].alive && isSnagged($0) }
        for i in lost {
            closeThread(i)
            needles[i].alive = false
            events.append(.snapped(player: i, at: needles[i].position))
        }
        if !lost.isEmpty {
            for _ in lost {
                for i in needles.indices where needles[i].alive { events.append(.scored(player: i)) }
            }
        }

        if rules.buttons { updateButtons(dt) }
        lampOutRemaining = max(0, lampOutRemaining - dt)

        let living = needles.indices.filter { needles[$0].alive }
        if living.count <= 1 {
            finished = true
            events.append(.finished(survivor: living.first))
        }
    }

    private func move(_ i: Int, _ dt: Float) {
        var n = needles[i]
        for e in n.effects.indices { n.effects[e].remaining -= dt }
        n.effects.removeAll { $0.remaining <= 0 }

        let oldAngle = n.angle
        let turn = n.has(.flipped) ? -n.input : n.input
        if n.has(.zigzag) {
            if n.input != 0 && n.input != n.previousInput { n.angle += Float(turn) * .pi / 2 }
        } else {
            n.angle += Float(turn) * turnRate(of: n) * dt
        }
        n.previousInput = n.input

        let start = n.position
        let distance = speed(of: n) * dt
        n.position += heading(n.angle) * distance
        n.travelled += distance

        let r = radius(of: n)
        n.untilToggle -= distance
        if n.untilToggle <= 0 {
            n.skips.toggle()
            n.untilToggle = n.skips ? r * 4 + 24 : Float.random(in: 170 ... 430, using: &random)
        }

        let sews = !n.skips && !n.has(.thimble)
        if var open = n.open {
            let length = open.arcEnd - open.arcStart
            let turned = n.angle != oldAngle
            if !sews || open.radius != r || length >= 24 || (length >= 5 && turned) || abs(n.angle - oldAngle) > 0.5 {
                store(open)
                n.open = nil
            } else {
                open.b = n.position
                open.arcEnd = n.travelled
                n.open = open
            }
        }
        if sews && n.open == nil {
            n.open = Segment(a: start, b: n.position, radius: r, owner: i,
                             arcStart: n.travelled - distance, arcEnd: n.travelled)
        }

        let size = rules.size
        if n.has(.wrap) {
            var p = n.position
            if p.x < 0 { p.x += size.x } else if p.x > size.x { p.x -= size.x }
            if p.y < 0 { p.y += size.y } else if p.y > size.y { p.y -= size.y }
            if p != n.position {
                if let open = n.open { store(open) }
                n.open = nil
                events.append(.crossedHem(player: i, from: n.position, to: p))
                n.position = p
            }
        }
        needles[i] = n
    }

    private func closeThread(_ i: Int) {
        if let open = needles[i].open { store(open) }
        needles[i].open = nil
    }

    private func isSnagged(_ i: Int) -> Bool {
        let n = needles[i]
        return isBlocked(n.position, radius: radius(of: n), player: i, travelled: n.travelled)
    }

    /// Tells if a needle at this position would hit a hem or a thread.
    public func isBlocked(_ p: Vec, radius r: Float, player: Int, travelled: Float) -> Bool {
        let n = needles[player]
        let size = rules.size
        if !n.has(.wrap), p.x < r || p.y < r || p.x > size.x - r || p.y > size.y - r { return true }
        if n.has(.thimble) { return false }

        // A needle always touches the thread directly behind it, so the test ignores that part.
        func touches(_ s: Segment) -> Bool {
            if s.owner == player && s.arcEnd > travelled - 3 * (r + s.radius) { return false }
            return distance(p, toSegment: s.a, s.b) < r + s.radius
        }
        for j in needles.indices {
            if let open = needles[j].open, touches(open) { return true }
        }
        var hit = false
        forEachCell(from: p - r, to: p + r) { index in
            if hit { return }
            for s in grid[index] where touches(segments[Int(s)]) { hit = true; return }
        }
        return hit
    }

    // MARK: Buttons

    private func updateButtons(_ dt: Float) {
        for b in buttons.indices { buttons[b].age += dt }
        untilButton -= dt
        if untilButton <= 0 {
            dropButton()
            untilButton = Float.random(in: 1.4 ... 3.6, using: &random)
        }
        for i in needles.indices where needles[i].alive {
            let reach = Self.buttonRadius + radius(of: needles[i])
            while let b = buttons.firstIndex(where: { simd_distance($0.position, needles[i].position) < reach }) {
                let button = buttons.remove(at: b)
                events.append(.picked(player: i, notion: button.notion, at: button.position))
                apply(button.notion, by: i)
            }
        }
    }

    private func dropButton() {
        guard buttons.count < Self.buttonLimit else { return }
        for _ in 0 ..< 20 {
            let p = randomPosition(margin: 60)
            let nearNeedle = needles.contains { $0.alive && simd_distance($0.position, p) < 110 }
            let nearButton = buttons.contains { simd_distance($0.position, p) < 70 }
            if nearNeedle || nearButton { continue }
            buttons.append(Button(notion: Notion.allCases.randomElement(using: &random)!, position: p, age: 0))
            events.append(.buttonFell(at: p))
            return
        }
    }

    func apply(_ notion: Notion, by player: Int) {
        if let kind = notion.effect {
            for i in needles.indices where needles[i].alive {
                let affected: Bool
                switch notion.audience {
                case .me: affected = i == player
                case .rivals: affected = i != player
                case .everyone: affected = true
                }
                if affected {
                    needles[i].effects.append(Effect(kind: kind, notion: notion, remaining: notion.duration))
                }
            }
            return
        }
        switch notion {
        case .seamRipper: removeThreads { _ in true }
        case .buttonJar: for _ in 0 ..< 4 { dropButton() }
        case .lampOut: lampOutRemaining = notion.duration
        case .moths:
            let holes = (0 ..< 6).map { _ in (randomPosition(margin: 80), Float.random(in: 70 ... 130, using: &random)) }
            removeThreads { s in holes.contains { simd_distance((s.a + s.b) / 2, $0.0) < $0.1 } }
        default: break
        }
    }

    private func removeThreads(where eaten: (Segment) -> Bool) {
        for i in needles.indices { closeThread(i) }
        let removed = segments.filter(eaten)
        let kept = segments.filter { !eaten($0) }
        segments.removeAll(keepingCapacity: true)
        for c in grid.indices { grid[c].removeAll(keepingCapacity: true) }
        for s in kept { store(s) }
        events.append(.ripped(removed))
    }

    // MARK: Helpers

    private func store(_ s: Segment) {
        let index = Int32(segments.count)
        segments.append(s)
        forEachCell(from: simd_min(s.a, s.b) - s.radius, to: simd_max(s.a, s.b) + s.radius) { grid[$0].append(index) }
    }

    private func forEachCell(from low: Vec, to high: Vec, _ body: (Int) -> Void) {
        let x0 = max(0, Int(low.x / cell)), x1 = min(columns - 1, Int(high.x / cell))
        let y0 = max(0, Int(low.y / cell)), y1 = min(rows - 1, Int(high.y / cell))
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0 ... y1 { for x in x0 ... x1 { body(y * columns + x) } }
    }

    private func randomPosition(margin: Float) -> Vec {
        Vec(Float.random(in: margin ... rules.size.x - margin, using: &random),
            Float.random(in: margin ... rules.size.y - margin, using: &random))
    }

    private func makeNeedle() -> Needle {
        var p = randomPosition(margin: 170)
        for _ in 0 ..< 60 where needles.contains(where: { simd_distance($0.position, p) < 260 }) {
            p = randomPosition(margin: 170)
        }
        let inward = rules.size / 2 - p
        let angle = atan2(inward.y, inward.x) + Float.random(in: -1.1 ... 1.1, using: &random)
        return Needle(position: p, angle: angle, untilToggle: Float.random(in: 170 ... 430, using: &random))
    }
}
