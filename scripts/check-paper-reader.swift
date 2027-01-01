// Read only the four reviewed files with Apple's PDFKit. Keep all test edits
// in memory unless a new directory is requested for the strict reader.
// From the repo root: swift scripts/check-paper-reader.swift [blank PDF folder] [--samples NEW_FOLDER]
import Foundation
import PDFKit

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ reason: String) { description = reason }
}

func require(_ condition: Bool, _ reason: String) throws {
    if !condition { throw Problem(reason) }
}

func decode(_ bytes: Data, pages: Int) throws -> PDFDocument {
    guard let doc = PDFDocument(data: bytes), !doc.isLocked, doc.pageCount == pages else {
        throw Problem("Expected a readable \(pages)-page document")
    }
    return doc
}

func page(_ doc: PDFDocument, _ index: Int) throws -> PDFPage {
    guard let sheet = doc.page(at: index), sheet.document === doc, let text = sheet.string, !text.isEmpty else {
        throw Problem("Could not read page \(index + 1)")
    }
    return sheet
}

struct Review {
    let blanks: URL?
    let samples: URL?

    init(_ arguments: [String]) throws {
        var words = arguments
        let usage = "Run from the repository root with [blank PDF folder] [--samples NEW_FOLDER]"
        if let index = words.firstIndex(of: "--samples") {
            try require(index <= 1 && index + 2 == words.count && !words[index + 1].isEmpty, usage)
            samples = URL(fileURLWithPath: words[index + 1], isDirectory: true)
            words.removeLast(2)
        } else {
            samples = nil
        }
        try require(words.count <= 1 && words.first?.hasPrefix("-") != true, usage)
        blanks = words.first.map { URL(fileURLWithPath: $0, isDirectory: true) }
        if let samples {
            // An existing folder, even if empty, is never an output destination.
            try require(!FileManager.default.fileExists(atPath: samples.path), "Use a new directory for samples")
            try FileManager.default.createDirectory(at: samples, withIntermediateDirectories: false)
        }
    }

    func keep(_ bytes: Data, _ name: String) throws {
        if let samples {
            try bytes.write(to: samples.appendingPathComponent(name), options: .withoutOverwriting)
        }
    }

    func load(_ name: String) throws -> Data {
        let reviewed = URL(fileURLWithPath: "ios/Homer/Paper", isDirectory: true)
        let data = try Data(contentsOf: reviewed.appendingPathComponent(name))
        if let folder = blanks {
            let copy = try Data(contentsOf: folder.appendingPathComponent(name))
            try require(copy == data, "\(name) differs from the public original")
            return copy
        }
        return data
    }
}

func site(_ link: PDFAnnotation) throws -> String {
    guard let url = (link.action as? PDFActionURL)?.url ?? link.url,
        url.scheme == "https", url.host != nil
    else {
        throw Problem("Unreadable web link")
    }
    return url.absoluteString
}

enum Value: Equatable {
    case text(String)
    case mark(Bool)
}

// Keep the reader and its page objects alive together while editing.
struct Worksheet {
    let doc: PDFDocument
    var fields: [String: PDFAnnotation] = [:]
    var sites: [String] = []

    init(_ bytes: Data) throws {
        doc = try decode(bytes, pages: 4)
        for i in 0..<doc.pageCount {
            let sheet = try page(doc, i)
            for annotation in sheet.annotations {
                if annotation.type == "Link" {
                    sites.append(try site(annotation))
                    continue
                }
                guard annotation.type == "Widget", let name = annotation.fieldName,
                    name.hasPrefix("p\(i + 1)_"), fields[name] == nil, annotation.shouldDisplay,
                    annotation.shouldPrint, !annotation.isReadOnly
                else {
                    throw Problem("Unexpected field on page \(i + 1)")
                }
                fields[name] = annotation
            }
        }
        try require(sites.count == 17 && Set(sites).count == 13, "Expected 13 different official links")
        try require(fields.count == 159, "Wrong control count")
        try require(fields.values.allSatisfy { $0.widgetFieldType == .text }, "A non-text field")
        let marks = fields.filter { $0.value.maximumLength == 1 }
        try require(marks.count == 37, "Wrong mark count")
    }

    func read() throws -> [String: Value] {
        try fields.mapValues { widget in
            let value = widget.widgetStringValue ?? ""
            guard widget.maximumLength == 1 else { return .text(value) }
            switch value {
            case "": return .mark(false)
            case "X": return .mark(true)
            default: throw Problem("Expected an X or an unmarked square")
            }
        }
    }

    func enter(_ changes: [String: Value]) throws {
        for (name, value) in changes {
            guard let field = fields[name] else { throw Problem("Missing \(name)") }
            switch value {
            case .text(let text):
                try require(
                    field.widgetFieldType == .text && field.maximumLength >= text.utf16.count, "Cannot fit \(name)")
                field.widgetStringValue = text
            case .mark(let checked):
                try require(field.maximumLength == 1, "\(name) does not take a single mark")
                field.widgetStringValue = checked ? "X" : ""
            }
        }
    }

    func save() throws -> Data {
        guard let data = doc.dataRepresentation() else { throw Problem("No worksheet representation") }
        return data
    }

    func check(_ expected: [String: Value], links: [String]) throws {
        try require(sites.sorted() == links.sorted(), "The links changed")
        let actual = try read()
        for name in expected.keys.sorted() {
            try require(actual[name] == expected[name], "Value changed for \(name)")
        }
        try require(actual.count == expected.count, "Unexpected field after reopen")
    }
}

