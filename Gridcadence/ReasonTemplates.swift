/// What a reason for one photo can say: its position, and its neighbors right after it's posted.
nonisolated struct ReasonFacts: Sendable {
    /// Index into the candidates.
    var photo: Int
    /// 1-based posting position.
    var position: Int
    /// Indices into cells (0..<cellCount) then candidates, with how much each looks like the photo (0–1).
    var neighbors: [(index: Int, side: Side, lookAlike: Double)]
}

/// The facts for every photo of `order` (indices into the candidates), in posting order.
/// `similarity` covers cells (0..<cellCount) then candidates.
nonisolated func reasonFacts(order: [Int], cellCount: Int, pinned: Int, similarity: [[Double]]) -> [ReasonFacts] {
    let cells = Array(0..<cellCount)
    return order.enumerated().map { k, photo in
        let grid = gridAfterPosting(order.prefix(k + 1).map { cellCount + $0 }, cells: cells, pinned: pinned)
        let me = cellCount + photo
        let around = neighbors(ofSlot: pinned, count: grid.count).map { n in
            (index: grid[n.slot], side: n.side, lookAlike: similarity[me][grid[n.slot]])
        }
        return ReasonFacts(photo: photo, position: k + 1, neighbors: around)
    }
}

/// A one-sentence reason built from metrics, used when the model is unavailable or refuses.
/// `metrics` covers cells then candidates, in the same order as `similarity`.
nonisolated func templateReason(_ facts: ReasonFacts, metrics: [ImageMetrics], cellCount: Int) -> String {
    let photo = metrics[cellCount + facts.photo]
    let ownColors = mainColorNames(photo, count: 2)
    let around = facts.neighbors.map { n in
        "\(metrics[n.index].id) (\(mainColorNames(metrics[n.index], count: 1))) \(sideText(n.side))"
    }
    var sentence = "Goes \(ordinal(facts.position)): \(ownColors), next to \(list(around))"

    if let closest = facts.neighbors.max(by: { $0.lookAlike < $1.lookAlike }) {
        let id = metrics[closest.index].id
        if closest.lookAlike >= Tuning.reasonStillAlike {
            sentence += "; it still looks somewhat like \(id), but this is the least alike spot"
        } else {
            sentence += "; none of them looks alike (closest: \(id))"
        }
    }
    let gaps = facts.neighbors.map { photo.brightness - metrics[$0.index].brightness }
    if !gaps.isEmpty && gaps.allSatisfy({ $0 <= -Tuning.reasonBrightnessGap }) { sentence += "; it's darker than all of them" }
    if !gaps.isEmpty && gaps.allSatisfy({ $0 >= Tuning.reasonBrightnessGap }) { sentence += "; it's lighter than all of them" }
    return sentence + "."
}

private nonisolated func mainColorNames(_ m: ImageMetrics, count: Int) -> String {
    var names: [String] = []
    for name in m.colors.map(colorName) where !names.contains(name) { names.append(name) }
    return names.isEmpty ? "colors" : names.prefix(count).joined(separator: " and ")
}

/// "on the left", "above", … for reasons and the reasons prompt.
nonisolated func sideText(_ side: Side) -> String {
    switch side {
    case .left: "on the left"
    case .right: "on the right"
    case .above: "above"
    case .below: "below"
    }
}

nonisolated func ordinal(_ n: Int) -> String {
    switch n {
    case 1: "1st"
    case 2: "2nd"
    case 3: "3rd"
    default: "\(n)th"
    }
}

private nonisolated func list(_ items: [String]) -> String {
    switch items.count {
    case 0: "nothing"
    case 1: items[0]
    default: items.dropLast().joined(separator: ", ") + " and " + items.last!
    }
}
