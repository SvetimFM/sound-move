// Local preflight for the specific portrait PNG set in docs/release/submission.md.
// Read-only. Produces relative slots and digests, never images or paths.
// Run with swift scripts/check-store-screens.swift ../private-screens
import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import ImageIO
import zlib

private let slots = [
    "iphone": [[1206, 2622], [1179, 2556]],
    "iphone-large": [[1320, 2868], [1290, 2796], [1260, 2736]],
    "ipad": [[2064, 2752], [2048, 2732]],
]

private struct Hold: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

private func check(_ condition: Bool, _ why: String) throws {
    if !condition { throw Hold(why) }
}

private func digest(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
}

private func members(_ url: URL) throws -> Set<String> {
    let kind = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
    try check(kind.isDirectory == true && kind.isSymbolicLink == false, "Use an ordinary folder.")
    return Set(try FileManager.default.contentsOfDirectory(atPath: url.path)).subtracting([".DS_Store"])
}

private func readPNG(_ url: URL) throws -> Data {
    let fd = url.withUnsafeFileSystemRepresentation { name in
        guard let name else { return Int32(-1) }
        return open(name, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
    }
    try check(fd >= 0, "Use a local file without a link.")
    let input = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? input.close() }
    var info = stat()
    try check(fstat(fd, &info) == 0 && (info.st_mode & S_IFMT) == S_IFREG, "Expected a regular file.")
    try check((1...32_000_000).contains(info.st_size), "Expected a PNG up to 32 MB.")
    let size = Int(info.st_size)
    guard let bytes = try input.read(upToCount: size + 1), bytes.count == size else {
        throw Hold("File changed during review.")
    }
    return bytes
}

private struct Frame {
    let size: [Int]
    let pixels: String
    let file: String
}

private func inspect(_ data: Data, accepted: [[Int]]) throws -> Frame {
    try check(data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]), "Expected a PNG.")
    var offset = 8
    var dimensions = [Int]()
    var header = Set<String>()
    var stream = Data()
    var complete = false

    func number(_ at: Int) -> Int {
        data[at..<(at + 4)].reduce(0) { ($0 << 8) + Int($1) }
    }
    while offset + 12 <= data.count, !complete {
        let n = number(offset)
        let start = offset + 8, end = start + n
        try check(end + 4 <= data.count, "Incomplete PNG chunk.")
        let chunk = String(decoding: data[(offset + 4)..<start], as: UTF8.self)
        let crc = data.withUnsafeBytes { raw in
            crc32(0, raw.bindMemory(to: UInt8.self).baseAddress?.advanced(by: offset + 4), uInt(n + 4))
        }
        try check(Int(crc) == number(end), "Damaged PNG chunk.")
        try check(chunk == "IHDR" || !dimensions.isEmpty, "Missing header.")
        if chunk != "IDAT" && chunk != "IEND" {
            try check(stream.isEmpty && header.insert(chunk).inserted, "Unexpected or repeated header.")
        }
        switch chunk {
        case "IHDR":
            try check(offset == 8 && n == 13, "Unexpected header.")
            dimensions = [number(start), number(start + 4)]
            try check(accepted.contains(dimensions), "Check display size and portrait orientation.")
            try check(data[(start + 8)..<end].elementsEqual([8, 2, 0, 0, 0]),
                      "Use non-interlaced, opaque 8-bit RGB without an alpha channel.")
        case "sRGB":
            try check(n == 1 && data[start] <= 3, "Unexpected color setting.")
        case "gAMA":
            try check(n == 4 && number(start) == 45455, "Check sRGB gamma.")
        case "cHRM":
            let primaries = [31270, 32900, 64000, 33000, 30000, 60000, 15000, 6000]
            try check(n == 32 && (0..<8).map { number(start + 4 * $0) } == primaries, "Check sRGB primaries.")
        case "pHYs":
            try check(n == 9 && number(start) > 0 && number(start) == number(start + 4)
                && data[start + 8] <= 1, "Check square pixels.")
        case "IDAT":
            try check(n > 0, "Empty image chunk.")
            stream.append(data[start..<end])
        case "IEND":
            try check(n == 0 && !stream.isEmpty, "Missing image data.")
            complete = true
        default:
            throw Hold("Remove metadata, profiles, transparency or extra frames. Use an sRGB export.")
        }
        offset = end + 4
    }
    try check(complete && offset == data.count, "Missing end marker or extra data.")
    let w = dimensions[0], h = dimensions[1], stride = 1 + w * 3
    try validateCompressedRows(stream, stride: stride, rows: h)
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          CGImageSourceGetCount(source) == 1,
          let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
          image.width == w && image.height == h,
          CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
          let provider = image.dataProvider, let pixels = provider.data,
          CFDataGetLength(pixels) == image.bytesPerRow * h
    else { throw Hold("The system could not read every pixel.") }
    return Frame(size: dimensions, pixels: digest(pixels as Data), file: digest(data))
}

/// Reject a truncated file, an extra compressed payload and incorrect
/// scanline dimensions even if a tolerant display reader would show it.
private func validateCompressedRows(_ data: Data, stride: Int, rows: Int) throws {
    let expected = stride * rows
    var output = Data(count: expected + 1)
    var written = uLongf(output.count), used = uLong(data.count)
    let code = output.withUnsafeMutableBytes { dest in
        data.withUnsafeBytes { src in
            uncompress2(dest.bindMemory(to: Bytef.self).baseAddress, &written,
                        src.bindMemory(to: Bytef.self).baseAddress, &used)
        }
    }
    try check(code == Z_OK && written == expected && used == data.count, "Check compressed row data.")
    try check((0..<rows).allSatisfy { output[$0 * stride] <= 4 }, "Unexpected PNG row filter.")
}

private func inspectSet(_ directory: URL) throws -> [String: String] {
    let supplied = try members(directory)
    try check(supplied.isSubset(of: Set(slots.keys)) && supplied.isSuperset(of: ["iphone", "ipad"]),
              "Supply only iphone, ipad and the optional iphone-large folders.")
    var seen = Set<String>()
    var files = [String: String]()
    for group in supplied.sorted() {
        let folder = directory.appendingPathComponent(group)
        let names = try members(folder)
        try check((1...10).contains(names.count), "\(group) needs 1 to 10 images.")
        let wanted = (1...names.count).map { String(format: "%02d.png", $0) }
        try check(Set(wanted) == names, "\(group) needs only consecutive names from 01.png.")
        var choices = slots[group] ?? []
        for name in wanted {
            let key = "\(group)/\(name)"
            do {
                let frame = try autoreleasepool {
                    try inspect(readPNG(folder.appendingPathComponent(name)), accepted: choices)
                }
                try check(seen.insert(frame.pixels).inserted, "Duplicate frame.")
                choices = [frame.size]
                files[key] = frame.file
            } catch let error as Hold { throw Hold("\(key)  \(error.message)") }
        }
    }
    return files
}

do {
    try check(CommandLine.arguments.count == 2, "Supply one private screenshot folder.")
    let result = try inspectSet(URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
    var output = try JSONEncoder().encode(result)
    output.append(10)
    FileHandle.standardOutput.write(output)
} catch {
    let message = (error as? Hold)?.message ?? "Check local screenshot file access."
    FileHandle.standardError.write(Data("HOLD  \(message)\n".utf8))
    exit(1)
}
