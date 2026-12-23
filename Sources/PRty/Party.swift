import ImageIO
import SwiftUI

/// The empty list: three raccoons dance in slow motion, each at its own pace. In a pinned list, which stays in view
/// while you work, they stop after about 20 seconds.
struct PartyView: View {
    var isPinned: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var start = Date.now
    @State private var pinnedAt: Date?

    var body: some View {
        let isDark = scheme == .dark
        ZStack(alignment: .topLeading) {
            Floor.ground.applying(Floor.enlarged)
            moving(Floor.twinkle) { frame in
                ZStack { ForEach(Floor.stars.indices, id: \.self) { Floor.stars[$0].look(at: frame) } }
            }
            ForEach(Raccoon.allCases, id: \.self) { raccoon in
                moving(raccoon.dance) { frame in
                    if let picture = raccoon.picture(frame ?? 0, isDark: isDark) {
                        Image(decorative: picture, scale: Raccoon.scale / Floor.pixel)
                    }
                }
                .offset(x: raccoon.x * Floor.pixel, y: Floor.drop(at: raccoon.middle) * Floor.pixel)
            }
        }
        .foregroundStyle(Color(hex: isDark ? 0x666666 : 0x6a6a6a))
        .frame(width: Floor.size.width, height: Floor.size.height, alignment: .topLeading)
        .accessibilityHidden(true)
        .onChange(of: isPinned, initial: true) { pinnedAt = isPinned ? .now : nil }
    }

    /// Shows the frames of a dance, or nil while it rests.
    @ViewBuilder private func moving(_ dance: Dance, @ViewBuilder _ look: @escaping (Int?) -> some View) -> some View {
        if isStill || Motion.isOff {
            look(nil)
        } else {
            let end = dance.end(from: start, pinnedAt: pinnedAt)
            TimelineView(Beat(dance: dance, start: start, end: end)) {
                look(dance.frame(at: $0.date, from: start, until: end))
            }
        }
    }
}

/// Frames that go round and round, each shown for the same time.
struct Dance {
    var frames: Int
    /// How long a frame shows.
    var step: TimeInterval
    /// A pinned list gets the whole rounds that fit in this, so nobody freezes halfway through a move.
    static let whilePinned: TimeInterval = 20

    /// The number of steps in a time. The clock may be a hair early.
    private func steps(in time: TimeInterval) -> Int { Int((time / step + 0.01).rounded(.down)) }

    func date(ofStep count: Int, from start: Date) -> Date { start.addingTimeInterval(Double(count) * step) }

    /// When it stops, or nil when it goes on for as long as the list is open.
    func end(from start: Date, pinnedAt: Date?) -> Date? {
        guard let pinnedAt else { return nil }
        let rounds = steps(in: pinnedAt.timeIntervalSince(start) + Dance.whilePinned) / frames
        return date(ofStep: rounds * frames, from: start)
    }

    /// The frame at a time, or nil from the end on.
    func frame(at now: Date, from start: Date, until end: Date?) -> Int? {
        let count = max(0, steps(in: now.timeIntervalSince(start)))
        if let end, count >= steps(in: end.timeIntervalSince(start)) { return nil }
        return count % frames
    }

    /// When the frames come, from the one that shows now. The last is the end, and after it nothing is drawn again.
    func beats(after now: Date, from start: Date, until end: Date?) -> some Sequence<Date> {
        let last = end.map { steps(in: $0.timeIntervalSince(start)) } ?? .max
        let first = min(last, max(0, steps(in: now.timeIntervalSince(start))))
        return (first...last).lazy.map { date(ofStep: $0, from: start) }
    }
}

private struct Beat: TimelineSchedule {
    var dance: Dance
    var start: Date
    var end: Date?

    func entries(from now: Date, mode: Mode) -> some Sequence<Date> { dance.beats(after: now, from: start, until: end) }
}

/// The dancers, from back to front. The wide one's right arm is behind the tall one, so it is a layer of its own.
/// The drawings are ours. They are only a nod to the GIF in the README.
enum Raccoon: Int, CaseIterable {
    case arm, tall, wide, small

    /// The sheets have a row for each, with its frames side by side.
    private static let frame = CGSize(width: 90, height: 92)
    private static let light = sheet(PackageResources.raccoons_light_png)
    private static let dark = sheet(PackageResources.raccoons_dark_png)

    var dance: Dance { Dance(frames: 48, step: self == .tall ? 0.075 : 0.1) }

    /// Where its frames start, in pixels of the drawing.
    var x: CGFloat {
        switch self {
        case .arm, .wide: 34
        case .tall: 74
        case .small: 117
        }
    }

