import SwiftUI

/// The look of the logo: flat, black on white or white on black. The two colors are those of the tabs: orange is Reviews, teal is Mine.
struct Theme {
    var ink, muted, line, background, selected, key, keyLine, good, bad, rail, dash, on, off, bone, ring, button, note,
        goodNews, badNews, goodTint, badTint, calmTint, calm, track, thumb: Color
    /// A button under the pointer.
    var hover: Color
    /// What is new, in words and as a dot: orange, and teal on Mine. As words the color is darker or lighter, to be easy to read.
    var news: Color, dot = Theme.orange
    var ownNews: Color
    /// The check of a selected row, its tick, and how strong the light from it is at its middle and at 90 pt.
    var pick, onPick: Color
    var glow: (Double, Double)
    /// The ring of the cursor while the keyboard moves it: gray alone is too faint to follow.
    var focus: Color
    /// The thin edge of a picture, so a light one does not melt into the list.
    var photo: Color
    /// The shadow at an end of the list where it goes on.
    var cue: Color
    /// What an empty field says.
    var hint = Color(hex: 0x606868)
    /// The Quit button, and under the pointer.
    var quit = Color(hex: 0xc4302b), quitOver = Color(hex: 0xa82722)

    static let light = Theme(
        ink: black, muted: Color(hex: 0x555555), line: Color(hex: 0xe3e8e8), background: .white,
        selected: Color(hex: 0xe9eeee),
        key: black.opacity(0.08), keyLine: Color(hex: 0x7f8989), good: Color(hex: 0x1a6e36), bad: Color(hex: 0xb3261e),
        rail: Color(hex: 0xc6cfcf), dash: Color(hex: 0xa3adad),
        on: green, off: Color(hex: 0x7f8989), bone: Color(hex: 0xe3e8e8), ring: black.opacity(0.1),
        button: Color(hex: 0xe9eeee), note: Color(hex: 0xf3f6f6),
        goodNews: Color(hex: 0x155c2d), badNews: Color(hex: 0xa11b14), goodTint: Color(hex: 0xd9eedf),
        badTint: Color(hex: 0xf6dedb), calmTint: Color(hex: 0xdfe6e6), calm: Color(hex: 0x3f4747),
        track: Color(hex: 0xe9eeee), thumb: .white, hover: Color(hex: 0xdbe3e3), news: Color(hex: 0xa8430f),
        ownNews: Color(hex: 0x006b76),
        pick: Color(hex: 0x007783), onPick: .white, glow: (0.30, 0.13), focus: black, photo: .black.opacity(0.1),
        cue: black.opacity(0.13))
    static let dark = Theme(
        ink: .white, muted: Color(hex: 0xb5b5b5), line: Color(hex: 0x2b2f2f), background: black,
        selected: Color(hex: 0x2a2f2f),
        key: .white.opacity(0.1), keyLine: Color(hex: 0x5d6666), good: Color(hex: 0x5fb87a), bad: Color(hex: 0xec7c74),
        rail: Color(hex: 0x495151), dash: Color(hex: 0x6c7676),
        on: green, off: Color(hex: 0x6c7676), bone: Color(hex: 0x2a2f2f), ring: Color(hex: 0x343a3a),
        button: Color(hex: 0x2a2f2f), note: Color(hex: 0x1b1f1f),
        goodNews: Color(hex: 0x8fdfa5), badNews: Color(hex: 0xffaaa3), goodTint: Color(hex: 0x1f3a29),
        badTint: Color(hex: 0x472624), calmTint: Color(hex: 0x3a4141), calm: Color(hex: 0xdfe6e6),
        track: Color(hex: 0x1f2424), thumb: Color(hex: 0x3f4747), hover: Color(hex: 0x3a4141),
        news: Color(hex: 0xff9a63), ownNews: Color(hex: 0x3fd0df),
        pick: Color(hex: 0x4fcbdb), onPick: Color(hex: 0x0b2427), glow: (0.34, 0.14), focus: .white,
        photo: .white.opacity(0.1), cue: .white.opacity(0.13), hint: Color(hex: 0x969898))
    /// Low contrast, for tired eyes and dim rooms: less far apart, but every word still has the 4.5:1 of WCAG AA.
    static let softLight = Theme(
        ink: Color(hex: 0x3a4242), muted: Color(hex: 0x535c5c), line: Color(hex: 0xd3d9d9),
        background: Color(hex: 0xeaeded),
        selected: Color(hex: 0xdbe1e1),
        key: black.opacity(0.06), keyLine: Color(hex: 0x7f8989), good: Color(hex: 0x23603a), bad: Color(hex: 0x9c3a34),
        rail: Color(hex: 0xbcc6c6), dash: Color(hex: 0x9ca6a6),
        on: green, off: Color(hex: 0x7f8989), bone: Color(hex: 0xd9dfdf), ring: black.opacity(0.1),
        button: Color(hex: 0xdbe1e1), note: Color(hex: 0xe2e7e7),
        goodNews: Color(hex: 0x22573a), badNews: Color(hex: 0x8b332d), goodTint: Color(hex: 0xcfdfd4),
        badTint: Color(hex: 0xe6d3d0), calmTint: Color(hex: 0xd3dbdb), calm: Color(hex: 0x4a5353),
        track: Color(hex: 0xdbe1e1), thumb: Color(hex: 0xf3f5f5), hover: Color(hex: 0xcdd5d5),
        news: Color(hex: 0x8f431b), ownNews: Color(hex: 0x1b5f67),
        pick: Color(hex: 0x1f747e), onPick: .white, glow: (0.24, 0.10), focus: Color(hex: 0x4a5353),
        photo: .black.opacity(0.08), cue: black.opacity(0.10), hint: Color(hex: 0x535c5c))
    /// The same on dark gray.
    static let softDark = Theme(
        ink: Color(hex: 0xc9cfcf), muted: Color(hex: 0xa0a8a8), line: Color(hex: 0x363c3c),
        background: Color(hex: 0x262b2b),
        selected: Color(hex: 0x343a3a),
        key: .white.opacity(0.07), keyLine: Color(hex: 0x6c7676), good: Color(hex: 0x7fb592), bad: Color(hex: 0xdc9089),
        rail: Color(hex: 0x4b5454), dash: Color(hex: 0x6c7676),
        on: green, off: Color(hex: 0x6c7676), bone: Color(hex: 0x343a3a), ring: Color(hex: 0x404747),
        button: Color(hex: 0x343a3a), note: Color(hex: 0x2c3232),
        goodNews: Color(hex: 0x9accab), badNews: Color(hex: 0xe5aaa4), goodTint: Color(hex: 0x30443a),
        badTint: Color(hex: 0x4a3735), calmTint: Color(hex: 0x414949), calm: Color(hex: 0xc9cfcf),
        track: Color(hex: 0x1f2424), thumb: Color(hex: 0x414949), hover: Color(hex: 0x404747),
        news: Color(hex: 0xe0a07c), ownNews: Color(hex: 0x7fc0c8),
        pick: Color(hex: 0x6fb6c0), onPick: Color(hex: 0x1c2a2c), glow: (0.24, 0.10), focus: Color(hex: 0xc9cfcf),
        photo: .white.opacity(0.08), cue: .white.opacity(0.10), hint: Color(hex: 0xa0a8a8))
    /// High contrast: every word has the 7:1 of WCAG AAA. What is good is blue, not green, because red and green look alike to many people.
    static let strongLight = Theme(
        ink: .black, muted: Color(hex: 0x333333), line: Color(hex: 0x6f7878), background: .white,
        selected: Color(hex: 0xd3dcdc),
        key: black.opacity(0.08), keyLine: Color(hex: 0x4a5353), good: Color(hex: 0x003e91), bad: Color(hex: 0x830e09),
        rail: Color(hex: 0x6f7878), dash: Color(hex: 0x5a6363),
        on: Color(hex: 0x004fb8), off: Color(hex: 0x5a6363), bone: Color(hex: 0xd3dcdc), ring: .black,
        button: Color(hex: 0xdfe6e6), note: Color(hex: 0xeef2f2),
        goodNews: Color(hex: 0x00357d), badNews: Color(hex: 0x7d0b07), goodTint: Color(hex: 0xdbe7fa),
        badTint: Color(hex: 0xfae0dd), calmTint: Color(hex: 0xdfe6e6), calm: Color(hex: 0x1f2424),
        track: Color(hex: 0xd3dcdc), thumb: .white, hover: Color(hex: 0xc6d0d0),
        news: Color(hex: 0x6e2800), ownNews: Color(hex: 0x00444c),
        pick: Color(hex: 0x004f58), onPick: .white, glow: (0.30, 0.13), focus: .black,
        photo: .black.opacity(0.5), cue: black.opacity(0.3),
        hint: Color(hex: 0x333333), quit: Color(hex: 0x9b1c17), quitOver: Color(hex: 0x7f130f))
    /// The same on black.
    static let strongDark = Theme(
        ink: .white, muted: Color(hex: 0xdcdcdc), line: Color(hex: 0x7f8989), background: .black,
        selected: Color(hex: 0x343a3a),
        key: .white.opacity(0.16), keyLine: Color(hex: 0xa3adad), good: Color(hex: 0xa9ceff), bad: Color(hex: 0xffbab4),
        rail: Color(hex: 0x7f8989), dash: Color(hex: 0xa3adad),
        on: Color(hex: 0x2f7de0), off: Color(hex: 0x7f8989), bone: Color(hex: 0x343a3a), ring: .white,
        button: Color(hex: 0x2f3535), note: Color(hex: 0x1b1f1f),
        goodNews: Color(hex: 0xb5d5ff), badNews: Color(hex: 0xffc2bd), goodTint: Color(hex: 0x12305a),
        badTint: Color(hex: 0x561c18), calmTint: Color(hex: 0x3a4141), calm: .white,
        track: Color(hex: 0x1f2424), thumb: Color(hex: 0x4a5353), hover: Color(hex: 0x434a4a),
        news: Color(hex: 0xffbe99), ownNews: Color(hex: 0x7fe6f1),
        pick: Color(hex: 0x6fe0ee), onPick: .black, glow: (0.34, 0.14), focus: .white,
        photo: .white.opacity(0.5), cue: .white.opacity(0.3),
        hint: Color(hex: 0xdcdcdc), quit: Color(hex: 0x9b1c17), quitOver: Color(hex: 0x7f130f))

