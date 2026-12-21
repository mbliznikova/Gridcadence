import Testing
@testable import Gridcadence

struct GridSimulationTests {
    @Test func postsGoTopLeftAndPushTheGrid() {
        #expect(gridAfterPosting(["a", "b"], cells: ["g1", "g2", "g3"], pinned: 0) == ["b", "a", "g1", "g2", "g3"])
    }

    @Test(arguments: [0, 1, 2, 3])
    func pinnedCellsStayInPlace(pinned: Int) {
        let cells = ["g1", "g2", "g3", "g4"]
        let grid = gridAfterPosting(["a", "b"], cells: cells, pinned: pinned)
        #expect(Array(grid.prefix(pinned)) == Array(cells.prefix(pinned)))
        #expect(Array(grid[pinned..<pinned + 2]) == ["b", "a"])
        #expect(Array(grid.dropFirst(pinned + 2)) == Array(cells.dropFirst(pinned)))
    }

    @Test func neighborsOfOneSlot() {
        // 0 1 2
        // 3 4 5
        // 6
        #expect(neighbors(ofSlot: 0, count: 7).map { [$0.slot] } == [[1], [3]])
        #expect(neighbors(ofSlot: 0, count: 7).map(\.side) == [.right, .below])
        #expect(neighbors(ofSlot: 4, count: 7).map(\.side) == [.left, .right, .above])
        #expect(neighbors(ofSlot: 3, count: 7).map(\.slot) == [4, 0, 6])
    }

    @Test func neighborsOnAThreeColumnGrid() {
        // 0 1 2
        // 3 4
        let pairs = neighborPairs(count: 5).map { [$0.0, $0.1] }
        #expect(pairs == [[0, 1], [0, 3], [1, 2], [1, 4], [3, 4]])
    }
}
