/// What a reason for one photo can say: its position, and its neighbors right after it's posted.
nonisolated struct ReasonFacts: Sendable {
    /// Index into the candidates.
    var photo: Int
    /// 1-based posting position.
    var position: Int
    /// Indices into cells (0..<cellCount) then candidates, with how much each looks like the photo (0–1).
    var neighbors: [(index: Int, side: Side, lookAlike: Double)]
    /// The image that decided the position, if one did.
    var decider: Decider?
}

/// The one image a reason names.
nonisolated struct Decider: Sendable {
    /// Index into cells then candidates.
    var index: Int
    var lookAlike: Double
    /// true: the photo was kept away from it. false: no spot was good, and it still sits next to it.
    var avoided: Bool
    /// The two look alike mostly because of their colors.
    var byColor: Bool
}

/// The facts for every photo of `order` (indices into the candidates), in posting order.
/// `similarity` (look-alike) and `colorSimilarity` (`colorLikeness`) cover cells (0..<cellCount) then candidates.
nonisolated func reasonFacts(order: [Int], cellCount: Int, pinned: Int,
                             similarity: [[Double]], colorSimilarity: [[Double]]) -> [ReasonFacts] {
    func around(_ k: Int, in order: [Int]) -> [(index: Int, side: Side, lookAlike: Double)] {
        let grid = gridAfterPosting(order.prefix(k + 1).map { cellCount + $0 }, cells: Array(0..<cellCount), pinned: pinned)
        let me = cellCount + order[k]
        return neighbors(ofSlot: pinned, count: grid.count).map { n in
            (index: grid[n.slot], side: n.side, lookAlike: similarity[me][grid[n.slot]])
        }
    }
    return order.indices.map { k in
        let me = cellCount + order[k]
        func decider(_ n: (index: Int, side: Side, lookAlike: Double), avoided: Bool) -> Decider {
            let colorPart = Tuning.colorWeight * colorSimilarity[me][n.index]
            return Decider(index: n.index, lookAlike: n.lookAlike, avoided: avoided, byColor: colorPart > n.lookAlike - colorPart)
        }
        var facts = ReasonFacts(photo: order[k], position: k + 1, neighbors: around(k, in: order))
        let closest = facts.neighbors.max { $0.lookAlike < $1.lookAlike }
        if let closest, closest.lookAlike >= Tuning.reasonStillAlike {
            facts.decider = decider(closest, avoided: false)
            return facts
        }
        // The most alike neighbor it would get right after posting if it swapped places with another photo.
        let elsewhere = order.indices.filter { $0 != k }.flatMap { j in
            var swapped = order
            swapped.swapAt(k, j)
            return around(j, in: swapped)
        }.max { $0.lookAlike < $1.lookAlike }
        if let elsewhere, elsewhere.lookAlike >= (closest?.lookAlike ?? 0) + Tuning.reasonAvoidMargin {
            facts.decider = decider(elsewhere, avoided: true)
        }
        return facts
    }
}

/// One short sentence on why the photo goes where it goes, naming only the image that decided it.
/// `metrics` covers cells then candidates, in the same order as the similarity matrices.
nonisolated func templateReason(_ facts: ReasonFacts, metrics: [ImageMetrics], cellCount: Int) -> String {
    let goes = "Goes \(ordinal(facts.position))"
    guard let decider = facts.decider else { return "\(goes): it fits anywhere, so it takes the spot the others leave." }
    let other = metrics[decider.index]
    let shared = decider.byColor ? sharedColor(metrics[cellCount + facts.photo], other) : nil
    let likeness = shared.map { "which has the same \($0) tones" } ?? "which looks like it"
    if decider.avoided { return "\(goes) to stay away from \(other.id), \(likeness)." }
    return "\(goes) next to \(other.id), \(likeness), but every other spot makes the grid more alike."
}

/// The first of `a`'s color names that `b` has too.
private nonisolated func sharedColor(_ a: ImageMetrics, _ b: ImageMetrics) -> String? {
    a.colorNames.first { b.colorNames.contains($0) }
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
