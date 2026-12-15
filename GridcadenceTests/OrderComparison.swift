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
