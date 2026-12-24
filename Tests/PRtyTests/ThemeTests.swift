import AppKit
import SwiftUI
import Testing

@testable import prty

@MainActor @Suite struct Themes {
    private func model(_ defaults: FakeSettings) -> AppModel {
        _ = home
        return newModel(saved: Saved(), defaults: defaults, github: FakeGitHub().github)
    }

    @Test func itFollowsTheSystemUntilYouChooseAndThenKeepsTheChoice() {
        let defaults = FakeSettings()
        #expect(model(defaults).theme == .system)
        for choice in ThemeChoice.allCases {
            model(defaults).theme = choice
            #expect(model(defaults).theme == choice)
        }
        // From a newer version, perhaps.
        defaults.set("plaid", forKey: "theme")
        #expect(model(defaults).theme == .system)
    }

    @Test func onlyFollowSystemListensToTheMac() {
        #expect(ThemeChoice.themes.count == 6)
        #expect(ThemeChoice.system.appearance == nil)
        for choice in ThemeChoice.themes {
            let backgrounds = [false, true].map { luminance(choice.theme(systemIsDark: $0).background) }
            #expect(backgrounds[0] == backgrounds[1])
            // What macOS draws, such as a menu, has to fit the colors around it.
            #expect((backgrounds[0] < 0.2) == choice.isDark)
            #expect(choice.appearance?.name == (choice.isDark == true ? .darkAqua : .aqua))
        }
        #expect(luminance(ThemeChoice.system.theme(systemIsDark: true).background) < 0.2)
        #expect(luminance(ThemeChoice.system.theme(systemIsDark: false).background) > 0.8)
    }

    @Test func increaseContrastGivesTheStrongColors() {
        for isDark in [false, true] {
            let found = ThemeChoice.system.theme(systemIsDark: isDark, systemIsStrong: true)
            let strong = (isDark ? ThemeChoice.strongDark : .strongLight).theme(systemIsDark: isDark)
            #expect(luminance(found.muted) == luminance(strong.muted))
            #expect(luminance(found.background) == luminance(strong.background))
        }
        // What you chose yourself stays.
        let soft = ThemeChoice.softLight.theme(systemIsDark: false, systemIsStrong: true)
        #expect(luminance(soft.muted) == luminance(ThemeChoice.softLight.theme(systemIsDark: false).muted))
    }

    /// WCAG asks for 4.5:1 (AA) or 7:1 (AAA) for words, and 3:1 for the parts of controls.
    @Test func everyWordCanBeRead() {
        for choice in ThemeChoice.themes {
            let theme = choice.theme(systemIsDark: false)
            let isStrong = choice == .strongLight || choice == .strongDark
            let least = isStrong ? 7 : 4.5
            func check(_ name: String, _ front: Color, _ back: Color, _ least: Double) {
                let found = contrast(front, back)
                #expect(found >= least, "\(choice): \(name) has \(found)")
            }
            for (name, back) in [
                ("background", theme.background), ("selected", theme.selected), ("note", theme.note),
            ] {
                check("ink on \(name)", theme.ink, back, least)
                check("muted on \(name)", theme.muted, back, least)
                check("good on \(name)", theme.good, back, least)
                check("bad on \(name)", theme.bad, back, least)
                for (tone, color) in [
                    ("news", theme.news), ("own news", theme.ownNews), ("good news", theme.goodNews),
                    ("bad news", theme.badNews),
                ] { check("\(tone) on \(name)", color, back, least) }
            }
            check("ink on a button", theme.ink, theme.button, least)
            check("ink on a button under the pointer", theme.ink, theme.hover, least)
            check("ink on the chosen tab", theme.ink, theme.thumb, least)
            check("muted on the other tab", theme.muted, theme.track, least)
            check("the main button", theme.background, theme.ink, least)
            check("Quit", .white, theme.quit, least)
            check("a good mark", theme.goodNews, theme.goodTint, least)
            check("a bad mark", theme.badNews, theme.badTint, least)
            check("a calm mark", theme.calm, theme.calmTint, least)
            check("a tick", theme.onPick, theme.pick, isStrong ? 7 : 3)
            check("a switch that is on", .white, theme.on, 3)
            check("a switch that is off", .white, theme.off, 3)
            check("the hint in a field", theme.hint, theme.button, least)
            if isStrong {
                check("the edge of a field", theme.keyLine, theme.background, 4.5)
                check("a line", theme.line, theme.background, 3)
            }
        }
    }

    @Test func lowContrastIsLowerAndHighContrastIsHigher() {
        func ink(_ theme: Theme) -> Double { contrast(theme.ink, theme.background) }
        #expect(ink(.softLight) < ink(.light) && ink(.light) < ink(.strongLight))
        #expect(ink(.softDark) < ink(.dark) && ink(.dark) < ink(.strongDark))
    }

    private func luminance(_ color: Color) -> Double {
        let c = NSColor(color).usingColorSpace(.sRGB)!
        func linear(_ v: CGFloat) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }

    private func contrast(_ a: Color, _ b: Color) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
