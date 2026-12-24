import AppKit
import Carbon.HIToolbox
import PRtyCore
import SwiftUI
import Testing

@testable import prty

/// What someone hears who uses VoiceOver, without VoiceOver.
@MainActor @Suite struct VoiceOver {
    private final class Ear { var lines: [String] = [] }
    private let ear = Ear()

    /// Two that wait in acme/web, and one in acme/api.
    private func desk(isOn: Bool = true) -> Desk {
        let desk = Desk(requests(key(1), key(2), key(3, "acme/api")))
        desk.model.hasVoiceOver = isOn
        desk.model.voice = { [ear] text, _ in ear.lines.append(text) }
        return desk
    }

    /// As the window does when it gets the keys.
    private func open(_ desk: Desk) {
        desk.model.open()
        desk.model.look()
    }

    private var last: String? { ear.lines.last }

    @Test func nothingIsSaidWhileItIsOff() {
        let desk = desk(isOn: false)
        open(desk)
        desk.press(kVK_DownArrow)
        desk.press(kVK_Delete, .command)
        #expect(ear.lines.isEmpty)
    }

    @Test func theListSaysWhatWaitsAndWhereYouAre() {
        let desk = desk()
        open(desk)
        #expect(last?.hasPrefix("PRty. 3 reviews waiting for you. ") == true)
        #expect(last?.hasSuffix("dana wants your review.") == true)
        desk.press(kVK_ANSI_2, .command, "2")
        #expect(last == "Mine. Nothing new on yours.")
    }

    @Test func theArrowKeysSayEachRowAndHeading() {
        let desk = desk()
        open(desk)
        var heard: [String] = []
        for _ in 0..<5 {
            desk.press(kVK_UpArrow)
            heard.append(last ?? "")
        }
        #expect(heard.contains("api, 1 pull request."))
        desk.press(kVK_LeftArrow)
        #expect(last?.hasPrefix("api, 1 pull request. Folded.") == true)
        for _ in 0..<5 { desk.press(kVK_DownArrow) }
        #expect(last?.contains("dana wants your review.") == true)
    }

    @Test func whatYouDoIsSaidWithTheWayBack() {
        let desk = desk()
        open(desk)
        desk.press(kVK_Delete, .command)
        #expect(last == "Snoozed for 24 hours. To undo, press Command Z.")
        desk.press(kVK_ANSI_Z, .command, "z")
        #expect(last == "Undone.")
        desk.model.selected = .row(key(2))
        desk.press(kVK_RightArrow, .command)
        #expect(last == "1 selected.")
        var beeps = 0
        desk.model.beep = { beeps += 1 }
        desk.model.toggleSelection(key(3, "acme/api"))
        #expect(last == "Unselect web first.")
        #expect(beeps == 1)
    }

    /// The next time you open the list, ⌘Z must not take back something from long ago.
    @Test func undoStaysUntilTheListOpensAgain() {
        let desk = desk()
        open(desk)
        desk.press(kVK_Delete, .command)
        #expect(desk.model.offer != nil)
        desk.model.close()
        desk.model.open()
        #expect(desk.model.offer == nil)
    }

    @Test func whatArrivesIsSaidOnceAndNotWhenTurnedOff() {
        let desk = desk()
        desk.take(requests(key(1), key(2), key(3, "acme/api"), key(4)))
        desk.take(requests(key(1), key(2), key(3, "acme/api"), key(4)))
        #expect(ear.lines == ["dana wants your review in web."])
        desk.model.glows = false
        desk.take(requests(key(1), key(2), key(3, "acme/api"), key(4), key(5)))
        #expect(ear.lines.count == 1)
    }

    @Test func aRefreshSaysThatItRunsAndWhatItFound() async throws {
        let desk = Desk(requests(key(1)))
        desk.model.hasVoiceOver = true
        desk.model.voice = { [ear] text, _ in ear.lines.append(text) }
        desk.fake.find("user-review-requested:@me", [item(1)])
        try await desk.check()
        #expect(ear.lines == ["Checking.", "Nothing new."])
        ear.lines = []
        desk.fake.find("user-review-requested:@me", [item(1), item(2)])
        try await desk.check()
        #expect(ear.lines == ["Checking.", "1 new."])
    }

    @Test func aRefreshThatFailsSaysSo() async throws {
        let desk = desk()
        desk.fake.answer("/user", status: 500)
        try await desk.check()
        #expect(ear.lines == ["Checking.", "No connection. This list is less than a minute old."])
    }