    /// For the rows of Mine.
    var own: Theme {
        var theme = self
        (theme.news, theme.dot) = (ownNews, Theme.teal)
        return theme
    }

    /// For the buttons on a gray strip, which would not stand out in their own gray.
    var onNote: Theme {
        var theme = self
        (theme.button, theme.hover) = (hover, rail)
        return theme
    }

    static let orange = Color(nsColor: Logo.orange), teal = Color(nsColor: Logo.teal),
        black = Color(nsColor: Logo.black)
    private static let green = Color(hex: 0x2f9e54)
}

/// The theme you chose in Settings. The raw values are what is saved.
enum ThemeChoice: String, CaseIterable {
    case system, light, dark, softLight, softDark, strongLight, strongDark

    static let themes = allCases.filter { $0 != .system }

    var name: String {
        switch self {
        case .system: "Follow system"
        case .light: "Light"
        case .dark: "Dark"
        case .softLight: "Low contrast light"
        case .softDark: "Low contrast dark"
        case .strongLight: "High contrast light"
        case .strongDark: "High contrast dark"
        }
    }

    /// Nil follows the system.
    var isDark: Bool? {
        switch self {
        case .system: nil
        case .light, .softLight, .strongLight: false
        case .dark, .softDark, .strongDark: true
        }
    }

