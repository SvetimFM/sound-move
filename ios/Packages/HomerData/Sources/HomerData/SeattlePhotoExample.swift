#if DEBUG
import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import ImageIO
import UniformTypeIdentifiers

extension SeattleDemo {
    /// Generate the same patterned table and optional contrasting scrape
    /// for in-memory tests and the isolated Simulator rehearsal.
    public static func tabletop(marked: Bool, orientation: UInt32 = 1) throws -> Data {
        let width = 864
        let height = 648
        guard
            let draw = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw PhotoReviewError.unreadable }
        func paint(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, opacity: CGFloat = 1) {
            let color = CGColor(red: r, green: g, blue: b, alpha: opacity)
            draw.setFillColor(color)
            draw.setStrokeColor(color)
        }
        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            draw.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        paint(0.92, 0.88, 0.79)
        rect(0, 0, width, height)
        paint(0.74, 0.70, 0.62)
        rect(0, 0, width, 120)
        paint(0.2, 0.12, 0.06)
        rect(68, 0, 46, 158)
        rect(770, 0, 46, 158)
        rect(27, 120, 810, 484)
        paint(0.4, 0.24, 0.13)
        rect(24, 142, 810, 472)
        // Inlaid parquet blocks give the registration check horizontal
        // and vertical landmarks. No external photos or library access.
        for row in 0..<8 {
            for col in 0..<11 {
                let x = 45 + 70 * col
                let y = 162 + 54 * row
                let shade = CGFloat((13 * col * row + col * 7 + row * 3) % 11) / 32
                let light = (row + col).isMultiple(of: 2) ? 0.14 : 0.0
                paint(0.39 + shade + light, 0.21 + shade + light, 0.1 + 0.8 * shade + light)
                rect(x, y, 68, 52)
                paint(0.21, 0.11, 0.05, opacity: 0.25)
                for vein in 0..<4 {
                    if (row + col).isMultiple(of: 2) {
                        rect(x + 9 + 15 * vein, y, 3, 52)
                    } else {
                        rect(x, y + 7 + 12 * vein, 68, 3)
                    }
                }
            }
        }
        paint(0.95, 0.86, 0.61)
        draw.setLineWidth(3.5)
        draw.stroke(CGRect(x: 37, y: 154, width: 785, height: 448))
        paint(0.21, 0.28, 0.23)
        draw.fillEllipse(in: CGRect(x: 101, y: 229, width: 144, height: 144))
        paint(0.47, 0.60, 0.44)
        draw.fillEllipse(in: CGRect(x: 117, y: 245, width: 112, height: 112))
        if marked {
            paint(1, 0.988, 0.946)
            draw.beginPath()
            draw.move(to: CGPoint(x: 663, y: 480))
            draw.addLine(to: CGPoint(x: 704, y: 542))
            draw.addLine(to: CGPoint(x: 713, y: 534))
            draw.addLine(to: CGPoint(x: 760, y: 568))
            draw.addLine(to: CGPoint(x: 712, y: 493))
            draw.addLine(to: CGPoint(x: 698, y: 502))
            draw.closePath()
            draw.fillPath()
        }
        let data = NSMutableData()
        guard let image = draw.makeImage(),
            let output = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw PhotoReviewError.unreadable }
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImageDestinationLossyCompressionQuality: 0.94,
        ]
        CGImageDestinationAddImage(output, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw PhotoReviewError.unreadable }
        return data as Data
    }

    /// Only the empty, fake-sync example just created by the caller.
    /// Its household key must already be available. No network or library.
    public static func addComparisonPhotos(
        move: UUID, store: HouseholdStore, storage: CaptureBlobStore, context: () -> CommandContext
    ) throws {
        guard let board = try store.moveBoard(id: move), board.items.count == 1, let table = board.items.first,
            table.label == "Wooden table", board.stage == .pickup, board.observations.isEmpty,
            board.captures.isEmpty, board.boxes.isEmpty
        else { throw MoveInputError.reference }
        let household = board.move.householdId
        func observe(_ status: MoveConditionRecordedStatus) throws {
            guard let snapshot = try store.moveBoard(id: move), let line = Reconciliation(snapshot).lines.first,
                line.id == table.id
            else { throw MoveInputError.reference }
            var edit = ConditionEdit(ConditionReview(line, on: snapshot))
            edit.select(status)
            let image = try tabletop(marked: status == .unchecked)
            guard
                let media = try Commands.addCapture(
                    householdId: household, homeId: board.move.originHomeId, roomId: table.roomId,
                    moveId: move, mediaType: .jpeg, widthPx: 864, heightPx: 648, byteCount: image.count,
                    sha256: DocumentBlobStore.sha256Hex(image), takenAt: Date(), custodyPoint: status.point,
                    source: .photoLibrary, context: context()
                ).first
            else { throw MoveInputError.invalid }
            try storage.encryptAndSave(plaintext: image, householdId: household, captureId: media.streamId)
            do {
                try store.saveObservation(edit, media: media, context: context())
            } catch {
                try? storage.purgeLocalFile(captureId: media.streamId)
                throw error
            }
        }
        try observe(.loaded)
        try store.saveMoveAction(
            .stage(.delivery), moveID: move, householdID: household, context: context(),
            custody: context())
        try observe(.unchecked)
    }
}
#endif
