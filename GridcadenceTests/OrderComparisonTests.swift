import Testing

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
