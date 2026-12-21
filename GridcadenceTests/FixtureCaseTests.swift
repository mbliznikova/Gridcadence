import Testing

/// Checks every fixture case. Passes trivially when there are no cases yet.
struct FixtureCaseTests {
    @Test func casesAreConsistent() throws {
        let cases = try loadCases()
        #expect(Set(cases.map(\.id)).count == cases.count, "duplicate case ids")
        for fixture in cases {
            let id = fixture.id
            #expect((0...3).contains(fixture.pinned), "\(id): pinned must be 0–3")
            #expect((1...6).contains(fixture.candidates.count), "\(id): 1–6 candidates")
            #expect(fixture.expectedCells >= fixture.pinned, "\(id): expectedCells")
            #expect(fixture.gridScreenshot != nil, "\(id): \(id)-grid missing")
            for candidate in fixture.candidates {
                #expect(fixture.candidateFile(candidate) != nil, "\(id): \(id)-\(candidate) missing")
            }
            #expect(compare(model: fixture.reference.order, reference: fixture.candidates).valid,
                    "\(id): reference order must be a permutation of candidates")
            #expect(Set(fixture.reference.notes.keys) == Set(fixture.candidates), "\(id): one note per candidate")

            let cells = Set((0..<fixture.expectedCells).map { "g\($0 + 1)" })
            let known = cells.union(fixture.candidates)
            for rule in fixture.reference.avoid {
                #expect(fixture.candidates.contains(rule.photo), "\(id): avoid photo \(rule.photo) isn't a candidate")
                #expect(known.contains(rule.target), "\(id): avoid target \(rule.target) unknown")
            }
            for group in fixture.nearDuplicates {
                #expect(group.count >= 2 && group.allSatisfy(known.contains), "\(id): near-duplicates \(group)")
            }
            let broken = violations(of: fixture.reference.avoid, order: fixture.reference.order,
                                    cellCount: fixture.expectedCells, pinned: fixture.pinned,
                                    checkAt: fixture.checkAt ?? .everyPost)
            #expect(broken.isEmpty, "\(id): reference order breaks its own rules: \(broken)")
        }
    }
}
