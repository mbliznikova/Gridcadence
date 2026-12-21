import Foundation

/// System instructions for the model that suggests a posting order.
nonisolated let orderInstructions = """
You plan the order of someone's next posts on a 3-column photo grid. \
Each new post appears top-left, after any pinned posts, and pushes every existing post one place to the right or down. \
Choose an order so that, after each post, neighboring cells (left, right, above, below) don't look alike \
in color, brightness or content, and the top 9 cells look varied. \
Never put photos that look alike next to each other. Use only the data given. \
For each photo write one short, plain sentence naming the visual reason.
"""

/// The prompt describing the current grid and the candidates.
/// `distances` is the feature-print distance matrix over `grid + candidates`, in that order.
nonisolated func orderPrompt(grid: [ImageMetrics], candidates: [ImageMetrics], distances: [[Double]], pinned: Int) -> String {
    let all = grid + candidates
    precondition(distances.count == all.count, "distances must cover grid + candidates")

    var lines = ["Pinned posts: \(pinned)"]
    lines.append("Current grid, top row first (id: brightness 0–1; main colors; aesthetics −1…1; utility):")
    lines += grid.map(describe)
    lines.append("Candidates (shown cropped to 3:4 on the grid):")
    lines += candidates.map { c in
        var line = describe(c)
        if let inside = c.subjectInCrop { line += "; subject \(Int((inside * 100).rounded()))% inside crop" }
        return line
    }

    lines.append("Most similar pairs (distance; lower = more alike):")
    var pairs: [String] = []
    var seen = Set<[Int]>()
    for i in grid.count..<all.count {
        let nearest = all.indices.filter { $0 != i }
            .sorted { distances[i][$0] < distances[i][$1] }
            .prefix(Tuning.promptSimilarCount)
        for j in nearest where seen.insert([min(i, j), max(i, j)]).inserted {
            pairs.append("\(all[i].id)–\(all[j].id) \(format(distances[i][j]))")
        }
    }
    lines.append(pairs.joined(separator: ", "))
    lines.append("Return every candidate id once, in posting order, and one reason per candidate.")
    return lines.joined(separator: "\n")
}

/// System instructions for the model that explains an order the scorer chose (Path R).
nonisolated let reasonsInstructions = """
You explain the posting order chosen for someone's 3-column photo grid. \
Each new post appears top-left, after any pinned posts, and pushes every existing post one place to the right or down. \
The order was chosen so that neighboring cells don't look alike. \
For each photo write one short, plain sentence saying why it goes in its position: \
name what makes it look different from the neighbors listed for it, such as its colors, brightness or what it shows. \
Use only the data given. Don't suggest a different order.
"""

/// The prompt describing the grid, the candidates, the chosen order and each photo's neighbors after its post.
/// `facts` index into `grid + candidates`.
nonisolated func reasonsPrompt(grid: [ImageMetrics], candidates: [ImageMetrics], facts: [ReasonFacts], pinned: Int) -> String {
    let all = grid + candidates
    var lines = ["Pinned posts: \(pinned)"]
    lines.append("Current grid, top row first (id: brightness 0–1; main colors; aesthetics −1…1; utility):")
    lines += grid.map(describe)
    lines.append("Candidates (shown cropped to 3:4 on the grid):")
    lines += candidates.map(describe)
    lines.append("Posting order: " + facts.map { candidates[$0.photo].id }.joined(separator: ", "))
    lines.append("Neighbors of each photo right after it's posted (look-alike 0–1, higher = more alike):")
    for f in facts {
        let around = f.neighbors.map { "\(all[$0.index].id) \(sideText($0.side)) \(format($0.lookAlike))" }
        lines.append("\(candidates[f.photo].id) (\(ordinal(f.position))): " + around.joined(separator: ", "))
    }
    lines.append("Return one reason per photo id.")
    return lines.joined(separator: "\n")
}

/// "id: brightness; colors; aesthetics; utility"
private nonisolated func describe(_ m: ImageMetrics) -> String {
    var names: [String] = []
    for name in m.colors.map(colorName) where !names.contains(name) { names.append(name) }
    let aesthetics = m.aesthetics.map { format(Double($0)) } ?? "?"
    let utility = m.isUtility.map { $0 ? "yes" : "no" } ?? "?"
    return "\(m.id): \(format(m.brightness)); \(names.joined(separator: ", ")); \(aesthetics); \(utility)"
}

private nonisolated func format(_ x: Double) -> String {
    String(format: "%.2f", x)
}