    /// For what macOS draws: menus, the cursor and the selection in a text.
    var appearance: NSAppearance? { isDark.flatMap { NSAppearance(named: $0 ? .darkAqua : .aqua) } }

    /// For the pictures with Increase Contrast.
    @MainActor static var isStrong = false

    /// `systemIsStrong` is Increase Contrast in System Settings. Only Follow system listens to the Mac.
    func theme(systemIsDark: Bool, systemIsStrong: Bool = false) -> Theme {
        switch self {
        case .system:
            systemIsStrong ? (systemIsDark ? .strongDark : .strongLight) : systemIsDark ? .dark : .light
        case .light: .light
        case .dark: .dark
        case .softLight: .softLight
        case .softDark: .softDark
        case .strongLight: .strongLight
        case .strongDark: .strongDark
        }
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme.light
}

/// Where a click counts: some points more than shows, so that every button is 40 pt high for the mouse.
struct Reach { var x: CGFloat = 0, y: CGFloat = 0 }

/// A button takes no click outside its own frame. So it really is that large, and `reaching` takes the room back from around it.
protocol ReachingStyle: ButtonStyle { var reach: Reach { get } }

extension View {
    func look(_ style: some ReachingStyle) -> some View { buttonStyle(style).reaching(style.reach) }
    /// Inside the button.
    func reaches(_ reach: Reach) -> some View {
        padding(.horizontal, reach.x).padding(.vertical, reach.y).contentShape(.rect)
    }
    /// Around the button, so nothing next to it moves.
    func reaching(_ reach: Reach) -> some View { padding(.horizontal, -reach.x).padding(.vertical, -reach.y) }
}

/// The dot of what is new. Orange and teal are faint on white, so on a light list it has an edge in the color of its words.
struct Dot: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Circle().fill(theme.dot).overlay {
            if scheme == .light { Circle().strokeBorder(theme.news, lineWidth: 1.25 * Scale.shared.size.factor) }
        }
        .frame(width: 8.pt, height: 8.pt)
    }
}

