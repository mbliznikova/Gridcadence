import CoreGraphics
import Foundation
import FoundationModels
import Testing
@testable import Gridcadence

#if targetEnvironment(simulator)
private let isSimulator = true
#else
private let isSimulator = false
#endif

/// How many times each case goes to the model, each time with the candidates in another order.
private let runsPerCase = 3

private enum Variant: String, Codable, CaseIterable {
    case textOnly = "A text"
    case images = "B text+images"
    case imagesPermissive = "B+ images, permissive"
    case scorer = "C scorer"
}

/// One order for one case, as logged and saved to JSON.
private struct SpikeResult: Codable {
    var caseID: String
    var variant: Variant
    var run: Int
    /// The order the candidates were shown in (fixture ids). Shown to the model as p1, p2, …
    var presented: [String]
    var order: [String]
    var reference: [String]
    var reasons: [String: String]
    var valid: Bool
    var firstPick: Bool
    var tau: Double?
    var violations: [String]
    var followsInput: Bool
    /// The scorer's cost of this order (lower = fewer look-alike neighbors).
    var cost: Double?
    var latency: Double
    var promptTokens: Int?
    var refused: Bool
    var error: String?
}

/// Step 0b spike: runs only on a real device or the Mac ("Designed for iPhone"), never in the Simulator.
@Suite(.enabled(if: !isSimulator), .serialized)
struct SpikeTests {
    @Test func modelIsAvailable() {
        let model = SystemLanguageModel.default
        let line = "availability: \(model.availability) | contextSize: \(model.contextSize)"
            + " | vision: \(model.capabilities.contains(.vision))"
        print(line)
        #expect(model.availability == .available, "\(line)")
    }

    /// Runs A, B and B+ three times per case with shuffled candidates, and C once.
    /// Bad model answers are logged, not test failures.
    @Test func suggestOrders() async throws {
        let cases = try loadCases()
        if cases.isEmpty { print("no fixture cases") }
        var results: [SpikeResult] = []
        var pairsCSV = "case,a,b,featureDistance,colorDistance,lookAlike\n"

        for (caseIndex, fixture) in cases.enumerated() {
            let clock = ContinuousClock()
            let start = clock.now
            let measured = try await measure(fixture)
            print("\n=== \(fixture.id) (pinned \(fixture.pinned)) ===")
            print("cells: \(measured.cells.count) detected / \(fixture.expectedCells) expected"
                + " | metrics: \(f2((clock.now - start) / .seconds(1))) s")
            for (id, image) in measured.cells + measured.candidates {
                Testing.Attachment.record(image, named: "\(fixture.id)-crop-\(id).png")
            }

            let similarity = lookAlikeMatrix(measured)
            pairsCSV += logPairs(fixture, measured, similarity: similarity)
            let cellCount = measured.cells.count
            func cost(_ order: [String]) -> Double {
                orderCost(order.map { fixture.candidates.firstIndex(of: $0)! }, cellCount: cellCount,
                          pinned: fixture.pinned, similarity: similarity)
            }
            print("reference \(fixture.reference.order.joined(separator: ",")) | cost \(f2(cost(fixture.reference.order)))")

            // C: the scorer, no model.
            let scorerStart = clock.now
            let best = bestOrder(candidateCount: fixture.candidates.count, cellCount: cellCount,
                                 pinned: fixture.pinned, similarity: similarity)
            var scorerRun = ModelRun(order: best.order.map { fixture.candidates[$0] })
            scorerRun.latency = (clock.now - scorerStart) / .seconds(1)
            results.append(record(scorerRun, .scorer, run: 1, presented: fixture.candidates, fixture, cost: cost))

            // A, B, B+: the model, with the candidates shuffled and renamed p1, p2, … in each run.
            for (run, presented) in shuffledOrders(fixture.candidates, count: runsPerCase, seed: UInt64(caseIndex + 1)).enumerated() {
                let names = presented.indices.map { "p\($0 + 1)" }
                let toFixtureID = Dictionary(uniqueKeysWithValues: zip(names, presented))
                let picked = presented.map { fixture.candidates.firstIndex(of: $0)! }
                let candidateMetrics = picked.enumerated().map { k, i in
                    var m = measured.candidateMetrics[i]
                    m.id = names[k]
                    return m
                }
                let rows = Array(0..<cellCount) + picked.map { cellCount + $0 }
                let distances = rows.map { i in rows.map { measured.distances[i][$0] } }
                let prompt = orderPrompt(grid: measured.gridMetrics, candidates: candidateMetrics,
                                         distances: distances, pinned: fixture.pinned)
                let images = measured.cells + zip(names, picked).map { ($0, measured.candidates[$1].image) }
                print("\nrun \(run + 1): shown as \(zip(names, presented).map { "\($0)=\($1)" }.joined(separator: " "))")
                if run == 0 { print(prompt) }

                for variant in [Variant.textOnly, .images, .imagesPermissive] {
                    var answer = await askForOrder(
                        prompt: prompt, images: variant == .textOnly ? [] : images,
                        guardrails: variant == .imagesPermissive ? .permissiveContentTransformations : .default)
                    answer.order = answer.order.map { toFixtureID[$0] ?? $0 }
                    answer.reasons = Dictionary(answer.reasons.map { (toFixtureID[$0.key] ?? $0.key, $0.value) },
                                                uniquingKeysWith: { first, _ in first })
                    results.append(record(answer, variant, run: run + 1, presented: presented, fixture,
                                          cost: cost, showReasons: run == 0))
                }
            }
            logStability(results.filter { $0.caseID == fixture.id })
        }

        logSummary(results, cases: cases)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        Testing.Attachment.record(String(decoding: try encoder.encode(results), as: UTF8.self), named: "spike-results.json")
        Testing.Attachment.record(pairsCSV, named: "look-alike-pairs.csv")
    }

