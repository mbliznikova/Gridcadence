import Testing
@testable import Gridcadence

struct ReasonTemplatesTests {
    // Cells g1 g2 g3, then candidates x y. Indices: g1 0, g2 1, g3 2, x 3, y 4.
    let metrics = [
        ImageMetrics(id: "g1", brightness: 0.9, colors: [HSB(h: 0, s: 0, b: 1)]),
        ImageMetrics(id: "g2", brightness: 0.6, colors: [HSB(h: 30, s: 0.3, b: 0.9)]),
        ImageMetrics(id: "g3", brightness: 0.25, colors: [HSB(h: 120, s: 0.7, b: 0.3)]),
        ImageMetrics(id: "x", brightness: 0.5, colors: [HSB(h: 220, s: 0.8, b: 0.8), HSB(h: 0, s: 0, b: 1)]),
        ImageMetrics(id: "y", brightness: 0.1, colors: [HSB(h: 0, s: 0, b: 0.05)]),
    ]
    let similarity: [[Double]] = [
        [1, 0, 0, 0.3, 0.1],
        [0, 1, 0, 0.2, 0.1],
        [0, 0, 1, 0.5, 0.75],
        [0.3, 0.2, 0.5, 1, 0.4],
        [0.1, 0.1, 0.75, 0.4, 1],
    ]

    var facts: [ReasonFacts] { reasonFacts(order: [0, 1], cellCount: 3, pinned: 0, similarity: similarity) }

    @Test func neighborsRightAfterEachPost() {
        // Post 1: [x g1 g2 | g3]. Post 2: [y x g1 | g2 g3].
        #expect(facts.map(\.position) == [1, 2])
        #expect(facts[0].neighbors.map(\.index) == [0, 2])
        #expect(facts[0].neighbors.map(\.side) == [.right, .below])
        #expect(facts[1].neighbors.map(\.index) == [3, 1])
        #expect(facts[1].neighbors.map(\.lookAlike) == [0.4, 0.1])
    }

    @Test func templateNamesNeighborsAndTheClosestOne() {
        #expect(templateReason(facts[0], metrics: metrics, cellCount: 3)
                == "Goes 1st: blue and white, next to g1 (white) on the right and g3 (dark green) below;"
                + " none of them looks alike (closest: g3).")
    }

    @Test func templateAdmitsAStillAlikeNeighborAndBrightness() {
        // y posted with pinned g1 g2 g3 above it: [g1 g2 g3 | y], g3 is not its neighbor, g1 is above.
        let pinnedFacts = reasonFacts(order: [1], cellCount: 3, pinned: 3, similarity: similarity)
        #expect(templateReason(pinnedFacts[0], metrics: metrics, cellCount: 3)
                == "Goes 1st: black, next to g1 (white) above; none of them looks alike (closest: g1);"
                + " it's darker than all of them.")

        let alike = reasonFacts(order: [1], cellCount: 3, pinned: 0, similarity: similarity)
        // [y g1 g2 | g3]: g3 below looks alike (0.75).
        #expect(templateReason(alike[0], metrics: metrics, cellCount: 3)
                == "Goes 1st: black, next to g1 (white) on the right and g3 (dark green) below;"
                + " it still looks somewhat like g3, but this is the least alike spot.")
    }

    @Test func reasonsPromptListsOrderAndNeighbors() {
        let prompt = reasonsPrompt(grid: Array(metrics.prefix(3)), candidates: Array(metrics.suffix(2)),
                                   facts: facts, pinned: 0)
        let lines = prompt.split(separator: "\n").map(String.init)
        #expect(lines.contains("Posting order: x, y"))
        #expect(lines.contains("x (1st): g1 on the right 0.30, g3 below 0.50"))
        #expect(lines.contains("y (2nd): x on the right 0.40, g2 below 0.10"))
        #expect(lines.last == "Return one reason per photo id.")
    }
}
