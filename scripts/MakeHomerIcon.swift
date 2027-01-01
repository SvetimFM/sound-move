import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Original art for the paper house / packing tape symbol. Usage from the
// repo root: swift scripts/MakeHomerIcon.swift [output-directory].
// With a destination, include a small proof sheet outside the asset catalog.
enum Look: String, CaseIterable {
    case paper = "Homer"
    case dusk = "Homer-Dark"
    case tint = "Homer-Tinted"
}
let target = "ios/Homer/Assets.xcassets/AppIcon.appiconset"
let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? target)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let gray = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!

func makeContext(_ width: Int, _ height: Int, _ look: Look) -> CGContext {
    let alpha: CGImageAlphaInfo =
        switch look {
        case .paper: .noneSkipLast
        case .dusk: .premultipliedLast
        case .tint: .none
        }
    let image = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: look == .tint ? gray : rgb, bitmapInfo: alpha.rawValue)!
    image.translateBy(x: 0, y: CGFloat(height))
    image.scaleBy(x: 1, y: -1)
    image.setAllowsAntialiasing(true)
    return image
}

func draw(_ look: Look) -> CGImage {
    let c = makeContext(1024, 1024, look)
    func color(_ light: UInt32, _ dark: UInt32, _ tone: CGFloat) -> CGColor {
        if look == .tint { return CGColor(colorSpace: gray, components: [tone, 1])! }
        let v = look == .dusk ? dark : light
        return CGColor(
            colorSpace: rgb,
            components: [
                CGFloat(v >> 16) / 255, CGFloat(v >> 8 & 255) / 255, CGFloat(v & 255) / 255, 1,
            ])!
    }
    func gradient(_ top: CGColor, _ bottom: CGColor, _ start: CGPoint, _ end: CGPoint) {
        let g = CGGradient(
            colorsSpace: look == .tint ? gray : rgb, colors: [top, bottom] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    func line(_ x: CGFloat, _ y: CGFloat) { c.addLine(to: point(x, y)) }
    func curve(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) {
        c.addQuadCurve(to: point(x, y), control: point(a, b))
    }
    func fill(_ shade: CGColor, _ shape: () -> Void) {
        c.beginPath()
        shape()
        c.closePath()
        c.setFillColor(shade)
        c.fillPath()
    }
    if look != .dusk {
        gradient(color(0x397362, 0, 0.19), color(0x10382F, 0, 0.045), point(130, 0), point(850, 1024))
    }

    // The gable and the carton share a straight horizontal fold. Keep
    // this gap open at icon scale so the two silhouettes read together.
    c.saveGState()
    c.beginPath()
    c.move(to: point(176, 419))
    line(475, 173)
    curve(549, 173, 512, 143)
    line(848, 419)
    curve(835, 458, 881, 458)
    line(189, 458)
    curve(176, 419, 143, 458)
    c.closePath()
    c.clip()
    gradient(color(0xFFFAE9, 0xFFFAE9, 1), color(0xF8E1B6, 0xEDC888, 0.77), point(490, 185), point(530, 458))
    c.restoreGState()

    // Small attic window cut through the gable.
    c.saveGState()
    let ink = color(0x285A4B, 0, 0.105)
    c.setFillColor(ink)
    if look == .dusk { c.setBlendMode(.clear) }
    for x in [461, 520] {
        for y in [303, 362] {
            let r = CGRect(x: x, y: y, width: 43, height: 43)
            c.addPath(CGPath(roundedRect: r, cornerWidth: 7, cornerHeight: 7, transform: nil))
            c.fillPath()
        }
    }
    c.restoreGState()

    // Two flaps and a short length of tape, its cut end left visible.
    c.saveGState()
    c.beginPath()
    c.move(to: point(184, 514))
    curve(204, 494, 184, 494)
    line(820, 494)
    curve(840, 514, 840, 494)
    line(840, 775)
    curve(768, 847, 840, 847)
    line(256, 847)
    curve(184, 775, 184, 847)
    c.closePath()
    c.clip()
    gradient(color(0xFFF9E7, 0xFBF7DF, 0.97), color(0xF6DFBA, 0xEAD3AE, 0.84), point(140, 504), point(488, 897))
    c.saveGState()
    c.clip(to: CGRect(x: 512, y: 490, width: 366, height: 388))
    gradient(color(0xF1D5A5, 0xD8BE91, 0.77), color(0xE2B97F, 0xBB9969, 0.62), point(560, 480), point(813, 885))
    c.restoreGState()
    fill(color(0xB07A40, 0x88673F, 0.39)) {
        c.move(to: point(505, 528))
        line(519, 528)
        line(519, 847)
        line(505, 847)
    }
    let ribbon = color(0xCF592F, 0xFA9565, 0.26)
    fill(ribbon) {
        c.move(to: point(435, 488))
        line(589, 488)
        line(589, 664)
        curve(575, 673, 589, 681)
        line(512, 639)
        line(449, 673)
        curve(435, 664, 435, 681)
        line(435, 488)
    }
    c.restoreGState()
    return c.makeImage()!
}

func write(_ image: CGImage, _ filename: String) {
    let url = folder.appendingPathComponent(filename)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination))
}

let icons = Look.allCases.map { look in
    let icon = draw(look)
    write(icon, look.rawValue + ".png")
    return icon
}

if CommandLine.arguments.count > 1 {
    let sheet = makeContext(966, 455, .paper)
    sheet.setFillColor(CGColor(gray: 0.85, alpha: 1))
    sheet.fill(CGRect(x: 0, y: 0, width: 966, height: 455))
    sheet.interpolationQuality = .high
    for (i, icon) in icons.enumerated() {
        func preview(_ x: Int, _ y: Int, _ size: Int) {
            let rect = CGRect(x: x + 322 * i, y: y, width: size, height: size)
            sheet.saveGState()
            let radius = Double(size) * 0.22
            sheet.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            sheet.clip()
            sheet.setFillColor(CGColor(gray: 0.11, alpha: 1))
            sheet.fill(rect)
            sheet.translateBy(x: rect.minX, y: rect.maxY)
            sheet.scaleBy(x: 1, y: -1)
            sheet.draw(icon, in: CGRect(x: 0, y: 0, width: size, height: size))
            sheet.restoreGState()
        }
        preview(17, 17, 288)
        preview(18, 328, 100)
        preview(140, 349, 60)
        preview(223, 359, 40)
        preview(280, 369, 20)
    }
    write(sheet.makeImage()!, "proof.png")
}
