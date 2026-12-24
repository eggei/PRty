import AppKit
import SwiftUI

/// The logo: a raccoon whose eyes and nose are a pull request, two branches that end in one. It has one color.
/// All of it is on a grid with y going down.
enum Logo {
    /// Reviews: all that waits on you.
    static let orange = NSColor(hex: 0xe06a2c)
    /// Mine: the news on your own PRs.
    static let teal = NSColor(hex: 0x00b4c5)
    /// The dark of the logo and of the app.
    static let black = NSColor(hex: 0x111111)

    /// The part of the grid with the raccoon, and the one with the name behind it.
    static let faceBox = CGRect(x: 50, y: 100, width: 412, height: 336)
    static let box = CGRect(x: 44, y: 100, width: 1146, height: 336)

    private static let head = Path.drawn(
        "M132 138 L208 186 Q256 176 304 186 L380 138 L396 228 L428 298 Q356 400 256 400 Q156 400 84 298 L116 228 Z")
    private static let mask = Path.drawn(
        "M256 226 Q222 194 172 200 Q116 210 90 290 Q124 330 182 328 Q206 328 214 344 Q218 396 256 396 Q294 396 298 344 Q306 328 330 328 Q388 330 422 290 Q396 210 340 200 Q290 194 256 226 Z"
    )
    private static let graph = circles([(182, 262), (330, 262), (256, 352)], radius: 26)
        .union(Path.drawn("M182 262 C182 314 256 300 256 352 C256 300 330 314 330 262").lined(18))

    /// White on dark: the head is filled, and the mask is cut out of it.
    static let faceOnDark = head.union(head.lined(44)).subtracting(mask).union(graph)
    /// Black on light: an outline around the head, so that the face is as large as on dark, and the mask is filled.
    static let faceOnLight = head.lined(80).subtracting(head.union(head.lined(44))).union(mask.subtracting(graph))
    static func face(isDark: Bool) -> Path { isDark ? faceOnDark : faceOnLight }

    /// "PRty", drawn like the logo.
    static let name: Path = {
        let letters = [
            (
                500.0,
                "M116 0H469V465H716C1058 465 1269 668 1269 975C1269 1280 1062 1490 726 1490H116ZM469 744V1204H651C817 1204 903 1115 903 975C903 837 817 744 652 744Z"
            ),
            (
                689.6,
                "M116 0H469V513H661L934 0H1321L1010 569C1175 643 1269 789 1269 995C1269 1299 1062 1490 726 1490H116ZM469 792V1204H651C817 1204 903 1134 903 995C903 856 817 792 652 792Z"
            ),
            (
                882.2,
                "M718 1118H517V1384H168V1118H20V859H168V311C168 98 293 -16 530 -16C596 -16 670 -9 748 13L703 267C684 262 630 255 606 255C543 255 517 283 517 342V859H718Z"
            ),
            (
                990.7,
                "M112 -392C164 -412 248 -426 334 -426C585 -426 707 -299 775 -118L1244 1118H880L701 571C671 476 646 381 623 280C604 381 586 475 557 571L390 1118H22L439 -2L440 -49C445 -140 360 -183 234 -149L190 -137Z"
            ),
        ]
        var all = Path()
        for (x, letter) in letters {
            all.addPath(
                .drawn(letter), transform: CGAffineTransform(a: 0.14648, b: 0, c: 0, d: -0.14648, tx: x, ty: 362))
        }
        return all
    }()

    private static func circles(_ middles: [(Double, Double)], radius: Double) -> Path {
        var path = Path()
        for (x, y) in middles {
            path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
        }
        return path
    }

    /// The app's icon: the raccoon on a black tile, in Apple's icon grid.
    static func appIcon() -> Data? {
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext
        else { return nil }
        func fill(_ path: Path, _ color: NSColor) {
            context.setFillColor(color.cgColor)
            context.addPath(path.cgPath)
            context.fillPath()
        }
        fill(
            Path(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerRadius: 186, style: .circular),
            black)
        // A bitmap's y goes up; the logo's goes down. The middle of the face is at (256, 270).
        let size = 824.0 / 512 * 0.98
        context.translateBy(x: 512, y: 512)
        context.scaleBy(x: size, y: -size)
        context.translateBy(x: -256, y: -270)
        fill(faceOnDark, .white)
        return bitmap.representation(using: .png, properties: [:])
    }
}

/// A part of the logo as a shape. It can reach out of its frame a little, as the outline of the face does.
struct Drawing: Shape {
    var path: Path
    var box: CGRect

    func path(in rect: CGRect) -> Path {
        path.applying(
            CGAffineTransform(translationX: -box.minX, y: -box.minY).concatenating(
                CGAffineTransform(scaleX: rect.width / box.width, y: rect.height / box.height))
        )
        .offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

/// The logo with the name, and the version of the app: at the bottom left of every page. A click opens PRty on GitHub.
struct Brand: View {
    var model: AppModel
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            model.openHome()
        } label: {
            HStack(spacing: 7.pt) {
                LogoView(height: 18.pt)
                Text(AppModel.version).font(.system(size: 12.pt)).monospacedDigit().foregroundStyle(theme.muted)
                    .fixedSize()
            }
            .foregroundStyle(theme.ink).padding(.horizontal, 6.pt).frame(height: 28.pt)
        }
        .look(QuietStyle(reach: Reach(y: 6.pt))).padding(.horizontal, (-6).pt).help("Open PRty on GitHub")
        .accessibilityLabel("PRty on GitHub. Version \(AppModel.version)").accessibilityHint("")
        .accessibilityAddTraits(.isLink).accessibilityRemoveTraits(.isButton)
    }
}

/// The logo with the name.
private struct LogoView: View {
    var height: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Drawing(path: Logo.face(isDark: scheme == .dark), box: Logo.box)
            Drawing(path: Logo.name, box: Logo.box)
        }
        .frame(width: height * Logo.box.width / Logo.box.height, height: height)
    }
}

extension Path {
    /// The area of a line along the path, with round ends and corners.
    fileprivate func lined(_ width: CGFloat) -> Path {
        strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    /// Reads the path of an SVG. Only what the logo has: M, L, H, V, Q, C and Z, all with absolute numbers.
    fileprivate static func drawn(_ text: String) -> Path {
        var path = Path()
        for step in text.matches(of: /([MLHVQCZ])([^MLHVQCZ]*)/) {
            let n = step.2.split(separator: " ").compactMap { Double($0) }
            func point(_ i: Int) -> CGPoint { CGPoint(x: n[i], y: n[i + 1]) }
            switch step.1 {
            case "M": path.move(to: point(0))
            case "L": path.addLine(to: point(0))
            case "H": path.addLine(to: CGPoint(x: n[0], y: path.currentPoint?.y ?? 0))
            case "V": path.addLine(to: CGPoint(x: path.currentPoint?.x ?? 0, y: n[0]))
            case "Q": path.addQuadCurve(to: point(2), control: point(0))
            case "C": path.addCurve(to: point(4), control1: point(0), control2: point(2))
            default: path.closeSubpath()
            }
        }
        return path
    }
}

extension NSColor {
    convenience init(hex: Int) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: Int) { self.init(nsColor: NSColor(hex: hex)) }
}
