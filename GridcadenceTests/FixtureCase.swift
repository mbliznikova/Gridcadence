import Foundation

/// One spike case from `Fixtures/caseNN/caseNN.json`.
struct FixtureCase: Decodable {
    struct Reference: Decodable {
        var order: [String]
        var notes: [String: String]
    }

    var id: String
    var pinned: Int
    var expectedCells: Int
    var candidates: [String]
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
