import Foundation
import HomerContracts

public enum PhoneListError: LocalizedError, Equatable, Sendable {
    case empty, size, confirmation, changed, unavailable, format, moveFile, listFile, protect, match, password, unlock
    case mismatch, unreadable, save

    public var errorDescription: String? {
        switch self {
        case .empty: "Choose at least one line for this list."
        case .size: "Choose fewer lines or one room at a time. Each list can hold up to 300 rows and 128 KB."
        case .confirmation: "Check the lines and names for this copy before setting a password."
        case .changed: "Your inventory or household changed. Close this sheet and review the current list."
        case .unavailable: "Choose one protected list in Files. Check that the file is available on this device."
        case .format: "Choose a complete protected list saved by Homer. The list inside can be up to 128 KB."
        case .moveFile: "This looks like a whole move. Use Open a Homer Seattle copy in Your moves."
        case .listFile: "This is a list of belongings. Open a move and use \(MoveDestination.rooms.label) → Bring in a list."
        case .protect: "Couldn’t protect this list. Nothing was saved. Try again."
        case .match: "The passwords don’t match. Enter the same password twice."
        case .password: "Use 15 to 256 characters on one line, including a visible character."
        case .unlock: "Couldn’t open this list. Check the password and the file."
        case .mismatch: "This file doesn’t match the list just prepared. Choose the file you saved or save it again."
        case .save: "Files couldn’t save the list. Choose a different location and try again."
        case .unreadable: "Couldn’t check the saved file here. Choose it in Files to try again."
        }
    }
}

/// The protected list has a distinct authenticated label and a closed, much
/// smaller vocabulary than a move. Opening it never creates a move or checks
/// off an item. Only reviewed rows go to the existing room list transaction.
public enum PhoneListFile {
    public static let format = "homer.seattle/list/1"
    public static let wrappedLimit = 176 * 1024
    private static let header = "Room,Item,Quantity,Type,Plan,Fragile\n"

    public static func inspect(_ data: Data) throws -> SeattleProtectedList {
        guard !data.isEmpty, data.count <= wrappedLimit, String(data: data, encoding: .utf8) != nil else {
            throw PhoneListError.format
        }
        do {
            try SeattleFile.checkKeys(data)
            guard let fields = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let tag = fields["format"] as? String
            else { throw PhoneListError.format }
            if tag == SeattleFile.protectedFormat
                || tag.range(of: #"^homer[.]seattle/[0-9]+$"#, options: .regularExpression) != nil
            {
                throw PhoneListError.moveFile
            }
            guard tag == format, fields.count == 4 else { throw PhoneListError.format }
            let value = try HomerJSON.decoder.decode(SeattleProtectedList.self, from: data)
            try value.validate()
            return value
        } catch PhoneListError.moveFile { throw PhoneListError.moveFile } catch { throw PhoneListError.format }
    }

    static func line(_ row: RoomListRow) -> String {
        func quote(_ name: String) -> String {
            "\"" + name.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return [
            quote(row.room), quote(row.label), String(row.quantity), row.type.rawValue,
            row.disposition.rawValue, row.fragile ? "yes" : "no",
        ].joined(separator: ",") + "\n"
    }

    static var headerLength: Int { header.utf8.count }

    static func data(_ rows: [RoomListRow]) throws -> Data {
        guard !rows.isEmpty else { throw PhoneListError.empty }
        guard rows.count <= RoomList.maxRows else { throw PhoneListError.size }
        let bytes = Data((header + rows.map(line).joined()).utf8)
        guard bytes.count <= RoomList.limit else { throw PhoneListError.size }
        return bytes
    }

    /// Compare actual bytes. A tolerant CSV reader can otherwise fill in a
    /// missing count, accept an extra blank line or change the written name.
    public static func read(_ bytes: Data) throws -> [RoomListRow] {
        do {
            let rows = try RoomList.parse(RoomList.decode(bytes), format: .csv)
            guard try data(rows) == bytes else { throw PhoneListError.format }
            return rows
        } catch { throw PhoneListError.format }
    }
}
