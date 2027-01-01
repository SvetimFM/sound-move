import Foundation
import HomerDomain

/// The only input to the print path is the language. Build a clean copy
/// from the public prompts every time, including every transport option.
public enum OvernightPDF {
    public typealias Word = OvernightWords.Phrase

    @concurrent public static func prepare(spanish: Bool) async throws -> Data {
        try render(spanish: spanish)
    }

    public static func render(spanish: Bool) throws -> Data {
        let words = OvernightWords(spanish: spanish)
        let transport: [Word] =
            OvernightWords.professional + OvernightWords.rental + OvernightWords.selfMove + OvernightWords.container
        let pages: [BlankChecklist] = [
            .init(
                title: words(.title),
                blocks: [
                    .note(words(.paperIntro)),
                    .heading(words(.bag)), .list(OvernightWords.bag.map(words.callAsFunction)),
                    .heading(words(.night)), .list(OvernightWords.night.map(words.callAsFunction)),
                ], writing: words(.paperBackup)),
            .init(
                title: words(.leave),
                blocks: [
                    .heading(words(.paperTransport)), .list(transport.map(words.callAsFunction)),
                    .heading(words(.paperLast)), .list(OvernightWords.leave.map(words.callAsFunction)),
                ], writing: words(.paperRooms)),
        ]
        return try BlankChecklist.render(pages, pageLabel: words(.page))
    }
}