    @Test func refusedKeysAreSaidInPlainWords() {
        let desk = desk()
        desk.model.startRecording()
        desk.press(kVK_Return, [.control, .option, .command])
        #expect(last == "VoiceOver already uses these keys. Try other ones.")
        desk.model.startRecording()
        desk.press(kVK_Return, .command)
        #expect(last == "Other apps use Command Return. Add Control or Option.")
    }

    @Test func theCountSaysWhatItCounts() {
        #expect(Desk().model.spokenSummary == "PRty. Checking.")
        #expect(desk().model.spokenSummary == "PRty. 3 waiting for you.")
        let old = desk()
        old.model.pretend(trouble: .offline, checkedAt: .now - 301)
        #expect(old.model.spokenSummary == "PRty. 3 waiting for you. Checked 5 minutes ago.")
        let signedOut = desk()
        signedOut.model.pretend(trouble: .signedOut, checkedAt: nil)
        #expect(signedOut.model.spokenSummary == "PRty. You are signed out of GitHub.")
    }

    /// The keys of the list are for the row that VoiceOver reads.
    @Test func theCursorFollowsVoiceOver() {
        let desk = desk()
        open(desk)
        desk.model.read(.row(key(2)))
        #expect(desk.model.selected == .row(key(2)))
        #expect(desk.model.isByKey)
        desk.model.read(.row(key(99)))
        #expect(desk.model.selected == .row(key(2)), "a row that is gone")
    }

    /// Focus goes back to the app you were in, but not when a browser or a terminal opens.
    @Test func closingKnowsWhetherAnotherAppComes() {
        let desk = desk()
        open(desk)
        desk.press(kVK_Escape)
        // Its window says that it lost the keys once it is gone.
        desk.model.lookAway()
        #expect(!desk.model.isLeaving)
        open(desk)
        desk.press(kVK_Return)
        #expect(desk.visited.count == 1)
        #expect(desk.model.isLeaving)
    }
}

/// Everything VoiceOver finds in the list and in Settings, read in the app itself and without a window on the screen.
@MainActor @Suite struct Elements {
    private struct Element {
        var role: String, label: String, value: String, hint: String
        /// A text has its words as its value.
        var said: String { label.isEmpty ? value : label }
        var all: String { [label, value, hint].joined(separator: " ") }
    }

