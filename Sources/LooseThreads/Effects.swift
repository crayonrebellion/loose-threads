import LooseThreadsCore
import simd

/// One instance in the sprite buffer. The layout must match `Sprite` in the shader.
struct Sprite {
    var a: Vec
    var b: Vec
    var color: SIMD4<Float>
    var radius: Float
    var kind: Float
    var p0: Float = 0
    var p1: Float = 0

    enum Kind { static let thread: Float = 0, solid: Float = 1, button: Float = 2, needle: Float = 3, ring: Float = 5, tear: Float = 6, glow: Float = 7 }
}

/// Short visual effects: lint, rings, tears, loose threads, and camera shake.
struct Effects {
    struct Lint {
        var position: Vec
        var velocity: Vec
        var angle: Float
        var spin: Float
        var length: Float
        var radius: Float
        var color: SIMD3<Float>
        var life: Float
        var age: Float = 0
    }
    struct Ring { var position: Vec; var color: SIMD3<Float>; var reach: Float; var life: Float; var age: Float = 0 }
    struct Tear { var position: Vec; var radius: Float; var seed: Float; var age: Float = 0 }
    struct Loose { var segments: [Segment]; var age: Float = 0 }

    var lint: [Lint] = []
    var rings: [Ring] = []
    var tears: [Tear] = []
    var loose: [Loose] = []
    var trauma: Float = 0

    mutating func reset() { self = Effects() }

    mutating func update(_ dt: Float) {
        for i in lint.indices {
            lint[i].age += dt
            lint[i].position += lint[i].velocity * dt
            lint[i].velocity *= exp(-3.2 * dt)
            lint[i].angle += lint[i].spin * dt
        }
        lint.removeAll { $0.age >= $0.life }
        for i in rings.indices { rings[i].age += dt }
        rings.removeAll { $0.age >= $0.life }
        for i in tears.indices { tears[i].age += dt }
        for i in loose.indices { loose[i].age += dt }
        loose.removeAll { $0.age >= 0.7 }
        trauma = max(0, trauma - dt * 1.7)
    }

    mutating func burst(at p: Vec, color: SIMD3<Float>, count: Int, force: Float) {
        for _ in 0 ..< count {
            let direction = Float.random(in: 0 ... 2 * .pi)
            let speed = force * Float.random(in: 0.15 ... 1)
            let pale = Float.random(in: 0 ... 1) < 0.25
            lint.append(Lint(position: p, velocity: heading(direction) * speed,
                             angle: direction, spin: .random(in: -9 ... 9),
                             length: .random(in: 3 ... 15), radius: .random(in: 0.9 ... 2.1),
                             color: pale ? [0.93, 0.94, 0.97] : color, life: .random(in: 0.5 ... 1.35)))
        }
    }

    mutating func snap(at p: Vec, color: SIMD3<Float>) {
        burst(at: p, color: color, count: 70, force: 620)
        rings.append(Ring(position: p, color: color, reach: 130, life: 0.5))
        tears.append(Tear(position: p, radius: 27, seed: .random(in: 0 ... 1)))
        trauma = min(1, trauma + 0.6)
    }

    mutating func rip(_ segments: [Segment], color: (Int) -> SIMD3<Float>) {
        loose.append(Loose(segments: segments))
        for s in segments where Float.random(in: 0 ... 1) < 0.35 && lint.count < 900 {
            burst(at: (s.a + s.b) / 2, color: color(s.owner), count: 1, force: 130)
        }
        trauma = min(1, trauma + 0.25)
    }
}
