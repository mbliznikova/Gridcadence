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

/// One model answer for one case, as logged and saved to JSON.
private struct SpikeResult: Codable {
    var caseID: String
    var variant: String
    var order: [String]
    var reference: [String]
    var reasons: [String: String]
    var valid: Bool
    var firstPick: Bool
    var exact: Bool
    var tau: Double?
    var latency: Double
    var promptTokens: Int?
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

    /// Logs how the model's order compares with the reference. Bad model answers are logged, not test failures.
    @Test func suggestOrders() async throws {
        let cases = try loadCases()
        if cases.isEmpty { print("no fixture cases") }
        var results: [SpikeResult] = []

        for fixture in cases {
            let clock = ContinuousClock()
            let start = clock.now
            let measured = try await measure(fixture)
            log(fixture, measured, seconds: (clock.now - start) / .seconds(1))
            for (id, image) in measured.cells + measured.candidates {
                Testing.Attachment.record(image, named: "\(fixture.id)-crop-\(id).png")
            }

            let prompt = orderPrompt(grid: measured.gridMetrics, candidates: measured.candidateMetrics,
                                     distances: measured.distances, pinned: fixture.pinned)
            print(prompt)
            let textRun = await askForOrder(prompt: prompt)
            results.append(log(textRun, variant: "A (text)", fixture))
            let imageRun = await askForOrder(prompt: prompt, images: measured.cells + measured.candidates)
            results.append(log(imageRun, variant: "B (text + images)", fixture))
        }

        logSummary(results)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = String(decoding: try encoder.encode(results), as: UTF8.self)
        Testing.Attachment.record(json, named: "spike-results.json")
    }
}

// MARK: - Logging

private func f2(_ x: Double) -> String { String(format: "%.2f", x) }

private func log(_ fixture: FixtureCase, _ measured: MeasuredCase, seconds: Double) {
    print("\n=== \(fixture.id) (pinned \(fixture.pinned)) ===")
    print("cells: \(measured.cells.count) detected / \(fixture.expectedCells) expected | metrics: \(f2(seconds)) s")
}

private func log(_ run: ModelRun, variant: String, _ fixture: FixtureCase) -> SpikeResult {
    let reference = fixture.reference.order
    let score = compare(model: run.order, reference: reference)
    let hasAllReasons = Set(run.reasons.keys) == Set(reference)
    let result = SpikeResult(
        caseID: fixture.id, variant: variant, order: run.order, reference: reference, reasons: run.reasons,
        valid: score.valid && hasAllReasons, firstPick: score.firstPickMatch, exact: score.exactMatch,
        tau: score.kendallTau, latency: run.latency, promptTokens: run.promptTokens, error: run.error)

    let tokens = run.promptTokens.map(String.init) ?? "?"
    if let error = run.error {
        print("model \(variant): ERROR \(error) | \(f2(run.latency)) s | \(tokens) tokens")
        return result
    }
    print("model \(variant): \(run.order.joined(separator: ",")) | ref \(reference.joined(separator: ","))"
        + " | \(result.valid ? "valid" : "INVALID") | first \(score.firstPickMatch ? "✓" : "✗")"
        + " | exact \(score.exactMatch ? "✓" : "✗") | τ \(score.kendallTau.map(f2) ?? "–")"
        + " | \(f2(run.latency)) s | \(tokens) tokens")
    for id in reference {
        print("  \(id): \"\(run.reasons[id] ?? "MISSING")\"   ref: \"\(fixture.reference.notes[id] ?? "")\"")
    }
    return result
}

private func logSummary(_ results: [SpikeResult]) {
    print("\n=== summary ===")
    for (variant, runs) in Dictionary(grouping: results, by: \.variant).sorted(by: { $0.key < $1.key }) {
        let taus = runs.compactMap(\.tau)
        let latencies = runs.map(\.latency)
        let meanTau = taus.isEmpty ? "–" : f2(taus.reduce(0, +) / Double(taus.count))
        print("\(variant): \(runs.count) cases | valid \(runs.filter(\.valid).count) | first \(runs.filter(\.firstPick).count)"
            + " | exact \(runs.filter(\.exact).count) | mean τ \(meanTau)"
            + " | latency mean \(f2(latencies.reduce(0, +) / Double(runs.count))) s, max \(f2(latencies.max() ?? 0)) s"
            + " | errors \(runs.filter { $0.error != nil }.count)")
    }
}