/// A key, such as ⌘ R, next to what it does.
struct Keys: View {
    @Environment(\.theme) private var theme
    var keys: [String]
    /// 16 pt, for a line of 12 pt text.
    var isSmall = false
    /// On a button, in the color of its word.
    var isStrong = false
    init(_ keys: String...) { self.keys = keys }
    init(_ keys: [String], isSmall: Bool = false, isStrong: Bool = false) {
        (self.keys, self.isSmall, self.isStrong) = (keys, isSmall, isStrong)
    }

    var body: some View {
        let size = isSmall ? 16.pt : 18.pt
        let radius = isSmall ? 4.pt : 5.pt
        HStack(spacing: isSmall ? 2.pt : 3.pt) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key.replacing(" ", with: "\u{a0}")).font(.system(size: 11.pt, weight: .semibold)).foregroundStyle(
                    isStrong ? theme.ink : theme.muted
                ).lineLimit(1).fixedSize()
                    .padding(.horizontal, isSmall ? 3.pt : 4.pt).frame(minWidth: size).frame(height: size)
                    .background(theme.key, in: .rect(cornerRadius: radius))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A gray button.
struct PushStyle: ReachingStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isOver = false
    var isMain = false
    /// 26 pt, with a key at its end.
    var isSmall = false
    /// An icon or a key at one of its ends needs less room than a word.
    var start: CGFloat?
    var end: CGFloat?
    private var height: CGFloat { isMain ? 32.pt : isSmall ? 26.pt : 28.pt }
    var reach: Reach { Reach(y: (40.pt - height) / 2) }

    func makeBody(configuration: Configuration) -> some View {
        let radius = isSmall ? 9.pt : 7.pt
        configuration.label.font(.system(size: 12.pt, weight: isSmall ? .semibold : .bold)).lineLimit(1).fixedSize()
            .foregroundStyle(isMain ? theme.background : theme.ink)
            .padding(.leading, start ?? (isSmall ? 10.pt : 11.pt)).padding(.trailing, end ?? (isSmall ? 5.pt : 11.pt))
            .frame(
                height: height
            )
            .background(
                isMain ? theme.ink : isOver && isEnabled ? theme.hover : theme.button, in: .rect(cornerRadius: radius)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .modifier(Press(isPressed: configuration.isPressed))
            .reaches(reach).onHover { isOver = $0 }
    }
}

/// Quits the app, from the bottom right of the list and of Settings. It has no key, so nothing quits by accident.
struct QuitButton: View {
    var body: some View {
        Button("Quit") { NSApp.terminate(nil) }.look(Style()).help("Quit PRty").accessibilityLabel("Quit PRty")
            .accessibilityHint("")
    }

    private struct Style: ReachingStyle {
        var reach: Reach { Reach(y: 6.pt) }
        @Environment(\.theme) private var theme
        @State private var isOver = false

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.font(.system(size: 12.pt, weight: .bold)).lineLimit(1).fixedSize().foregroundStyle(
                .white
            )
            .padding(.horizontal, 11.pt).frame(height: 28.pt).background(
                isOver ? theme.quitOver : theme.quit, in: .rect(cornerRadius: 7.pt)
            )
            .modifier(Press(isPressed: configuration.isPressed)).reaches(reach).onHover { isOver = $0 }
        }
    }
}

