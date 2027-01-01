import Foundation

@testable import HomerDomain

/// Loads `Fixtures/CapturedRoomMirror/*.json` straight off disk (mirrors `VectorFixtureLoading`'s
/// own pattern), rather than through an SPM resource bundle - these fixtures are local to this
/// test target, not shared with the TypeScript side the way `schemas/vectors/` is, so there is no
/// `schemas/fixtures/<TypeName>/` home for them (`CapturedRoomMirror` is a hand-written mirror
/// type, never a generated contract - docs/briefs/roomplan-1-capture-per-room.md).
enum CapturedRoomMirrorFixtures {
    static func load(_ name: String) throws -> CapturedRoomMirror {
        var url = URL(fileURLWithPath: #filePath)
        url.deleteLastPathComponent() // this file's own name
        url = url
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("CapturedRoomMirror")
            .appendingPathComponent(name)
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(CapturedRoomMirror.self, from: data)
    }
}
