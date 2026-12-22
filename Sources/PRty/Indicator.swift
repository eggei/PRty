import AppKit
import PRtyCore
import SwiftUI

/// What stands at the notch and in the menu bar: the raccoon, a number beside it, and a line under it in the colors of the tabs that wait.
struct Indicator {
    /// Orange for Reviews, teal for Mine, half and half for both, and no line when all is quiet.
    var tabs: Set<AppModel.Tab> = []
    var mark: String?
    /// The number is old, or there is none yet.
    var isDim = false
    static let dimmed = 0.5

    static let face = CGSize(width: 22, height: 18)
    /// The raccoon moves up for the line, so both together stand in the middle.
    private var lift: CGFloat { tabs.isEmpty ? 0 : 1.5 }

    /// The raccoon in a frame of 24 x 22 pt, which has room for the line and the outline.
    static let size = CGSize(width: 24, height: 22)

    func draw(in context: CGContext, ink: NSColor, isDark: Bool) {
        let box = Logo.faceBox
        context.saveGState()
        context.translateBy(
            x: (Indicator.size.width - Indicator.face.width) / 2,
            y: (Indicator.size.height - Indicator.face.height) / 2 - lift)
        context.scaleBy(x: Indicator.face.width / box.width, y: Indicator.face.height / box.height)
        context.translateBy(x: -box.minX, y: -box.minY)
        func fill(_ path: Path, _ color: NSColor) {
            context.setFillColor(color.cgColor)
            context.addPath(path.cgPath)
            context.fillPath()
        }
        func line(_ x: Double, _ width: Double, _ color: NSColor) {
            fill(
                Path(roundedRect: CGRect(x: x, y: 459, width: width, height: 42), cornerRadius: 21, style: .circular),
                color)
        }
        fill(Logo.face(isDark: isDark), ink)
        switch (tabs.contains(.reviews), tabs.contains(.mine)) {
        case (true, true):
            line(106, 136, Logo.orange)
            line(270, 136, Logo.teal)
        case (true, false): line(106, 300, Logo.orange)
        case (false, true): line(106, 300, Logo.teal)
        case (false, false): break
        }
        context.restoreGState()
    }

    /// For the menu bar. The raccoon follows the color of the bar.
    var image: NSImage {
        let image = NSImage(size: Indicator.size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(
                in: context, ink: .labelColor,
                isDark: NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
            return true
        }
        image.cacheMode = .never
        return image
    }
}

extension AppModel {
    var indicator: Indicator {
        if isSignedOut { return Indicator(mark: "!") }
        let mark = board.count > 0 ? "\(board.count)" : nil
        // What waits can be done by now, so an old number has no color.
        return isStale || isFirstCheck
            ? Indicator(mark: mark, isDim: true) : Indicator(tabs: board.tabsWaiting, mark: mark)
    }
}

/// The black tab that makes the notch wider on the left, with the raccoon and the number.
struct PillView: View {
    var indicator: Indicator
    var height: CGFloat

    /// How much wider it makes the notch.
    static func wing(_ mark: String?) -> CGFloat { mark.map { 51 + 9 * CGFloat($0.count) } ?? 46 }

    var body: some View {
        HStack(spacing: 3) {
            Canvas { context, _ in context.withCGContext { indicator.draw(in: $0, ink: .white, isDark: true) } }
                .frame(width: Indicator.size.width, height: Indicator.size.height)
            if let mark = indicator.mark {
                Text(mark).font(.system(size: 14, weight: .bold)).monospacedDigit().fixedSize().rolls(Int(mark) ?? 0)
            }
        }
        .foregroundStyle(.white).opacity(indicator.isDim ? Indicator.dimmed : 1)
        .padding(.leading, 11).frame(width: PillView.wing(indicator.mark), height: height, alignment: .leading)
    }
}
