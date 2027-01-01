import Foundation

/// Shared positions describe the fraction of each original image. They do
/// not deform one picture to fit the other, even when their shapes differ.
public enum InspectionArea: Int, Identifiable, CaseIterable, Sendable {
    case topLeft, topMiddle, topRight, middleLeft, center, middleRight, bottomLeft, bottomMiddle, bottomRight
    public var id: Self { self }

    public var label: String {
        switch self {
        case .topLeft: "Top left"
        case .topMiddle: "Top center"
        case .topRight: "Top right"
        case .middleLeft: "Middle left"
        case .center: "Center"
        case .middleRight: "Middle right"
        case .bottomLeft: "Bottom left"
        case .bottomMiddle: "Bottom center"
        case .bottomRight: "Bottom right"
        }
    }
    var x: Double { (Double(rawValue % 3) + 0.5) / 3 }
    var y: Double { (Double(rawValue / 3) + 0.5) / 3 }
}

public enum InspectionZoom: Int, CaseIterable, Identifiable, Sendable {
    case whole = 1
    case close = 2
    case third = 3
    case fine = 6
    public var id: Self { self }
    public var label: String { self == .whole ? "Whole" : "\(rawValue)×" }
}

public struct InspectionFocus: Equatable, Sendable {
    public struct Crop: Equatable, Sendable {
        public let left, top, width, height: Int
    }
    public var zoom = InspectionZoom.whole
    private var x = 0.5
    private var y = 0.5
    public init() {}

    public var area: InspectionArea {
        let col = min(2, Int(x * 3))
        let row = min(2, Int(y * 3))
        return InspectionArea(rawValue: 3 * row + col) ?? .center
    }
    public var label: String {
        zoom == .whole ? "Whole photo" : "\(area.label) · \(zoom.label)"
    }

    public mutating func select(_ area: InspectionArea) {
        x = area.x
        y = area.y
        zoom = .third
    }
    public mutating func reset() { self = Self() }

    private var fraction: Double { 1.0 / Double(zoom.rawValue) }
    private func origin(_ center: Double) -> Double {
        min(1 - fraction, max(0, center - fraction / 2))
    }

    /// A tap is relative to the already-visible crop. Ignore gestures
    /// outside the image. Each tap magnifies the chosen location.
    public mutating func tap(x withinX: Double, y withinY: Double) {
        guard (0...1).contains(withinX), (0...1).contains(withinY) else { return }
        x = min(1, origin(x) + withinX * fraction)
        y = min(1, origin(y) + withinY * fraction)
        switch zoom {
        case .whole: zoom = .close
        case .close: zoom = .third
        case .third, .fine: zoom = .fine
        }
    }

    /// For keyboard and accessibility users, as well as a wet or
    /// gloved hand. Clamp at each edge.
    public enum Direction: CaseIterable, Sendable, Hashable {
        case up, left, right, down
        public var label: String {
            switch self {
            case .up: "Up"
            case .left: "Left"
            case .right: "Right"
            case .down: "Down"
            }
        }
    }
    public func canMove(_ direction: Direction) -> Bool {
        guard zoom != .whole else { return false }
        switch direction {
        case .left: return origin(x) > 1e-8
        case .up: return origin(y) > 1e-8
        case .right: return origin(x) + fraction < 1 - 1e-8
        case .down: return origin(y) + fraction < 1 - 1e-8
        }
    }
    public mutating func move(_ direction: Direction) {
        guard canMove(direction) else { return }
        func shifted(_ value: Double, _ by: Double) -> Double {
            min(1 - fraction / 2, max(fraction / 2, origin(value) + fraction * (0.5 + by)))
        }
        switch direction {
        case .left: x = shifted(x, -0.5)
        case .right: x = shifted(x, 0.5)
        case .up: y = shifted(y, -0.5)
        case .down: y = shifted(y, 0.5)
        }
    }

    /// Round the outside edges outward so no strip disappears between
    /// two neighboring crops, even with odd numbers of pixels.
    public func crop(width: Int, height: Int) -> Crop? {
        guard (1...65_536).contains(width), (1...65_536).contains(height) else { return nil }
        func axis(_ center: Double, _ size: Int) -> (Int, Int) {
            let start = origin(center)
            let first = max(0, Int(floor(start * Double(size) + 1e-8)))
            let last = min(size, Int(ceil((start + fraction) * Double(size) - 1e-8)))
            return (first, max(1, last - first))
        }
        let (left, w) = axis(x, width)
        let (top, h) = axis(y, height)
        return Crop(left: left, top: top, width: w, height: h)
    }
}
