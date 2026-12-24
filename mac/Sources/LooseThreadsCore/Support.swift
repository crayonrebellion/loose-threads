import simd

public typealias Vec = SIMD2<Float>

/// A small random generator with a seed. The same seed always gives the same round.
public struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Returns the distance from a point to the line segment a-b.
public func distance(_ p: Vec, toSegment a: Vec, _ b: Vec) -> Float {
    let ab = b - a
    let lengthSquared = simd_length_squared(ab)
    guard lengthSquared > 1e-6 else { return simd_distance(p, a) }
    let t = min(max(simd_dot(p - a, ab) / lengthSquared, 0), 1)
    return simd_distance(p, a + ab * t)
}

public func heading(_ angle: Float) -> Vec { Vec(cos(angle), sin(angle)) }
