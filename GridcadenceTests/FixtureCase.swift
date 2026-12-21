import Foundation

/// One spike case from `Fixtures/caseNN/caseNN.json`.
struct FixtureCase: Decodable {
    struct Reference: Decodable {
        /// One acceptable order, for first-pick and τ.
        var order: [String]
        var avoid: [AvoidRule]
        var notes: [String: String]
    }

    enum CheckAt: String, Decodable {
        /// Avoid rules hold after every post (default).
        case everyPost
        /// Avoid rules hold only on the grid after the last post.
        case final
    }

    var id: String
    var pinned: Int
    var expectedCells: Int
    var candidates: [String]
    /// Groups of ids (candidates or cells) that are near-duplicates of each other.
    var nearDuplicates: [[String]]
    var checkAt: CheckAt?
    var reference: Reference
    var comment: String?

    var gridScreenshot: URL? { fixtureFile(named: "\(id)-grid") }
    func candidateFile(_ candidate: String) -> URL? { fixtureFile(named: "\(id)-\(candidate)") }
}

private final class BundleToken {}

/// Every file in the test bundle, searched recursively (synchronized folders may or may not keep subfolders).
func fixtureFiles() -> [URL] {
    guard let root = Bundle(for: BundleToken.self).resourceURL,
          let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
    else { return [] }
    return enumerator.compactMap { $0 as? URL }
}

/// The fixture whose filename without extension is `name`.
func fixtureFile(named name: String) -> URL? {
    fixtureFiles().first { $0.deletingPathExtension().lastPathComponent == name }
}

/// All `caseNN.json` files, decoded and sorted by id.
func loadCases() throws -> [FixtureCase] {
    let jsons = fixtureFiles().filter {
        $0.pathExtension == "json" && $0.lastPathComponent.range(of: #"^case\d+\.json$"#, options: .regularExpression) != nil
    }
    return try jsons
        .map { try JSONDecoder().decode(FixtureCase.self, from: Data(contentsOf: $0)) }
        .sorted { $0.id < $1.id }
}
