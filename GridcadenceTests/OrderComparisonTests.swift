import Testing
@testable import Gridcadence

struct OrderComparisonTests {
    let reference = ["a", "b", "c", "d"]

    @Test func identicalOrder() {
        #expect(compare(model: reference, reference: reference)
                == OrderComparison(valid: true, firstPickMatch: true, exactMatch: true, kendallTau: 1))
    }

    @Test func reversedOrder() {
        let result = compare(model: reference.reversed(), reference: reference)
        #expect(result.valid && !result.firstPickMatch && !result.exactMatch)
        #expect(result.kendallTau == -1)
    }

    @Test func oneSwap() throws {
        let result = compare(model: ["b", "a", "c", "d"], reference: reference)
        #expect(!result.firstPickMatch && !result.exactMatch)
        let tau = try #require(result.kendallTau)
        #expect(abs(tau - 4.0 / 6.0) < 1e-9)
    }

    @Test func singleCandidate() {
        #expect(compare(model: ["a"], reference: ["a"]).kendallTau == 1)
    }

    @Test func nextToStopsAtTheRowEnd() {
        let rule = AvoidRule(photo: "a", target: "g1", relations: [.nextTo])
        // [a g1 …], [b a g1 …], then [c b a | g1 …] puts g1 in the next row.
        #expect(violations(of: [rule], order: ["a", "b", "c"], cellCount: 6, pinned: 0)
                == [Violation(photo: "a", relation: .nextTo, target: "g1", afterPosts: [1, 2])])
    }

    @Test func aboveIsThreeCellsBefore() {
        let rule = AvoidRule(photo: "a", target: "g3", relations: [.above])
        // [a g1 g2 | g3 …]: a sits on g3, and later posts push both together.
        #expect(violations(of: [rule], order: ["a", "b", "c"], cellCount: 6, pinned: 0)
                == [Violation(photo: "a", relation: .above, target: "g3", afterPosts: [1, 2, 3])])
        #expect(violations(of: [rule], order: ["b", "a"], cellCount: 6, pinned: 0).isEmpty)
    }

    @Test func belowAPinnedCell() {
        let rule = AvoidRule(photo: "a", target: "g1", relations: [.below])
        // [g1 g2 g3 | a …]: a sits under the pinned g1 until the next post pushes it.
        #expect(violations(of: [rule], order: ["a", "b"], cellCount: 6, pinned: 3)
                == [Violation(photo: "a", relation: .below, target: "g1", afterPosts: [1])])
    }

    @Test func ruleBetweenPhotosWaitsUntilBothArePosted() {
        let rule = AvoidRule(photo: "a", target: "b", relations: [.nextTo, .above])
        #expect(violations(of: [rule], order: ["a", "c", "b"], cellCount: 3, pinned: 0).isEmpty)
        #expect(violations(of: [rule], order: ["b", "a"], cellCount: 3, pinned: 0)
                == [Violation(photo: "a", relation: .nextTo, target: "b", afterPosts: [2])])
    }

    @Test func finalCheckIgnoresEarlierPosts() {
        let rule = AvoidRule(photo: "a", target: "g1", relations: [.below])
        #expect(violations(of: [rule], order: ["a", "b"], cellCount: 6, pinned: 3, checkAt: .final).isEmpty)
        #expect(violations(of: [rule], order: ["b", "a"], cellCount: 6, pinned: 3, checkAt: .final)
                == [Violation(photo: "a", relation: .below, target: "g1", afterPosts: [2])])
    }

    @Test(arguments: [
        ["a", "b", "c"],           // missing
        ["a", "b", "c", "c"],      // duplicate
        ["a", "b", "c", "d", "e"], // extra
        ["a", "b", "c", "x"],      // unknown
    ])
    func nonPermutationIsInvalid(model: [String]) {
        #expect(compare(model: model, reference: reference)
                == OrderComparison(valid: false, firstPickMatch: false, exactMatch: false, kendallTau: nil))
    }
}
