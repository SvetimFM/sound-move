import Foundation
import HomerDomain

/// A resident may print generic prompts for use over several days. No
/// record of a filing, selected sender, concern or safety choice travels.
public enum MailPDF {
    @concurrent public static func prepare(spanish: Bool) async throws -> Data {
        let words = MailWords(spanish: spanish)
        let pages: [BlankChecklist] = [
            .init(
                title: words(.paperHeading),
                blocks: [
                    .note(words(.paperIntro)),
                    .heading(words(.post)), .list(MailWords.paperMail.map(words.callAsFunction)),
                    .note(words(.paperHelp)),
                    .heading(words(.records)), .list(MailWords.paperRecords.map(words.callAsFunction)),
                ], writing: words(.paperNotes)),
            .init(
                title: words(.direct),
                blocks: [
                    .note(words(.paperSenderIntro)),
                    .list(MailWords.senders.map(words.callAsFunction)),
                    .note(words(.script)),
                ], writing: words(.paperNotes)),
        ]
        return try BlankChecklist.render(pages, pageLabel: words(.page))
    }
}
