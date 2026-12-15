import Testing

/// Checks every fixture case. Passes trivially when there are no cases yet.
struct FixtureCaseTests {
    @Test func casesAreConsistent() throws {
        let cases = try loadCases()
        print("fixture cases:", cases.map(\.id))
        #expect(Set(cases.map(\.id)).count == cases.count, "duplicate case ids")
        for fixture in cases {
            let id = fixture.id
            #expect((0...3).contains(fixture.pinned), "\(id): pinned must be 0–3")
            #expect((1...6).contains(fixture.candidates.count), "\(id): 1–6 candidates")
            #expect(fixture.expectedCells > 0, "\(id): expectedCells")
            #expect(fixture.gridScreenshot != nil, "\(id): \(id)-grid missing")
            for candidate in fixture.candidates {
                #expect(fixture.candidateFile(candidate) != nil, "\(id): \(id)-\(candidate) missing")
            }
            #expect(compare(model: fixture.reference.order, reference: fixture.candidates).valid,
                    "\(id): reference order must be a permutation of candidates")
            #expect(Set(fixture.reference.notes.keys) == Set(fixture.candidates), "\(id): one note per candidate")
        }
    }
}
