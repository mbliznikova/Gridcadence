/// The grid, top-left first, after posting `posted` in order. The first `pinned` cells stay in place;
/// each post goes right after them and pushes the rest one place on.
nonisolated func gridAfterPosting<T>(_ posted: [T], cells: [T], pinned: Int) -> [T] {
    Array(cells.prefix(pinned) + posted.reversed() + cells.dropFirst(pinned))
}

/// Where a neighbor sits, seen from a cell.
nonisolated enum Side: String, Sendable {
    case left, right, above, below
}

/// The neighbors of the cell at `slot` on a 3-column grid of `count` cells.
nonisolated func neighbors(ofSlot slot: Int, count: Int) -> [(slot: Int, side: Side)] {
    var result: [(slot: Int, side: Side)] = []
    if slot % 3 != 0 && slot - 1 >= 0 { result.append((slot - 1, .left)) }
    if slot % 3 != 2 && slot + 1 < count { result.append((slot + 1, .right)) }
    if slot - 3 >= 0 { result.append((slot - 3, .above)) }
    if slot + 3 < count { result.append((slot + 3, .below)) }
    return result
}

/// Index pairs of neighbors on a 3-column grid of `count` cells: left–right in the same row, and above–below.
nonisolated func neighborPairs(count: Int) -> [(Int, Int)] {
    var pairs: [(Int, Int)] = []
    for i in 0..<count {
        if i % 3 != 2 && i + 1 < count { pairs.append((i, i + 1)) }
        if i + 3 < count { pairs.append((i, i + 3)) }
    }
    return pairs
}
