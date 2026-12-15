import Foundation

/// System instructions for the model that suggests a posting order.
nonisolated let orderInstructions = """
You plan the order of someone's next posts on a 3-column photo grid. \
Each new post appears top-left, after any pinned posts, and pushes every existing post one place to the right or down. \
Choose an order so that, after each post, neighboring cells (left, right, above, below) don't look alike \
in color, brightness or content, and the top 9 cells look varied. \
Never put near-duplicates next to each other. Use only the data given. \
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

    lines.append("Most similar pairs (distance; lower = more alike; below \(format(Tuning.nearDuplicateDistance)) = near-duplicate):")
    var pairs: [String] = []
    var seen = Set<[Int]>()
    for i in grid.count..<all.count {
        let nearest = all.indices.filter { $0 != i }
            .sorted { distances[i][$0] < distances[i][$1] }
            .prefix(Tuning.promptSimilarCount)
        for j in nearest where seen.insert([min(i, j), max(i, j)]).inserted {
            let d = distances[i][j]
            let mark = d < Tuning.nearDuplicateDistance ? " (near-duplicate)" : ""
            pairs.append("\(all[i].id)–\(all[j].id) \(format(d))\(mark)")
        }
    }
    lines.append(pairs.joined(separator: ", "))
    lines.append("Return every candidate id once, in posting order, and one reason per candidate.")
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