    /// Spike run 3 (Path R): the scorer picks the order; reasons come from templates, the model with text only,
    /// and the model with images (permissive guardrails only after a refusal). Logged side by side.
    @Test func explainScorerOrders() async throws {
        var results: [ReasonsResult] = []
        var refusals: [String] = []

        for fixture in try loadCases() {
            let measured = try await measure(fixture)
            let similarity = lookAlikeMatrix(measured)
            let cellCount = measured.cells.count
            let best = bestOrder(candidateCount: fixture.candidates.count, cellCount: cellCount,
                                 pinned: fixture.pinned, similarity: similarity)
            let facts = reasonFacts(order: best.order, cellCount: cellCount, pinned: fixture.pinned,
                                    similarity: similarity, colorSimilarity: colorLikenessMatrix(measured))
            let metrics = measured.gridMetrics + measured.candidateMetrics
            let prompt = reasonsPrompt(grid: measured.gridMetrics, candidates: measured.candidateMetrics,
                                       facts: facts, pinned: fixture.pinned)
            print("\n=== \(fixture.id) (pinned \(fixture.pinned)) ===")
            print("scorer order: \(best.order.map { fixture.candidates[$0] }.joined(separator: ","))")
            print(prompt)

            let images = measured.cells + measured.candidates
            let text = await askForReasons(prompt: prompt)
            if text.refused { refusals.append("\(fixture.id) text: \(text.error ?? "")") }
            var withImages = await askForReasons(prompt: prompt, images: images)
            var imagesLabel = "images"
            if withImages.refused {
                refusals.append("\(fixture.id) images (default guardrails): \(withImages.error ?? "")")
                logReasonsRun("images (default)", withImages)
                withImages = await askForReasons(prompt: prompt, images: images,
                                                 guardrails: .permissiveContentTransformations)
                imagesLabel = "images, permissive"
                refusals.append("\(fixture.id) images (permissive): \(withImages.refused ? "refused again" : "answered")")
            }
            logReasonsRun("text", text)
            logReasonsRun(imagesLabel, withImages)

            for f in facts {
                let id = fixture.candidates[f.photo]
                let around = f.neighbors.map { "\(metrics[$0.index].id) \(sideText($0.side)) \(f2($0.lookAlike))" }
                let template = templateReason(f, metrics: metrics, cellCount: cellCount)
                let textReason = reasonText(text, id)
                let imagesReason = reasonText(withImages, id)
                print("\n\(id), \(ordinal(f.position)): \(around.joined(separator: ", "))")
                print("  template:  \(template)")
                print("  text:      \(textReason)")
                print("  \(imagesLabel == "images" ? "images:   " : "images+:  ") \(imagesReason)")
                print("  your note: \(fixture.reference.notes[id] ?? "")")
                results.append(ReasonsResult(caseID: fixture.id, photo: id, position: f.position,
                                             neighbors: around.joined(separator: ", "), template: template,
                                             text: textReason, images: imagesReason, imagesVariant: imagesLabel))
            }
        }

        print("\n=== refusals ===")
        print(refusals.isEmpty ? "none" : refusals.joined(separator: "\n"))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        Testing.Attachment.record(String(decoding: try encoder.encode(results), as: UTF8.self), named: "reasons.json")
    }

