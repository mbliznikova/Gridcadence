import Testing
@testable import Gridcadence

struct OrderPromptTests {
    let grid = [
        ImageMetrics(id: "g1", brightness: 0.82, colors: [HSB(h: 0, s: 0, b: 1), HSB(h: 0, s: 0, b: 0.75)],
                     aesthetics: 0.41, isUtility: false),
        ImageMetrics(id: "g2", brightness: 0.5, colors: [HSB(h: 120, s: 0.7, b: 0.3)]),
    ]
    let candidates = [
        ImageMetrics(id: "a", brightness: 0.31, colors: [HSB(h: 220, s: 0.8, b: 0.8), HSB(h: 0, s: 0, b: 0.05)],
                     aesthetics: 0.62, isUtility: false, subjectInCrop: 0.95),
        ImageMetrics(id: "b", brightness: 0.3, colors: [HSB(h: 220, s: 0.8, b: 0.8), HSB(h: 225, s: 0.8, b: 0.8)],
                     aesthetics: -0.1, isUtility: true),
    ]
    // Over g1, g2, a, b.
    let distances: [[Double]] = [
        [0, 0.9, 0.7, 0.8],
        [0.9, 0, 0.5, 0.6],
        [0.7, 0.5, 0, 0.1],
        [0.8, 0.6, 0.1, 0],
    ]

    var prompt: String { orderPrompt(grid: grid, candidates: candidates, distances: distances, pinned: 1) }

    @Test func describesGridAndCandidates() {
        let lines = prompt.split(separator: "\n").map(String.init)
        #expect(lines.first == "Pinned posts: 1")
        #expect(lines.contains("g1: 0.82; white, light gray; 0.41; no"))
        #expect(lines.contains("g2: 0.50; dark green; ?; ?"))
        #expect(lines.contains("a: 0.31; blue, black; 0.62; no; subject 95% inside crop"))
        #expect(lines.contains("b: 0.30; blue; -0.10; yes"))
    }

    @Test func listsNearestPairsOnceAndMarksNearDuplicates() {
        // a's nearest 3: b, g2, g1. b's nearest 3: a (already listed), g2, g1.
        #expect(prompt.contains("a–b 0.10 (near-duplicate), a–g2 0.50, a–g1 0.70, b–g2 0.60, b–g1 0.80"))
        #expect(!prompt.contains("b–a"))
    }

    @Test func instructionsMentionPinnedPostsAndNearDuplicates() {
        #expect(orderInstructions.contains("pinned"))
        #expect(orderInstructions.contains("near-duplicates"))
    }
}