    private func elements(_ page: AppModel.Page) -> [Element] {
        _ = NSApplication.shared
        // SwiftUI makes them only for someone who asks.
        for name in ["AXEnhancedUserInterface", "AXManualAccessibility"] {
            NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: name))
        }
        let desk = Desk(requests(key(1), key(2), key(3, "acme/api")))
        desk.model.open()
        desk.model.page = page
        desk.model.pretend(
            folders: [
                "acme/web": "/Volumes/Work/web", "sam/web": "/Volumes/Work/web", "acme/api": "/Volumes/Work/api",
            ],
            commands: ["acme/api": "codex", "acme/infra": "claude-work"])
        if page == .list { desk.model.toggleKeys() } else { desk.model.toggleKeyList() }
        let host = NSHostingView(rootView: PanelView(model: desk.model, maxHeight: 3000))
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = host
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now + 0.02)
        }
        var found: [Element] = []
        func walk(_ object: NSObject) {
            func get(_ name: String) -> Any? {
                let selector = NSSelectorFromString(name)
                return object.responds(to: selector) ? object.perform(selector)?.takeUnretainedValue() : nil
            }
            func text(_ name: String) -> String {
                get(name).map { ($0 as? NSAttributedString)?.string ?? "\($0)" } ?? ""
            }
            let label = [text("accessibilityLabel"), text("accessibilityTitle")].first { !$0.isEmpty } ?? ""
            found.append(
                Element(
                    role: text("accessibilityRole"), label: label, value: text("accessibilityValue"),
                    hint: text("accessibilityHelp")))
            for child in get("accessibilityChildren") as? [NSObject] ?? [] { walk(child) }
        }
        walk(host)
        return found
    }

    @Test func theListIsReadInPlainWords() {
        let lines = elements(.list).map(\.said)
        for line in [
            "Reviews, 3", "web, 2 pull requests.", "PR 1. dana wants your review.", "Settings",
            "open anywhere. Control Shift Command P",
        ] { #expect(lines.contains(line), "\(line)") }
    }

    @Test func settingsAreReadInPlainWords() {
        let lines = elements(.settings).map(\.said)
        for line in [
            "Shortcut to open PRty. Control Shift Command P.", "Text size, Standard", "Chat command", "Feedback",
        ] { #expect(lines.contains(line), "\(line)") }
    }

    /// Each field says whose it is, also for a fork and the one it came from.
    @Test func theCommandOfARepositorySaysWhoseItIs() throws {
        let elements = elements(.settings)
        for (name, command) in [("api", "codex"), ("infra", "claude-work"), ("web of acme", ""), ("web of sam", "")] {
            let field = try #require(elements.first { $0.label == "Chat command for \(name)" }, "\(name)")
            #expect(field.role == "AXTextField")
            #expect(field.value == command)
            #expect(field.hint == "Leave it empty to use the general chat command.")
            #expect(elements.contains { $0.role == "AXButton" && $0.label == "Remove \(name)" })
        }
        #expect(elements.contains { $0.said == "api. /Volumes/Work/api" })
        #expect(elements.contains { $0.said == "infra. The next chat asks where it is." })
    }

    @Test func everythingHasANameAndNoSigns() {
        for page in [AppModel.Page.list, .settings] {
            let elements = elements(page)
            #expect(elements.count > 20)
            for element in elements {
                if ["AXButton", "AXCheckBox", "AXMenuButton", "AXTextField"].contains(element.role) {
                    #expect(!element.label.isEmpty, "\(element)")
                }
                #expect(!element.all.contains { "⌘⌥⌃⇧↵⌫".contains($0) }, "\(element)")
                #expect(!element.all.contains("acme/"), "\(element)")
            }
        }
    }
}

@MainActor @Suite(.serialized) struct TextSizes {
    /// How large the list is, without showing it.
    private func size(of host: NSHostingView<PanelView>) -> CGSize {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now + 0.02)
        }
        return host.fittingSize
    }

    private func host(_ model: AppModel) -> NSHostingView<PanelView> {
        NSHostingView(rootView: PanelView(model: model, maxHeight: 3000))
    }

    @Test func theChoiceIsKept() {
        let desk = Desk()
        defer { Scale.shared.size = .standard }
        #expect(desk.model.textSize == .standard)
        for size in TextSize.allCases {
            desk.model.textSize = size
            #expect(desk.restarted().textSize == size)
        }
    }

    @Test func theStandardSizeChangesNothing() {
        Scale.shared.size = .standard
        #expect([7.pt, 12.5.pt, 460.pt] == [7, 12.5, 460])
    }

    /// The window grows with the text at once, also while it is open, and as much as when it opens at that size.
    @Test func theWindowGrowsWithTheText() {
        defer { Scale.shared.size = .standard }
        for page in [AppModel.Page.list, .settings] {
            let desk = Desk(requests(key(1), key(2), key(3, "acme/api")))
            desk.model.textSize = .standard
            desk.model.open()
            desk.model.page = page
            let open = host(desk.model)
            let standard = size(of: open)
            #expect(standard.width == 460)
            for text in TextSize.allCases {
                desk.model.textSize = text
                let grown = size(of: open)
                #expect(grown == size(of: host(desk.model)), "\(page) at \(text)")
                #expect(grown.width == (460 * text.factor).rounded())
                // Longer lines need fewer of them, so Settings grows a little less.
                #expect(grown.height >= standard.height * (1 + (text.factor - 1) * 0.8), "\(page) at \(text)")
            }
        }
    }

    /// A measure without `.pt` stays small when the text grows, and then something is cut off.
    @Test func everyMeasureGrows() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/PRty")
        let measure =
            /(?:spacing|minLength|cornerRadius|(?:min|max)?(?:[wW]idth|[hH]eight)|system\(size|top|leading|bottom|trailing|padding\((?:\.\w+, )?):? ?-?([0-9.]+)(?![0-9.]*\.pt)[,)\]]/
        for name in ["ListView", "SettingsView", "ActionRow", "Theme", "Avatars", "Logo"] {
            let text = try String(contentsOf: folder.appending(path: name + ".swift"), encoding: .utf8)
            for (i, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            // The marks are drawn on a grid of their own.
            where !line.contains("CGRect(") && !line.contains("lineWidth") {
                for match in line.matches(of: measure) {
                    // Lines stay thin.
                    #expect((Double(match.1) ?? 0) <= 2, "\(name).swift:\(i + 1) needs .pt: \(line)")
                }
            }
        }
    }
}