/// A button that only shows its shape under the pointer.
struct QuietStyle: ReachingStyle {
    @Environment(\.theme) private var theme
    @State private var isOver = false
    var radius = 7.pt
    /// How far a click counts around it.
    var reach = Reach()
    /// Not for a whole line of the list.
    var givesWay = true
    /// One of the icons in the header, 32 pt with 8 pt between them.
    @MainActor static var icon: QuietStyle { QuietStyle(radius: 6.pt, reach: Reach(x: 4.pt, y: 4.pt)) }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(isOver || configuration.isPressed ? theme.selected : .clear, in: .rect(cornerRadius: radius))
            .modifier(Press(isPressed: givesWay && configuration.isPressed))
            .reaches(reach).onHover { isOver = $0 }
    }
}

struct SwitchStyle: ToggleStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var isStill

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 16.pt) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Capsule().fill(configuration.isOn ? theme.on : theme.off).frame(width: 40.pt, height: 24.pt)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).shadow(color: .black.opacity(0.3), radius: 1, y: 1).padding(2.pt)
                    }
                    .animation(isStill ? nil : Motion.glide(0.18), value: configuration.isOn)
                    .opacity(isEnabled ? 1 : 0.45)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// The line icons of the design, on a 24-unit grid.
struct Mark: Shape {
    enum Kind {
        case settings, refresh, stack, repository, link, open, chain, back, caret, again, mention, comment, check,
            changes, clock, draft, cross, warning, moon, sun, quiet, choose, pin, copy
    }
    var kind: Kind

