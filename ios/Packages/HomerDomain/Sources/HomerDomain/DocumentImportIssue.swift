import Foundation

/// Display only these outcomes at the provider boundary. An underlying
/// exception might include the person's name, a URL or part of a PDF.
public enum DocumentImportIssue: Error, LocalizedError, Equatable, Sendable {
    case changed, busy, key, source, recovery, storage, noRecord
    case read(DocumentQuarantineCardBuilder.Reason, held: Bool)

    public var errorDescription: String? {
        switch self {
        case .changed:
            "The move or household changed. Return to the move you want and review the PDF again."
        case .busy:
            "This PDF is already being checked. Wait for that to finish, then check the move."
        case .key:
            "Homer can’t open this household’s protected files right now. Check your household and unlock this device. Keep your original."
        case .source:
            "Homer couldn’t read that copy. Reopen the original and select or share the PDF again. You can also enter the terms by hand."
        case .recovery:
            "A record exists for this PDF, but Homer couldn’t verify its local copy. Keep your original and open Offline files on this move."
        case .storage:
            "Homer couldn’t confirm the save. Check the move and this device’s storage. Keep the original or enter terms by hand."
        case .noRecord:
            "Homer couldn’t update the import warning. Check your move and available storage, then select the PDF again."
        case .read(let reason, let held):
            reason.explanation
                + (reason.canRetry && held
                    ? " In Movers & agreements, choose Allow another try before reopening the PDF." : "")
        }
    }
}

public struct DocumentImportReceipt: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case kept, restored, alreadyHere
    }
    public let id: UUID
    public let status: Status
    public let checkInbox: Bool

    public init(id: UUID, status: Status, checkInbox: Bool) {
        self.id = id
        self.status = status
        self.checkInbox = checkInbox
    }

    public var message: String {
        let outcome: String =
            switch status {
            case .kept: "PDF kept in Movers & agreements."
            case .restored: "The saved PDF is available on this device again."
            case .alreadyHere: "This move already has a copy on this device."
            }
        return outcome + (checkInbox ? " Reopen Shared items to check the pending copy." : "")
    }
}
