import Testing
@testable import Gridcadence

struct ReasonTemplatesTests {
    // Cells g1 g2 g3, then candidates x y. Indices: g1 0, g2 1, g3 2, x 3, y 4.
    let metrics = [
        ImageMetrics(id: "g1", brightness: 0.9, colors: [HSB(h: 0, s: 0, b: 1)], colorNames: ["white"]),
        ImageMetrics(id: "g2", brightness: 0.6, colors: [HSB(h: 30, s: 0.3, b: 0.9)], colorNames: ["beige"]),
        ImageMetrics(id: "g3", brightness: 0.25, colors: [HSB(h: 120, s: 0.7, b: 0.3)], colorNames: ["dark green", "black"]),
        ImageMetrics(id: "x", brightness: 0.5, colors: [HSB(h: 220, s: 0.8, b: 0.8)], colorNames: ["blue", "white"]),
        ImageMetrics(id: "y", brightness: 0.1, colors: [HSB(h: 0, s: 0, b: 0.05)], colorNames: ["black", "dark gray"]),
    ]
    let similarity: [[Double]] = [
        [1, 0, 0, 0.3, 0.1],
        [0, 1, 0, 0.2, 0.1],
        [0, 0, 1, 0.5, 0.75],
        [0.3, 0.2, 0.5, 1, 0.4],
        [0.1, 0.1, 0.75, 0.4, 1],
    ]
    /// Colors explain nothing, except that y and g3 have nearly the same palette.
    let colorSimilarity: [[Double]] = [
        [1, 0, 0, 0, 0],
        [0, 1, 0, 0, 0],
        [0, 0, 1, 0, 0.9],
        [0, 0, 0, 1, 0],
        [0, 0, 0.9, 0, 1],
    ]

    func facts(_ order: [Int], pinned: Int = 0, colors: [[Double]]? = nil) -> [ReasonFacts] {
        reasonFacts(order: order, cellCount: 3, pinned: pinned, similarity: similarity,
                    colorSimilarity: colors ?? similarity.map { $0.map { _ in 0 } })
    }
    var facts: [ReasonFacts] { facts([0, 1]) }

    @Test func neighborsRightAfterEachPost() {
        // Post 1: [x g1 g2 | g3]. Post 2: [y x g1 | g2 g3].
        #expect(facts.map(\.position) == [1, 2])
        #expect(facts[0].neighbors.map(\.index) == [0, 2])
        #expect(facts[0].neighbors.map(\.side) == [.right, .below])
        #expect(facts[1].neighbors.map(\.index) == [3, 1])
        #expect(facts[1].neighbors.map(\.lookAlike) == [0.4, 0.1])
    }

    @Test func deciderIsTheMostAlikeImageAnotherSpotWouldPutNextToIt() {
        // x 1st has g3 (0.5) below. Swapped to 2nd, [x y g1 | g2 g3], its closest would be y (0.4): no decider.
        #expect(facts[0].decider == nil)
        // y 2nd has x (0.4) closest. Swapped to 1st, [y g1 g2 | g3], it would get g3 (0.75) below: avoided.
        let decider = facts[1].decider
        #expect(decider?.index == 2)
        #expect(decider?.avoided == true)
        #expect(decider?.byColor == false)
    }

    @Test func templateNamesOnlyTheImageThatDecided() {
        #expect(templateReason(facts[0], metrics: metrics, cellCount: 3)
                == "Goes 1st: it fits anywhere, so it takes the spot the others leave.")
        #expect(templateReason(facts[1], metrics: metrics, cellCount: 3)
                == "Goes 2nd to stay away from g3, which looks like it.")
    }

    @Test func templateNamesTheSharedColorWhenColorIsTheReason() {
        // y and g3: look-alike 0.75, color part 0.5 × 0.9 = 0.45 > feature part 0.30.
        let colorFacts = facts([0, 1], colors: colorSimilarity)
        #expect(colorFacts[1].decider?.byColor == true)
        #expect(templateReason(colorFacts[1], metrics: metrics, cellCount: 3)
                == "Goes 2nd to stay away from g3, which has the same black tones.")
    }

    @Test func templateAdmitsAStillAlikeNeighbor() {
        // y alone: [y g1 g2 | g3], g3 below looks alike (0.75) and there is no other spot.
        let alike = facts([1])
        #expect(alike[0].decider?.avoided == false)
        #expect(templateReason(alike[0], metrics: metrics, cellCount: 3)
                == "Goes 1st next to g3, which looks like it, but every other spot makes the grid more alike.")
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