    /// The middle between its feet, which stand on the ground.
    var middle: CGFloat {
        switch self {
        case .arm, .wide: 83
        case .tall: 116
        case .small: 155
        }
    }

    /// How many times larger the pictures are than the sheets: the pixels of a Retina screen. SwiftUI would smooth
    /// the edges if it had to enlarge them, also with `.interpolation(.none)`.
    @MainActor static var scale: CGFloat { 2 * Floor.pixel }

    @MainActor func picture(_ frame: Int, isDark: Bool) -> CGImage? {
        let size = Raccoon.frame
        let place = CGRect(
            x: CGFloat(frame) * size.width, y: CGFloat(rawValue) * size.height, width: size.width, height: size.height)
        let large = CGRect(x: 0, y: 0, width: size.width * Raccoon.scale, height: size.height * Raccoon.scale)
        guard let small = (isDark ? Raccoon.dark : Raccoon.light)?.cropping(to: place),
            let context = CGContext(
                data: nil, width: Int(large.width), height: Int(large.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .none
        context.draw(small, in: large)
        return context.makeImage()
    }

    private static func sheet(_ png: [UInt8]) -> CGImage? {
        CGImageSourceCreateWithData(Data(png) as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}

/// Where they dance: a low hill with pebbles in it, and stars above. All in pixels of the drawing.
@MainActor
private enum Floor {
    /// How many points a pixel is wide: 1, or 1.5 at the two largest text sizes. Between them it would not be whole
    /// pixels of the screen, and look smudged.
    static var pixel: CGFloat { (Scale.shared.size.factor * 2).rounded() / 2 }
    static var size: CGSize { CGSize(width: 230 * pixel, height: 96 * pixel) }
    static var enlarged: CGAffineTransform { CGAffineTransform(scaleX: pixel, y: pixel) }

    /// How far the ground is below the top of the hill: nothing in the middle, six pixels at both ends.
    static func drop(at x: CGFloat) -> CGFloat {
        let way = (x - 116) / 112
        return (6 * way * way).rounded()
    }

    /// The line follows the slope pixel by pixel. A pebble goes down as a whole.
    static let ground: Path = {
        let line = [4..<75, 78..<106, 108..<122, 125..<161, 163..<225].joined().map(CGFloat.init)
        let pebbles: [(x: CGFloat, y: CGFloat, width: CGFloat)] = [
            (62, 87, 3), (155, 87, 3), (164, 87, 2), (169, 87, 2), (40, 88, 2), (147, 88, 1), (152, 88, 4),
            (22, 90, 1), (30, 90, 5), (42, 90, 1), (63, 90, 3), (214, 90, 1), (217, 90, 1),
        ]
        return drawn(
            line.map { ($0, 84 + drop(at: $0), 1) }
                + pebbles.map { ($0.x, $0.y + drop(at: $0.x + ($0.width / 2).rounded(.down)), $0.width) })
    }()

    /// x, y and width of what is one pixel tall.
    static func drawn(_ lines: [(x: CGFloat, y: CGFloat, width: CGFloat)]) -> Path {
        var path = Path()
        for line in lines {
            path.addRect(
                CGRect(x: line.x, y: line.y, width: line.width, height: 1))
        }
        return path
    }

    static let twinkle = Dance(frames: 20, step: 0.13)

    @MainActor struct Star {
        var path: Path
        /// How many frames it is ahead of the others.
        var ahead: Int

        /// A small one is three pixels wide and tall, a large one seven and nine.
        init(_ x: CGFloat, _ y: CGFloat, isLarge: Bool = false, ahead: Int) {
            // The width of each line, from the top.
            let widths: [CGFloat] = isLarge ? [1, 1, 1, 3, 7, 3, 1, 1, 1] : [1, 3, 1]
            path = Floor.drawn(
                widths.enumerated().map { i, width in
                    (x - (width - 1) / 2, y + CGFloat(i - widths.count / 2), width)
                })
            self.ahead = ahead
        }

        /// It shows, dims, goes out, and comes back the same way. While all rest, it shows.
        func look(at frame: Int?) -> some View {
            let opacity =
                switch frame.map({ ($0 + ahead) % 20 }) ?? 0 {
                case ..<11: 1.0
                case 14..<17: 0.0
                default: 0.35
                }
            return path.applying(Floor.enlarged).opacity(opacity)
        }
    }

    static let stars = [
        Star(12, 20, isLarge: true, ahead: 0), Star(70, 10, ahead: 7),
        Star(150, 8, isLarge: true, ahead: 4), Star(140, 24, ahead: 16), Star(214, 18, isLarge: true, ahead: 10),
        Star(176, 42, ahead: 2),
    ]
}
