/// How much two images look alike, 0 (not at all) to 1, from feature-print and palette distances.
nonisolated func lookAlike(featureDistance: Double, colorDistance: Double) -> Double {
    let feature = 1 - min(featureDistance / Tuning.featureDistanceScale, 1)
    return Tuning.featureWeight * feature + Tuning.colorWeight * colorLikeness(colorDistance: colorDistance)
}

/// How alike two palettes are, 0–1: the color part of `lookAlike`, before its weight.
nonisolated func colorLikeness(colorDistance: Double) -> Double {
    1 - min(colorDistance / Tuning.colorDistanceScale, 1)
}

/// Total look-alike score of neighbors over the grids after each post of `order` (indices into the candidates).
/// Only pairs that include a candidate count: cell–cell pairs are the same for every order.
/// `similarity` covers cells (0..<cellCount) then candidates.
nonisolated func orderCost(_ order: [Int], cellCount: Int, pinned: Int, similarity: [[Double]]) -> Double {
    let cells = Array(0..<cellCount)
    var cost = 0.0
    for post in order.indices {
        let grid = gridAfterPosting(order.prefix(post + 1).map { cellCount + $0 }, cells: cells, pinned: pinned)
        for (i, j) in neighborPairs(count: grid.count) where grid[i] >= cellCount || grid[j] >= cellCount {
            cost += similarity[grid[i]][grid[j]]
        }
    }
    return cost
}

/// The candidate order (indices) with the lowest `orderCost`, trying every permutation (≤ 720 for 6 photos).
nonisolated func bestOrder(candidateCount: Int, cellCount: Int, pinned: Int, similarity: [[Double]]) -> (order: [Int], cost: Double) {
    var best: (order: [Int], cost: Double) = (Array(0..<candidateCount), .infinity)
    for order in permutations(of: Array(0..<candidateCount)) {
        let cost = orderCost(order, cellCount: cellCount, pinned: pinned, similarity: similarity)
        if cost < best.cost { best = (order, cost) }
    }
    return best
}

/// All orderings of `items`, in lexicographic order of their positions.
nonisolated func permutations<T>(of items: [T]) -> [[T]] {
    guard items.count > 1 else { return [items] }
    var result: [[T]] = []
    for (i, first) in items.enumerated() {
        var rest = items
        rest.remove(at: i)
        result += permutations(of: rest).map { [first] + $0 }
    }
    return result
}
