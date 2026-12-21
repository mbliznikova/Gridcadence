import Testing
@testable import Gridcadence

struct OrderScoringTests {
    @Test func lookAlikeRange() {
        #expect(lookAlike(featureDistance: 0, colorDistance: 0) == 1)
        #expect(lookAlike(featureDistance: 5, colorDistance: 5) == 0)
    }

    @Test func permutationCount() {
        #expect(permutations(of: [1, 2, 3]) == [[1, 2, 3], [1, 3, 2], [2, 1, 3], [2, 3, 1], [3, 1, 2], [3, 2, 1]])
        #expect(permutations(of: Array(0..<6)).count == 720)
    }

    @Test func keepsTheLookAlikeAwayFromItsTwin() {
        // One cell g1, two candidates: x looks like g1, y doesn't. Indices: g1 = 0, x = 1, y = 2.
        let similarity: [[Double]] = [
            [1, 0.9, 0.1],
            [0.9, 1, 0.2],
            [0.1, 0.2, 1],
        ]
        // Posting x first puts it next to g1. Posting y first: [y g1], then [x y g1], x never touches g1.
        let best = bestOrder(candidateCount: 2, cellCount: 1, pinned: 0, similarity: similarity)
        #expect(best.order == [1, 0])
        #expect(abs(best.cost - (0.1 + 0.2 + 0.1)) < 1e-9)
        #expect(orderCost([0, 1], cellCount: 1, pinned: 0, similarity: similarity) > best.cost)
    }

    @Test func pinnedCellsCountAsNeighbors() {
        // Pinned g1 sits above the first post's slot: g1 g2 g3 / post.
        let similarity: [[Double]] = [
            [1, 0, 0, 0.9],
            [0, 1, 0, 0],
            [0, 0, 1, 0],
            [0.9, 0, 0, 1],
        ]
        #expect(orderCost([0], cellCount: 3, pinned: 3, similarity: similarity) == 0.9)
    }
}
