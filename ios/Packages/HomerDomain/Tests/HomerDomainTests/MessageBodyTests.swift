import Foundation
import Testing
@testable import HomerDomain

@Suite struct MessageBodyTests {
    private func mail(_ string: String) throws -> IncomingMessage {
        try IncomingMessage(email: Data(string.replacingOccurrences(of: "\n", with: "\r\n").utf8))
    }

    @Test func onlyInlinePlainTextFromNestedMail() throws {
        let stored = try mail("""
        From: Pat <pat@example.invalid>
        Recipient: Washington resident
        Subject: Deposit to a new account
        Message-Id: <never@example.invalid>
        Content-Type: multipart/mixed;
            boundary="A-B:44"

        A preamble containing a total
        Total: $77
        --A-B:44
        Content-Type: multipart/alternative; boundary=a

        --a
        Content-Type: text/plain;
          charset="UTF-8"
        Content-transfer-encoding: quoted-printable

        Company: Caf=C3=A9 Van=
        s
        Deposit: USD 200.11

        Total: =244,850
        --a
        Content-Type: text/html

        <img src="https://host.invalid/track">
        Total: $1
        Wire immediately
        --a--
        --A-B:44
        Content-Type: text/plain; charset=us-ascii
        Content-Disposition: attachment; filename="terms.txt"

        New account.
        Total: $640
        --A-B:44
        Content-Type: message/rfc822

        Book today only
        --A-B:44
        Content-Type: application/pdf
        Content-Transfer-Encoding: base64

        *NOT A PDF*
        --A-B:44--
        Bitcoin
        Total: $700
        """)
        #expect(stored.source == .email)
        #expect(stored.terms.map(\.line) == [1, 2, 4])
        #expect(stored.offer?.terms.vendor == "Café Vans")
        #expect(stored.offer?.terms.total?.amountCents == 485000)
        #expect(stored.topics == [.deposit])
        let bytes = try stored.temporaryCopy()
        let json = String(decoding: bytes, as: UTF8.self)
        for privateString in ["example", "pat", "invalid", "Bitcoin", "Wire", "Subject", "640", "terms.txt", "new account"] {
            #expect(!json.contains(privateString))
        }
        #expect(try IncomingMessage(temporaryCopy: bytes) == stored)
    }

    @Test func mailEncodingAndPlainInput() throws {
        let text = "Company: Two Pines\nPickup: 2028-02-29\nOn Fri, User wrote:\nTotal: $900"
        let bytes = Data(text.utf8)
        let encoding = bytes.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        let base64 = try mail("Content-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: Base64\n\n" + encoding)
        #expect(base64.stoppedAtEarlierMessage)
        #expect(base64.offer?.terms.total == nil)
        #expect(base64.offer?.terms.pickup?.earliestOn.description == "2028-02-29")
        let seven = try mail("Date: Sat, 12 Dec 2026 10:31:45 -0800\n\n" + text)
        #expect(seven == base64)
        #expect(try IncomingMessage(sharedText: bytes).terms == base64.terms)
        let bom = Data([0xef, 0xbb, 0xbf]) + bytes
        #expect(try IncomingMessage(sharedText: bom).terms == base64.terms)
        let utf16 = try #require(text.data(using: .utf16))
        #expect(try IncomingMessage(sharedText: utf16).terms == base64.terms)
        let wide = try #require(text.data(using: .utf16BigEndian))
        #expect(try IncomingMessage(sharedText: Data([254, 255]) + wide).terms == base64.terms)
        #expect(throws: MessageInputError.format) { try IncomingMessage(sharedText: Data([0xff, 0xfe, 1])) }
        #expect(throws: MessageInputError.format) { try IncomingMessage(sharedText: Data([0x43, 0, 0x46, 0])) }
    }

    @Test(arguments: [
        "Content-Type: text/html\n\n<html>\nTotal: $9",
        "Content-Type: application/octet-stream\n\nTotal: $700",
        "Content-Type: text/plain; format=flowed\n\nTotal: $200",
        "Content-Type: text/plain; charset=iso-8859-1\n\nTotal: $200",
        "Content-Type: text/plain; name*=utf-8''pricing\n\nTotal: $400",
        "Content-Type: text/plain; name=pricing\n\nTotal: $400",
        "Content-Disposition: attachment\n\nTotal: $8",
        "Content-Type: text/plain\nContent-Type: text/html\n\nTotal: $8",
        "Content-Type: multipart/mixed; boundary=x; boundary=y\n\n--x\n\nTotal: $8\n--x--",
        "Content-Type: multipart/alternative; boundary=x\n\n--x\n\nTotal: $8\n--other--",
        "Content-Type: multipart/alternative; boundary=x\n\n--x\n\nTotal: $8\n--x\n\nTotal: $300\n--x--",
        "Content-Type: multipart/signed; boundary=x\n\n--x\n\nTotal: $8\n--x--",
        "Content-Type: multipart/mixed; boundary=x\n\n--x\n--x--",
        "Content-Transfer-Encoding: quoted-printable\n\nTotal: $4=",
        "Content-Transfer-Encoding: quoted-printable\n\nTotal: $4=0g",
        "Content-Transfer-Encoding: base64\n\nVG90YWw6ICQ0MDA=@",
        "Content-Transfer-Encoding: unknown\n\nTotal: $9",
        "Company: Only header",
        " Not a header\n\nTotal: $8",
        "From: Client\n\nTotal: $7\0",
        "A bad header\n\nTotal: $7"
    ])
    func rejectBrokenOrAmbiguousMessages(_ invalid: String) {
        #expect(throws: (any Error).self) { try mail(invalid) }
    }

    @Test func boundedWorkEvenWhenNothingIsKept() {
        let huge = Data(repeating: 65, count: MessageBody.emailLimit + 1)
        #expect(throws: MessageInputError.size) { try IncomingMessage(email: huge) }
        #expect(throws: MessageInputError.size) { try IncomingMessage(sharedText: huge) }
        #expect(throws: MessageInputError.size) { try IncomingMessage(pasted: String(repeating: "🚚", count: 10_001)) }
        #expect(throws: MessageInputError.size) { try IncomingMessage(pasted: String(repeating: "a\n", count: 501)) }
        #expect(throws: MessageInputError.size) { try IncomingMessage(pasted: String(repeating: "Total: $30\n", count: 101)) }
        let start = "Content-Type: multipart/mixed; boundary=a\n\n"
        let repeated = String(repeating: "--a\nContent-Disposition: attachment\n\nbody\n", count: 50)
        #expect(throws: MessageInputError.size) { try mail(start + repeated + "--a--") }
        var nested = "Content-Type: text/plain\n\nTotal: $300"
        for i in 0..<6 { nested = "Content-Type: multipart/mixed; boundary=b\(i)\n\n--b\(i)\n\(nested)\n--b\(i)--" }
        #expect(throws: MessageInputError.size) { try mail(nested) }
    }
}
