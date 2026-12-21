import AppKit
import SwiftUI

/// The app's mark: a pull request, two branches and the arrow that joins them, on a 100-unit grid
/// with y going down. A starter, to be drawn better.
enum Logo {
    /// The color of news, at the notch and in the list.
    static let accent = NSColor(hex: 0xe06a2c)
    private static let node = 10.0

    /// The line from the base branch's top node down to its bottom node, and the one from the PR's node
    /// up and over to the arrow that points at the base.
    private static var lines: CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 28, y: 26 + node))
        path.addLine(to: CGPoint(x: 28, y: 74 - node))
        path.move(to: CGPoint(x: 72, y: 74 - node))
        path.addLine(to: CGPoint(x: 72, y: 40))
        path.addArc(tangent1End: CGPoint(x: 72, y: 26), tangent2End: CGPoint(x: 58, y: 26), radius: 14)
        path.addLine(to: CGPoint(x: 51, y: 26))
        path.move(to: CGPoint(x: 59, y: 17))
        path.addLine(to: CGPoint(x: 50, y: 26))
        path.addLine(to: CGPoint(x: 59, y: 35))
        return path
    }

    /// `accent` fills the PR's node. Without it, the node is a ring like the others.
    static func draw(in context: CGContext, rect: CGRect, ink: NSColor, accent: NSColor?) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / 100, y: rect.height / 100)
        context.setStrokeColor(ink.cgColor)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setLineWidth(7)
        context.addPath(lines)
        context.strokePath()
        func circle(_ x: Double, _ y: Double) -> CGRect { CGRect(x: x - node, y: y - node, width: 2 * node, height: 2 * node) }
        context.strokeEllipse(in: circle(28, 26))
        context.strokeEllipse(in: circle(28, 74))
        if let accent {
            context.setFillColor(accent.cgColor)
            context.fillEllipse(in: circle(72, 74).insetBy(dx: -3.5, dy: -3.5))
        } else {
            context.strokeEllipse(in: circle(72, 74))
        }
        context.restoreGState()
    }

    /// The app's icon: the mark on a dark tile, in Apple's icon grid.
    static func appIcon() -> Data? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0), let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext
        else { return nil }
        context.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil))
        context.clip()
        let colors = [NSColor(hex: 0x3a3a40).cgColor, NSColor(hex: 0x17171a).cgColor] as CFArray
        if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(shade, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
        }
        // A bitmap's y goes up; the mark's goes down.
        context.translateBy(x: 0, y: 1024)
        context.scaleBy(x: 1, y: -1)
        draw(in: context, rect: CGRect(x: 232, y: 232, width: 560, height: 560), ink: .white, accent: accent)
        return bitmap.representation(using: .png, properties: [:])
    }
}

/// The faded mark of the empty list.
struct LogoView: View {
    var size: CGFloat
    var ink: Color

    var body: some View {
        Canvas { context, size in
            context.withCGContext { Logo.draw(in: $0, rect: CGRect(origin: .zero, size: size), ink: NSColor(ink), accent: nil) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension NSColor {
    convenience init(hex: Int) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: Int) { self.init(nsColor: NSColor(hex: hex)) }
}
