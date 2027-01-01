import Foundation
import HomerDomain

/// A short-lived selection, with no name, URL, bookmark or upload permission.
/// The same descriptor checks used by the Share extension run while the
/// security-scoped picker URL is valid. Keep source errors out of UI and logs.
public struct RoomListReader: Sendable {
    public let text: String
    public let format: RoomList.Format

    public init(_ url: URL) throws {
        guard url.isFileURL else { throw RoomListError(.encoding) }
        switch url.pathExtension.lowercased() {
        case "csv": format = .csv
        case "tsv": format = .tsv
        case "txt": format = .auto
        default: throw RoomListError(.encoding)
        }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let bytes: Data
        do {
            bytes = try SharedQueue.CheckedFile(url, cap: RoomList.limit, provider: true).contents()
        } catch ShareError.limit {
            throw RoomListError(.size)
        } catch {
            throw RoomListError(.encoding)
        }
        guard !bytes.isEmpty else { throw RoomListError(.empty) }
        guard !bytes.contains(0) else { throw RoomListError(.encoding) }
        let source = try RoomList.decode(bytes)
        text = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }
}
