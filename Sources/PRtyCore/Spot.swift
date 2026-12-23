import Foundation

// On Linux, Foundation has all of it.
#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// Where the list stands once it was dragged away from the notch, and how tall it can be there.
/// The coordinates are those of AppKit: y goes up, and one space holds all screens.
public struct Spot: Equatable, Sendable {
    /// Top left.
    public var corner: CGPoint
    /// From there down to the end of the screen.
    public var height: CGFloat

    /// The line with the tabs. You hold the list there.
    static let header: CGFloat = 50
    /// Header, footer, a banner and a row fit in it, at the standard text size.
    public static let least: CGFloat = 220
    /// How much of the width stays on the screen.
    static let grip: CGFloat = 120
    /// Below the list, so you see that it ends.
    static let gap: CGFloat = 8

    /// The nearest spot to `corner` where you can still take hold of the list. `screens` are without menu bar and Dock.
    /// `scale` is 1.6 for a text size of 160 %.
    public init(_ corner: CGPoint, width: CGFloat, scale: CGFloat = 1, on screens: [CGRect]) {
        let least = Spot.least * scale
        let nearest =
            screens.map { Spot.clamp(corner, width, least, to: $0) }.min { Spot.way(corner, $0) < Spot.way(corner, $1) }
            ?? corner
        self.corner = nearest
        // Where two screens meet, the one with more of the header counts.
        let line = Spot.header * scale
        let header = CGRect(x: nearest.x, y: nearest.y - line, width: width, height: line)
        let screen = screens.filter { Spot.clamp(nearest, width, least, to: $0) == nearest }.max {
            Spot.area($0.intersection(header)) < Spot.area($1.intersection(header))
        }
        height = max(least, nearest.y - (screen?.minY ?? nearest.y) - Spot.gap)
    }

    private static func clamp(_ corner: CGPoint, _ width: CGFloat, _ least: CGFloat, to screen: CGRect) -> CGPoint {
        // On a screen too small for both, the top counts.
        CGPoint(
            x: min(max(corner.x, screen.minX + grip - width), screen.maxX - grip),
            y: min(max(corner.y, screen.minY + gap + least), screen.maxY))
    }

    private static func way(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)
    }
    private static func area(_ part: CGRect) -> CGFloat { part.isNull ? 0 : part.width * part.height }
}

/// Where the list hangs that you did not move: centered under the notch or the icon as they were when it opened.
/// They get wider and narrower with their number, and the list must not slide away under the pointer.
public struct Hang: Equatable, Sendable {
    /// The left edge of the list.
    public let x: CGFloat
    private let screen: CGRect
    private let isAtNotch: Bool
    private let width: CGFloat

    public init(under anchor: CGRect, isAtNotch: Bool, width: CGFloat, on screen: CGRect) {
        x = min(max(anchor.midX - width / 2, screen.minX + 8), screen.maxX - width - 8).rounded()
        (self.screen, self.isAtNotch, self.width) = (screen, isAtNotch, width)
    }

    /// `old` while the list hangs at the same thing on the same screen, whatever the width of that is by now.
    /// Another text size makes the list itself wider, so it is centered again.
    public func keeping(_ old: Hang?) -> Hang {
        guard let old, old.screen == screen, old.isAtNotch == isAtNotch, old.width == width else { return self }
        return old
    }
}
