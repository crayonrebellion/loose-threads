/// The scores of all rounds. A match needs the target score and a lead of two points.
public struct Match: Sendable {
    public static let lead = 2
    public private(set) var scores: [Int]
    public let target: Int

    public init(players: Int, target: Int) {
        scores = Array(repeating: 0, count: players)
        self.target = target
    }

    public mutating func addPoint(to player: Int) { scores[player] += 1 }

    public var winner: Int? {
        let order = scores.indices.sorted { scores[$0] > scores[$1] }
        guard let first = order.first, scores[first] >= target else { return nil }
        if order.count > 1, scores[first] - scores[order[1]] < Self.lead { return nil }
        return first
    }
}
