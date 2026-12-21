import CoreGraphics
import Foundation
import Testing
@testable import Gridcadence

#if targetEnvironment(simulator)
private let isSimulator = true
#else
private let isSimulator = false
#endif

/// Spike tests for the scorer and the template reasons. They need Vision, so they run only on a real device
/// or the Mac ("Designed for iPhone"), never in the Simulator. Kept until the look-alike weights are tuned.
@Suite(.enabled(if: !isSimulator), .serialized)
struct SpikeTests {
    /// The scorer's order per case, checked against the avoid rules and the reference order.
    /// Also lists every look-alike pair and attaches them as `look-alike-pairs.csv` for labeling.
    @Test func scoreOrders() async throws {
        var pairsCSV = "case,a,b,featureDistance,colorDistance,lookAlike\n"
        var summary: [String] = []

        for fixture in try loadCases() {
            let measured = try await measure(fixture)
            let similarity = lookAlikeMatrix(measured)
            let cellCount = measured.cells.count
            print("\n=== \(fixture.id) (pinned \(fixture.pinned)) ===")
            print("cells: \(cellCount) detected / \(fixture.expectedCells) expected")
            pairsCSV += logPairs(fixture, measured, similarity: similarity)

            let best = bestOrder(candidateCount: fixture.candidates.count, cellCount: cellCount,
                                 pinned: fixture.pinned, similarity: similarity)
            let order = best.order.map { fixture.candidates[$0] }
            let reference = fixture.reference.order
            let referenceCost = orderCost(reference.map { fixture.candidates.firstIndex(of: $0)! }, cellCount: cellCount,
                                          pinned: fixture.pinned, similarity: similarity)
            let score = compare(model: order, reference: reference)
            let broken = violations(of: fixture.reference.avoid, order: order, cellCount: cellCount,
                                    pinned: fixture.pinned, checkAt: fixture.checkAt ?? .everyPost)
            let line = "scorer \(order.joined(separator: ",")) | first \(score.firstPickMatch ? "✓" : "✗")"
                + " | τ \(score.kendallTau.map(f2) ?? "–") | violations \(broken.count)"
                + " | cost \(f2(best.cost)) (reference \(reference.joined(separator: ",")): \(f2(referenceCost)))"
            print(line)
            for violation in broken { print("    ✗ \(violation.description)") }
            summary.append("\(fixture.id): \(line)")
        }

        print("\n=== summary ===")
        print(summary.joined(separator: "\n"))
        Testing.Attachment.record(pairsCSV, named: "look-alike-pairs.csv")
    }

    /// Template reasons for the scorer's order. Prints every image's tones first, to check them against the photos.
    @Test func templateReasons() async throws {
        for fixture in try loadCases() {
            let measured = try await measure(fixture)
            let similarity = lookAlikeMatrix(measured)
            let cellCount = measured.cells.count
            let metrics = measured.gridMetrics + measured.candidateMetrics
            print("\n=== \(fixture.id) (pinned \(fixture.pinned)) ===")
            for (id, image) in measured.cells + measured.candidates {
                Testing.Attachment.record(image, named: "\(fixture.id)-crop-\(id).png")
            }
            for m in metrics {
                print("\(m.id): \(m.tones.joined(separator: ", "))")
            }
            let best = bestOrder(candidateCount: fixture.candidates.count, cellCount: cellCount,
                                 pinned: fixture.pinned, similarity: similarity)
            print("scorer order: \(best.order.map { fixture.candidates[$0] }.joined(separator: ","))")
            let facts = reasonFacts(order: best.order, cellCount: cellCount, pinned: fixture.pinned,
                                    similarity: similarity, colorSimilarity: colorLikenessMatrix(measured))
            for f in facts {
                let around = f.neighbors.map { "\(metrics[$0.index].id) \(sideText($0.side)) \(f2($0.lookAlike))" }
                let decider = f.decider.map {
                    "\($0.avoided ? "avoided" : "still next to") \(metrics[$0.index].id) \(f2($0.lookAlike))"
                        + ($0.byColor ? " (color)" : "")
                } ?? "none"
                print("\(fixture.candidates[f.photo]), \(ordinal(f.position)): \(around.joined(separator: ", ")) | decider: \(decider)")
                print("  \(templateReason(f, metrics: metrics, cellCount: cellCount))")
            }
        }
    }
}

// MARK: - Look-alike

/// Look-alike score for every pair of cells + candidates.
private func lookAlikeMatrix(_ measured: MeasuredCase) -> [[Double]] {
    let colors = (measured.gridMetrics + measured.candidateMetrics).map(\.colors)
    return measured.distances.indices.map { i in
        measured.distances.indices.map { j in
            lookAlike(featureDistance: measured.distances[i][j], colorDistance: paletteDistance(colors[i], colors[j]))
        }
    }
}

/// `colorLikeness` for every pair of cells + candidates.
private func colorLikenessMatrix(_ measured: MeasuredCase) -> [[Double]] {
    let colors = (measured.gridMetrics + measured.candidateMetrics).map(\.colors)
    return colors.map { a in colors.map { b in colorLikeness(colorDistance: paletteDistance(a, b)) } }
}

/// Logs every candidate–candidate and candidate–cell pair, most alike first, and returns them as CSV rows.
private func logPairs(_ fixture: FixtureCase, _ measured: MeasuredCase, similarity: [[Double]]) -> String {
    let ids = (measured.cells + measured.candidates).map(\.id)
    let colors = (measured.gridMetrics + measured.candidateMetrics).map(\.colors)
    let firstCandidate = measured.cells.count
    var pairs: [(a: String, b: String, feature: Double, color: Double, score: Double)] = []
    for i in firstCandidate..<ids.count {
        for j in 0..<ids.count where j < firstCandidate || j > i {
            pairs.append((ids[i], ids[j], measured.distances[i][j], paletteDistance(colors[i], colors[j]), similarity[i][j]))
        }
    }
    pairs.sort { $0.feature < $1.feature }
    print("pairs (feature-print distance, palette distance, look-alike 0–1), most alike first:")
    var csv = ""
    for p in pairs {
        print("  \(p.a)–\(p.b)\t\(f2(p.feature))\t\(f2(p.color))\t\(f2(p.score))")
        csv += "\(fixture.id),\(p.a),\(p.b),\(f2(p.feature)),\(f2(p.color)),\(f2(p.score))\n"
    }
    return csv
}

// MARK: - Logging

private func f2(_ x: Double) -> String { String(format: "%.2f", x) }

private func sideText(_ side: Side) -> String {
    switch side {
    case .left: "on the left"
    case .right: "on the right"
    case .above: "above"
    case .below: "below"
    }
}