    /// Template reasons for the scorer's order, no model. Prints every image's color clusters with their
    /// names first, to check the names against the photos.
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
                print("\(m.id): \(m.colorNames.joined(separator: ", "))")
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

/// One photo's three reasons, as saved to JSON.
private struct ReasonsResult: Codable {
    var caseID: String
    var photo: String
    var position: Int
    var neighbors: String
    var template: String
    var text: String
    var images: String
    var imagesVariant: String
}

private func reasonText(_ run: ModelRun, _ id: String) -> String {
    if run.refused { return "REFUSED" }
    if run.error != nil { return "ERROR" }
    return run.reasons[id] ?? "MISSING"
}

private func logReasonsRun(_ label: String, _ run: ModelRun) {
    let tokens = run.promptTokens.map { " | \($0) tokens" } ?? ""
    let status = run.refused ? "REFUSED \(run.error ?? "")" : run.error.map { "ERROR \($0)" } ?? "ok"
    print("model \(label): \(status) | \(f2(run.latency)) s\(tokens)")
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

// MARK: - Shuffling

/// `count` different orders of `items`, none of them the original order. Seeded, so reruns match.
private func shuffledOrders(_ items: [String], count: Int, seed: UInt64) -> [[String]] {
    var generator = SplitMix64(state: seed)
    var orders: [[String]] = []
    var attempts = 0
    while orders.count < count && attempts < 1000 {
        attempts += 1
        let order = items.shuffled(using: &generator)
        if order != items && !orders.contains(order) { orders.append(order) }
    }
    return orders
}

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Logging

private func f2(_ x: Double) -> String { String(format: "%.2f", x) }

private func record(_ run: ModelRun, _ variant: Variant, run number: Int, presented: [String], _ fixture: FixtureCase,
                    cost: ([String]) -> Double, showReasons: Bool = false) -> SpikeResult {
    let reference = fixture.reference.order
    let score = compare(model: run.order, reference: reference)
    let reasonsOK = variant == .scorer || Set(run.reasons.keys) == Set(reference)
    let broken = score.valid
        ? violations(of: fixture.reference.avoid, order: run.order, cellCount: fixture.expectedCells,
                     pinned: fixture.pinned, checkAt: fixture.checkAt ?? .everyPost).map(\.description)
        : []
    let result = SpikeResult(
        caseID: fixture.id, variant: variant, run: number, presented: presented, order: run.order,
        reference: reference, reasons: run.reasons, valid: score.valid && reasonsOK,
        firstPick: score.firstPickMatch, tau: score.kendallTau, violations: broken,
        followsInput: score.valid && run.order == presented, cost: score.valid ? cost(run.order) : nil,
        latency: run.latency, promptTokens: run.promptTokens, refused: run.refused, error: run.error)

    let label = variant.rawValue.padding(toLength: 22, withPad: " ", startingAt: 0)
    let tokens = run.promptTokens.map { " | \($0) tokens" } ?? ""
    if let error = run.error {
        print("\(label) \(run.refused ? "REFUSED" : "ERROR") \(error) | \(f2(run.latency)) s\(tokens)")
        return result
    }
    print("\(label) \(run.order.joined(separator: ",")) | \(result.valid ? "valid" : "INVALID")"
        + " | first \(score.firstPickMatch ? "✓" : "✗") | τ \(score.kendallTau.map(f2) ?? "–")"
        + " | violations \(score.valid ? String(broken.count) : "–") | cost \(result.cost.map(f2) ?? "–")"
        + "\(result.followsInput ? " | = input order" : "") | \(f2(run.latency)) s\(tokens)")
    for violation in broken { print("    ✗ \(violation)") }
    if showReasons {
        for id in reference { print("    \(id): \"\(run.reasons[id] ?? "MISSING")\"") }
    }
    return result
}

/// Mean τ between the valid orders of different runs: 1 = same order every time.
private func stability(_ runs: [SpikeResult]) -> Double? {
    let orders = runs.filter(\.valid).map(\.order)
    var taus: [Double] = []
    for i in orders.indices {
        for j in orders.indices where j > i {
            if let tau = compare(model: orders[i], reference: orders[j]).kendallTau { taus.append(tau) }
        }
    }
    return taus.isEmpty ? nil : taus.reduce(0, +) / Double(taus.count)
}

private func logStability(_ results: [SpikeResult]) {
    print("between runs:")
    for variant in [Variant.textOnly, .images, .imagesPermissive] {
        let runs = results.filter { $0.variant == variant }
        let firsts = runs.map { $0.valid ? $0.order[0] : "–" }.joined(separator: ",")
        print("  \(variant.rawValue): mean τ between runs \(stability(runs).map(f2) ?? "–") | first picks \(firsts)"
            + " | followed input order \(runs.filter(\.followsInput).count)/\(runs.count)"
            + " | refused \(runs.filter(\.refused).count)/\(runs.count)")
    }
}

private func logSummary(_ results: [SpikeResult], cases: [FixtureCase]) {
    print("\n=== summary (A, B, B+: \(runsPerCase) shuffled runs per case; C: 1 run, deterministic) ===")
    func pad(_ s: String, _ n: Int) -> String { s.padding(toLength: n, withPad: " ", startingAt: 0) }
    let variants = Variant.allCases
    print(pad("", 26) + variants.map { pad($0.rawValue, 24) }.joined())
    func row(_ name: String, _ value: ([SpikeResult]) -> String) {
        print(pad(name, 26) + variants.map { v in pad(value(results.filter { $0.variant == v }), 24) }.joined())
    }
    func mean(_ xs: [Double]) -> String { xs.isEmpty ? "–" : f2(xs.reduce(0, +) / Double(xs.count)) }
    row("runs") { "\($0.count)" }
    row("valid") { "\($0.filter(\.valid).count)" }
    row("refused") { "\($0.filter(\.refused).count)" }
    row("other errors") { "\($0.filter { $0.error != nil && !$0.refused }.count)" }
    row("first pick = reference") { "\($0.filter(\.firstPick).count)" }
    row("mean τ vs reference") { mean($0.compactMap(\.tau)) }
    row("runs with no violations") { "\($0.filter { $0.valid && $0.violations.isEmpty }.count)/\($0.count)" }
    row("violations (total)") { "\($0.map(\.violations.count).reduce(0, +))" }
    row("followed input order") { runs in runs.first?.variant == .scorer ? "n/a" : "\(runs.filter(\.followsInput).count)" }
    row("mean τ between runs") { runs in
        runs.first?.variant == .scorer ? "n/a"
            : mean(cases.compactMap { c in stability(runs.filter { $0.caseID == c.id }) })
    }
    row("mean scorer cost") { mean($0.compactMap(\.cost)) }
    row("latency mean / max (s)") { runs in
        let l = runs.map(\.latency)
        return l.isEmpty ? "–" : "\(mean(l)) / \(f2(l.max()!))"
    }

    print("\nper case (violations per run; R = refused, E = other error, I = invalid):")
    for c in cases {
        let line = variants.map { v -> String in
            let runs = results.filter { $0.caseID == c.id && $0.variant == v }
            let cells = runs.map { r in r.refused ? "R" : r.error != nil ? "E" : !r.valid ? "I" : "\(r.violations.count)" }
            return "\(v.rawValue.split(separator: " ")[0]) \(cells.joined(separator: ","))"
        }
        print("  \(c.id): " + line.joined(separator: " | "))
    }
}
