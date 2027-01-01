import Foundation

/// Loads the shared `schemas/vectors/*.json` test vectors straight from their location in the
/// repo, the same way the TypeScript tests do (`readFileSync` relative to the test file's own
/// path) - rather than bundling a copy into this Swift package. `schemas/vectors/` is the single
/// source of truth both the TypeScript reference implementation and this Swift port must satisfy
/// (docs/briefs/phase-1b-ios-quote-flow.md).
enum VectorFixtures {
    /// The repo root, computed from this source file's own absolute path: one deletion to strip
    /// the filename itself, then five more to climb out of `ios/Packages/HomerDomain/Tests/
    /// HomerDomainTests/`.
    static func repoRoot(from filePath: String = #filePath) -> URL {
        var url = URL(fileURLWithPath: filePath)
        for _ in 0..<6 {
            url.deleteLastPathComponent()
        }
        return url
    }

    static func load(_ relativePathFromRepoRoot: String) throws -> Data {
        let url = repoRoot().appendingPathComponent(relativePathFromRepoRoot)
        return try Data(contentsOf: url)
    }

    static func decode<T: Decodable>(_ type: T.Type, fromVector name: String) throws -> T {
        let data = try load("schemas/vectors/\(name)")
        return try JSONDecoder().decode(T.self, from: data)
    }
}