func checkWorksheet(_ language: String, _ review: Review) throws {
    let es = language == "ES"
    let bytes = try review.load("Homer Seattle - \(language).pdf")
    let sheet = try Worksheet(bytes)
    let empty = try sheet.read()
    let links = sheet.sites
    var initial: [String: Value] = [:]
    for (i, name) in empty.keys.sorted().enumerated() {
        switch empty[name] {
        case .text(""): initial[name] = .text(String(501 + i))
        case .mark(false): initial[name] = .mark(true)
        default: throw Problem("Expected a blank value for \(name)")
        }
    }
    // Record three different money facts and one piece that left but did not arrive.
    initial["p1_carrier"] = .text(es ? "Mudanzas de prueba" : "Example Carrier")
    initial["p1_original"] = .text("1680.00")
    initial["p1_extra"] = .text("2400.00")
    initial["p1_paid"] = .text("300.25")
    initial["p2_tag_3"] = .text("B-003")
    initial["p2_piece_3"] = .text(es ? "Sillón azul" : "Blue chair")
    initial["p2_tag_4"] = .text("B-03")
    initial["p2_piece_4"] = .text(es ? "Libros" : "Books")
    initial["p2_out_3"] = .mark(true)
    initial["p2_in_3"] = .mark(false)
    initial["p2_note_3"] = .text(es ? "Falta" : "Missing")
    initial["p3_A_seller"] = .text("A")
    initial["p3_B_seller"] = .text("B")
    initial["p4_amount"] = .text("321.00")
    initial["p4_repair"] = .text("385.00")
    try sheet.enter(initial)
    let first = try sheet.save()
    let recovered = try Worksheet(first)
    try recovered.check(initial, links: links)

    let changes: [String: Value] = [
        "p1_paid": .text("350.25"),
        "p2_in_3": .mark(true),
        "p2_note_3": .text(es ? "Apareció" : "Found"),
    ]
    try recovered.enter(changes)
    let edited = try recovered.save()
    let second = try Worksheet(edited)
    let changed = initial.merging(changes) { _, new in new }
    try second.check(changed, links: links)

    // The books were checked by mistake. The chair really did arrive.
    // Clear a price at the same time and verify both earlier copies again.
    let corrections: [String: Value] = [
        "p2_in_4": .mark(false),
        "p2_note_4": .text(es ? "Falta" : "Missing"),
        "p4_repair": .text(""),
    ]
    try second.enter(corrections)
    let cleared = try second.save()
    try Worksheet(cleared).check(changed.merging(corrections) { _, new in new }, links: links)
    try Worksheet(edited).check(changed, links: links)
    try Worksheet(first).check(initial, links: links)
    try Worksheet(bytes).check(empty, links: links)
    try review.keep(first, "\(language)-filled.pdf")
    try review.keep(edited, "\(language)-edited.pdf")
    try review.keep(cleared, "\(language)-cleared.pdf")
    print(
        "\(language) · PDFKit recovered 122 text fields, 37 mark fields and 17 links in three saves and the original blank."
    )
}

func checkHousing(_ review: Review) throws {
    let housing = try decode(review.load("Rent help - Seattle and King County.pdf"), pages: 2)
    for i in 0..<2 {
        let sheet = try page(housing, i)
        let heading = i == 0 ? "Rent and housing help" : "Ayuda con el alquiler y la vivienda"
        try require(sheet.string?.contains(heading) == true, "Housing language on side \(i + 1)")
        try require(sheet.annotations.count == 15, "Expected 15 links on each housing page")
        for link in sheet.annotations {
            try require(link.type == "Link", "Unexpected housing annotation")
            _ = try site(link)
        }
    }
    print("Housing · both languages and 30 website links passed")
}

func checkPhone(_ review: Review) throws {
    let doc = try decode(review.load("Moving day - Seattle.pdf"), pages: 16)
    var internalCount = 0
    var externalCount = 0
    for i in 0..<doc.pageCount {
        let sheet = try page(doc, i)
        var pages: [Int] = []
        var websites = 0
        for link in sheet.annotations {
            try require(link.type == "Link", "Unexpected phone annotation")
            if let goto = (link.action as? PDFActionGoTo)?.destination ?? link.destination {
                guard let target = goto.page else { throw Problem("Missing page destination") }
                pages.append(doc.index(for: target))
            } else {
                _ = try site(link)
                websites += 1
            }
        }
        let language = i % 2
        let other = i ^ 1
        var expected = [other]
        var outside = 0
        if i < 2 {
            let title = i == 0 ? "Moving day help" : "Ayuda con la mudanza"
            try require(sheet.string?.contains(title) == true, "Phone menu language")
            expected += Array(stride(from: 2 + language, to: 16, by: 2))
        } else {
            expected.append(language)
            switch i / 2 {
            case 1, 3: expected.append(12 + language)
            case 2, 7: outside = 2
            case 4: expected.append(10 + language)
            case 5: outside = 1
            case 6: expected.append(14 + language)
            default: throw Problem("Unexpected page")
            }
        }
        try require(pages.sorted() == expected.sorted() && websites == outside, "Phone destinations on page \(i + 1)")
        internalCount += pages.count
        externalCount += websites
    }
    print("Phone · \(internalCount) internal destinations and \(externalCount) website links passed")
}

do {
    let review = try Review(Array(CommandLine.arguments.dropFirst()))
    try checkWorksheet("EN", review)
    try checkWorksheet("ES", review)
    try checkHousing(review)
    try checkPhone(review)
    print(
        "Value and link checks only. For saved fonts and streams, run the separate strict reader on --samples output.")
} catch {
    FileHandle.standardError.write(Data("PDFKit check stopped. \(error)\n".utf8))
    exit(1)
}
