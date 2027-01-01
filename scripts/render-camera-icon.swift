// The private camera target gets a separate mark. Draw directly at the
// app icon's native size with no image, font, or SF Symbol dependencies.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
precondition(!FileManager.default.fileExists(atPath: destination.path))
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ hex: Int) -> CGColor {
    let rgb = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: rgb + [1])!
}
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
func fill(_ tint: Int, _ points: CGPoint...) {
    context.setFillColor(color(tint))
    context.addLines(between: points)
    context.closePath()
    context.fillPath()
}
context.translateBy(x: 512, y: 512)
context.scaleBy(x: 1, y: -1)
let gradient = CGGradient(colorsSpace: space, colors: [color(0xFFDE96), color(0xE99942)] as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: point(-128, -512), end: point(128, 512),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let forest = 0x163C33
context.setStrokeColor(color(forest))
context.setLineWidth(55)
context.setLineCap(.round)
for _ in 0..<4 {
    context.move(to: point(-345, -207))
    context.addLine(to: point(-345, -270))
    context.addCurve(to: point(-270, -345), control1: point(-345, -315), control2: point(-315, -345))
    context.addLine(to: point(-207, -345))
    context.strokePath()
    context.rotate(by: .pi / 2)
}
fill(0xFFFAE8, point(0, -264), point(241, -141), point(0, -17), point(-241, -141))
fill(0x507462, point(-244, -104), point(-17, 13), point(-17, 285), point(-244, 166))
fill(forest, point(244, -104), point(17, 13), point(17, 285), point(244, 166))
fill(0xD07736, point(-145, -190), point(-85, -221), point(154, -97), point(94, -66))
fill(0xFFCA73, point(94, -27), point(154, -58), point(154, 56), point(124, 46), point(94, 87))
let sink = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(sink, context.makeImage()!, nil)
precondition(CGImageDestinationFinalize(sink))