    func path(in rect: CGRect) -> Path {
        var p = Path()
        func line(_ points: (Double, Double)...) { p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
        switch kind {
        case .settings:
            line((4, 7), (13, 7))
            line((19, 7), (20, 7))
            line((4, 17), (5, 17))
            line((11, 17), (20, 17))
            p.addEllipse(in: CGRect(x: 13, y: 4, width: 6, height: 6))
            p.addEllipse(in: CGRect(x: 5, y: 14, width: 6, height: 6))
        case .refresh:
            p.addArc(
                center: CGPoint(x: 12, y: 12), radius: 8, startAngle: .degrees(-7), endAngle: .degrees(22),
                clockwise: true)
            line((20, 4), (20, 11), (13, 11))
        case .stack:
            line((12, 3), (3, 8), (12, 13), (21, 8), (12, 3))
            line((3, 13), (12, 18), (21, 13))
        case .repository:
            // A book, as on GitHub.
            func to(_ x: Double, _ y: Double) { p.addLine(to: CGPoint(x: x, y: y)) }
            func corner(_ x: Double, _ y: Double, to end: CGPoint, _ radius: Double) {
                p.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: end, radius: radius)
            }
            p.move(to: CGPoint(x: 5, y: 19.5))
            corner(5, 3, to: CGPoint(x: 19, y: 3), 2)
            to(19, 3)
            to(19, 17)
            corner(5, 17, to: CGPoint(x: 5, y: 19.5), 2)
            to(5, 19.5)
            corner(5, 21, to: CGPoint(x: 19, y: 21), 1.5)
            to(19, 21)
            to(19, 17)
            line((9, 7), (15, 7))
        case .link:
            line((8, 16), (17, 7))
            line((9, 7), (17, 7), (17, 15))
        case .open:
            line((14, 4), (20, 4), (20, 10))
            line((20, 4), (11, 13))
            line((18, 14), (18, 20), (4, 20), (4, 6), (10, 6))
        case .chain:
            line((9, 15), (15, 9))
            for side in [1.0, -1] {
                // Half of a link: two straight sides and a round end.
                func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 12 + side * x, y: 12 + side * y) }
                p.move(to: at(-1, -5.5))
                p.addLine(to: at(0.5, -7))
                p.addArc(
                    center: at(3.35, -4.15), radius: 4.03, startAngle: .degrees(side > 0 ? 225 : 45),
                    endAngle: .degrees(side > 0 ? 45 : 225), clockwise: false)
                p.addLine(to: at(4.7, 0.2))
            }
        case .back: line((15, 5), (8, 12), (15, 19))
        case .caret: line((8, 4), (18, 12), (8, 20))
        case .again:
            p.addArc(
                center: CGPoint(x: 12, y: 12), radius: 8, startAngle: .degrees(-4), endAngle: .degrees(45),
                clockwise: true)
            line((20, 5), (20, 11.5), (13.5, 11.5))
        case .mention:
            p.move(to: CGPoint(x: 16, y: 8))
            p.addArc(
                center: CGPoint(x: 19, y: 13), radius: 3, startAngle: .degrees(180), endAngle: .zero, clockwise: true)
            p.addArc(
                center: CGPoint(x: 12, y: 12), radius: 10, startAngle: .zero, endAngle: .degrees(53), clockwise: true)
            p.addEllipse(in: CGRect(x: 8, y: 8, width: 8, height: 8))
        case .comment:
            line((5, 5.5), (19, 5.5), (19, 15.5), (11.5, 15.5), (8, 19), (8, 15.5), (5, 15.5))
            p.closeSubpath()
        case .check: line((5.5, 12.5), (9.7, 16.7), (18.5, 8))
        case .changes:
            line((12, 4.5), (12, 13.5))
            line((7.5, 9), (16.5, 9))
            line((7.5, 19), (16.5, 19))
        case .clock:
            p.addEllipse(in: CGRect(x: 3.5, y: 3.5, width: 17, height: 17))
            line((12, 7.5), (12, 12), (15, 14))
        case .draft:
            line((5.5, 18.5), (6.3, 14.7), (15.5, 5.5), (18.5, 8.5), (9.3, 17.7))
            p.closeSubpath()
        case .cross:
            line((7, 7), (17, 17))
            line((17, 7), (7, 17))
        case .warning:
            line((12, 5.5), (12, 13.5))
            line((12, 18.3), (12, 18.5))
        case .moon:
            // The outer circle, and the one that cuts into it.
            p.addArc(
                center: CGPoint(x: 11.82, y: 12.18), radius: 8.5, startAngle: .degrees(254.1), endAngle: .degrees(15.9),
                clockwise: true)
            p.addArc(
                center: CGPoint(x: 17.68, y: 6.32), radius: 8.5, startAngle: .degrees(74.1), endAngle: .degrees(195.9),
                clockwise: false)
            p.closeSubpath()
        case .sun:
            p.addEllipse(in: CGRect(x: 8, y: 8, width: 8, height: 8))
            for (x, y) in [
                (0.0, 1.0), (1, 0), (0, -1), (-1, 0), (0.71, 0.71), (0.71, -0.71), (-0.71, 0.71), (-0.71, -0.71),
            ] { line((12 + 7.5 * x, 12 + 7.5 * y), (12 + 9 * x, 12 + 9 * y)) }
        case .quiet:
            // A bell, crossed out.
            line((6, 17), (6, 11))
            p.addArc(
                center: CGPoint(x: 12, y: 11), radius: 6, startAngle: .degrees(180), endAngle: .degrees(-54.5),
                clockwise: false)
            line((18, 11.5), (18, 17), (9, 17))
            line((10.5, 20.5), (13.5, 20.5))
            line((4, 4), (20, 20))
        case .choose:
            line((7, 9), (12, 4), (17, 9))
            line((7, 15), (12, 20), (17, 15))
        case .pin:
            line((8, 3.5), (9.5, 3.5), (9.5, 10), (6, 15), (18, 15), (14.5, 10), (14.5, 3.5), (16, 3.5), (8, 3.5))
            line((12, 15), (12, 21))
        case .copy:
            p.addRect(CGRect(x: 9, y: 9, width: 11, height: 11))
            line((15, 5), (15, 4), (4, 4), (4, 15), (5, 15))
        }
        return p.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}

/// Its size is the one at the standard text size. It grows with the text.
struct Icon: View {
    /// How thick its lines are, as thick as those of the text beside it.
    enum Weight: CGFloat {
        case regular = 1.5
        case large = 1.75
    }
    var kind: Mark.Kind
    var size: CGFloat
    var weight = Weight.regular

    var body: some View {
        Mark(kind: kind).stroke(
            style: StrokeStyle(
                lineWidth: weight.rawValue * Scale.shared.size.factor, lineCap: .round, lineJoin: .round)
        )
        .frame(width: size.pt, height: size.pt).accessibilityHidden(true)
    }
}
