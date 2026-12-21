@testable import Gridcadence

/// How a suggested posting order compares with the reference order.
struct OrderComparison: Equatable {
    /// The suggestion is a permutation of the reference ids.
    var valid: Bool
    var firstPickMatch: Bool
    var exactMatch: Bool
    /// Kendall's τ, −1…1; nil when invalid.
    var kendallTau: Double?
}

func compare(model: [String], reference: [String]) -> OrderComparison {
    guard model.count == reference.count, Set(model) == Set(reference), Set(model).count == model.count else {
        return OrderComparison(valid: false, firstPickMatch: false, exactMatch: false, kendallTau: nil)
    }
    let n = reference.count
    var tau = 1.0
    if n > 1 {
        let rank = Dictionary(uniqueKeysWithValues: model.enumerated().map { ($1, $0) })
        var score = 0
        for i in 0..<n {
            for j in (i + 1)..<n {
                // Reference puts i before j; concordant if the model does too.
                score += rank[reference[i]]! < rank[reference[j]]! ? 1 : -1
            }
        }
        tau = Double(score) / Double(n * (n - 1) / 2)
    }
    return OrderComparison(valid: true, firstPickMatch: model.first == reference.first,
                           exactMatch: model == reference, kendallTau: tau)
}

// MARK: - Avoid rules

enum Relation: String, Decodable {
    /// Same row, one cell apart.
    case nextTo
    /// The photo sits directly above the target.
    case above
    /// The photo sits directly below the target.
    case below
}

/// The photo must not be in any of `relations` to the target (a grid cell g1… or another photo).
struct AvoidRule: Decodable, Equatable {
    var photo: String
    var target: String
    var relations: [Relation]
}

/// A broken rule and the posts after which it was broken (1-based).
struct Violation: Equatable, CustomStringConvertible {
    var photo: String
    var relation: Relation
    var target: String
    var afterPosts: [Int]

    var description: String {
        "\(photo) \(relation.rawValue) \(target) (after post \(afterPosts.map(String.init).joined(separator: ",")))"
    }
}

/// Grid cell ids g1, g2, …
func cellIDs(_ count: Int) -> [String] {
    (0..<count).map { "g\($0 + 1)" }
}

/// The rules broken by posting `order`, checked after every post or only after the last.
func violations(of rules: [AvoidRule], order: [String], cellCount: Int, pinned: Int,
                checkAt: FixtureCase.CheckAt = .everyPost) -> [Violation] {
    guard !order.isEmpty else { return [] }
    let posts = checkAt == .final ? [order.count] : Array(1...order.count)
    var found: [Violation] = []
    for post in posts {
        let grid = gridAfterPosting(Array(order.prefix(post)), cells: cellIDs(cellCount), pinned: pinned)
        for rule in rules {
            guard let p = grid.firstIndex(of: rule.photo), let t = grid.firstIndex(of: rule.target) else { continue }
            for relation in rule.relations where holds(relation, photo: p, target: t) {
                if let i = found.firstIndex(where: { $0.photo == rule.photo && $0.relation == relation && $0.target == rule.target }) {
                    found[i].afterPosts.append(post)
                } else {
                    found.append(Violation(photo: rule.photo, relation: relation, target: rule.target, afterPosts: [post]))
                }
            }
        }
    }
    return found
}

/// Whether the cell at index `photo` is in `relation` to the cell at index `target` on a 3-column grid.
private func holds(_ relation: Relation, photo: Int, target: Int) -> Bool {
    switch relation {
    case .nextTo: photo / 3 == target / 3 && abs(photo - target) == 1
    case .above: target - photo == 3
    case .below: photo - target == 3
    }
}
