import AppKit
import Carbon.HIToolbox
import PRtyCore
import SwiftUI
import Testing

@testable import prty

/// The app without its windows, for the account "me". It never reaches the network, your settings or your browser.
@MainActor
final class Desk {
    let fake = FakeGitHub()
    let defaults = FakeSettings()
    let model: AppModel
    var visited: [URL] = []

    init(_ snapshot: Snapshot? = nil, saved: Saved = Saved()) {
        _ = home
        Motion.isStill = true
        model = AppModel(saved: saved, defaults: defaults, github: fake.github)
        // The check of the real browser, without the browser.
        model.visit = { [weak self] url in Browser.open(url) { self?.visited.append($0) } }
        if let snapshot { take(snapshot) }
    }

    func take(_ snapshot: Snapshot, login: String = "me", read: [Key: Date] = [:]) {
        model.take(Checker.Result(login: login, snapshot: snapshot, read: read, isLow: false))
    }

    /// The app started again, with the list and the settings it saved.
    func restarted() -> AppModel {
        model.write()
        return AppModel(saved: .load(), defaults: defaults, github: fake.github)
    }

    func press(_ code: Int, _ flags: NSEvent.ModifierFlags = [], _ letter: String = "") {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
            characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: UInt16(code))!
        _ = model.press(event)
    }

    func check() async throws {
        model.refresh()
        while model.isChecking { try await Task.sleep(for: .milliseconds(5)) }
    }

    var listed: [Key] { model.walk.map(\.id) }
}

@MainActor @Suite struct TheList {
    @Test func enterOpensThePRAndClosesTheList() {
        let desk = Desk(Snapshot())
        desk.take(requests(key(1)))
        desk.model.open()
        #expect(desk.model.walk.map(\.isNew) == [true])
        desk.model.selected = .row(key(1))
        desk.press(kVK_Return)
        #expect(desk.visited.map(\.absoluteString) == ["https://github.com/acme/web/pull/1"])
        #expect(!desk.model.isOpen)
        #expect(desk.model.walk.map(\.isNew) == [false])
    }

    @Test func aPinnedListStaysOpen() {
        let desk = Desk(requests(key(1)))
        desk.model.open()
        desk.model.togglePin()
        desk.model.selected = .row(key(1))
        desk.press(kVK_Return)
        desk.press(kVK_Escape)
        #expect(desk.visited.count == 1)
        #expect(desk.model.isOpen)
        desk.model.unpinAndClose()
        #expect(!desk.model.isOpen)
    }

    @Test func snoozeGoesOnWithTheNextRowAndUndoComesBack() {
        let desk = Desk(requests(key(1), key(2), key(3)))
        desk.model.open()
        let before = desk.listed
        desk.model.selected = .row(before[1])
        desk.press(kVK_Delete, .command)
        #expect(desk.listed == [before[0], before[2]])
        #expect(desk.model.selected == .row(before[2]))
        desk.press(kVK_ANSI_Z, .command, "z")
        #expect(desk.listed == before)
        #expect(desk.model.selected == .row(before[1]))
    }

    @Test func severalRowsAreSnoozedAndBroughtBackTogether() {
        let desk = Desk(requests(key(1), key(2), key(3)))
        desk.model.open()
        let before = desk.listed
        for key in before.prefix(2) {
            desk.model.selected = .row(key)
            desk.press(kVK_RightArrow, .command)
        }
        desk.press(kVK_Delete, .command)
        #expect(desk.listed == [before[2]])
        #expect(desk.model.selectedRows.isEmpty)
        desk.press(kVK_ANSI_Z, .command, "z")
        #expect(desk.listed == before)
        #expect(desk.model.selectedRows.map(\.id) == Array(before.prefix(2)))
    }

    /// From every row and heading, past both edges and back.
    @Test func shiftWithJAndKSelectsAsWithTheArrows() {
        let list = requests(key(1), key(2), key(3), key(4, "acme/api"))
        /// What the list looks like after each key.
        func walk(_ codes: [Int], _ letters: [String], _ flags: NSEvent.ModifierFlags = .shift) -> [String] {
            Desk(list).model.stops.flatMap { start in
                let desk = Desk(list)
                desk.model.open()
                desk.model.selected = start
                // 0 is down and 1 is up.
                return [0, 0, 0, 1, 1, 1, 1, 0].map { step in
                    desk.press(codes[step], flags, letters[step])
                    let model = desk.model
                    return "\(String(describing: model.selected)) \(model.selectedRows.map(\.id)) \(model.isByKey)"
                }
            }
        }
        let arrows = walk([kVK_DownArrow, kVK_UpArrow], ["", ""])
        #expect(Set(arrows).count > 6)
        let codes = [kVK_ANSI_J, kVK_ANSI_K]
        #expect(walk(codes, ["J", "K"]) == arrows)
        #expect(walk(codes, ["J", "K"], [.shift, .capsLock]) == arrows)
        #expect(walk(codes, ["j", "k"], [.shift, .capsLock]) == arrows)
        // By the letter, as J and K alone: on Dvorak they are where C and V are.
        #expect(walk([kVK_ANSI_C, kVK_ANSI_V], ["J", "K"]) == arrows)
    }

    /// A check runs while you walk through the list. The next key must not act on a row you did not choose.
    @Test func theCursorStaysWhereItWasWhenACheckChangesTheList() {
        let desk = Desk(requests(key(1), key(2), key(3)))
        desk.model.open()
        let before = desk.listed
        desk.model.selected = .row(before[1])
        desk.take(requests(before[1], before[2]))
        #expect(desk.model.selected == .row(before[1]))
        desk.take(requests(before[2]))
        #expect(desk.model.selected == .row(before[2]), "its row is gone, so the one that took its place")
    }

    @Test func aFoldedRepositoryHidesItsRowsAndStaysFolded() {
        let desk = Desk(requests(key(1), key(2, "acme/api")))
        desk.model.open()
        desk.model.selected = .repository("acme/web")
        desk.press(kVK_Space)
        #expect(desk.listed == [key(2, "acme/api")])
        let again = desk.restarted()
        #expect(again.walk.map(\.id) == [key(2, "acme/api")])
        again.toggle("acme/web")
        #expect(Set(again.walk.map(\.id)) == [key(1), key(2, "acme/api")])
    }

    @Test func aSnoozeOutlivesARestart() {
        let desk = Desk(requests(key(1), key(2)))
        desk.model.open()
        desk.model.selected = .row(key(1))
        desk.press(kVK_Delete, .command)
        #expect(desk.restarted().walk.map(\.id) == [key(2)])
    }

    @Test func anotherAccountForgetsWhatYouSawButNotHowTheListLooked() {
        let desk = Desk(requests(key(1), key(2, "acme/api")))
        desk.model.open()
        desk.model.selected = .row(key(1))
        desk.press(kVK_Delete, .command)
        desk.model.toggle("acme/api")
        desk.take(requests(key(1), key(2, "acme/api")), login: "sam")
        #expect(desk.listed == [key(1)], "the snooze was the other account's, the fold is yours")
        #expect(desk.restarted().walk.map(\.id) == [key(1)])
    }

    /// Rule 8 in SECURITY.md: only pages on github.com open.
    @Test func aLinkAwayFromGitHubStaysClosedAndTheListSaysSo() {
        var snapshot = requests(key(1))
        snapshot.subjects[key(1)]?.url = URL(string: "https://example.com/acme/web/pull/1")!
        let desk = Desk(Snapshot())
        desk.take(snapshot)
        desk.model.open()
        desk.model.selected = .row(key(1))
        desk.press(kVK_Return)
        #expect(desk.visited.isEmpty)
        #expect(desk.model.isOpen)
        #expect(desk.model.footnote?.text == "Only links to GitHub open")
        #expect(desk.model.walk.map(\.isNew) == [true], "a PR that did not open is still news")
    }

    /// Rule 3 in SECURITY.md: PRty opens the page, and you send it.
    @Test func feedbackIsWrittenAndSentWithTheKeysAlone() async throws {
        let desk = Desk(Snapshot())
        desk.model.open()
        // Never on the screen.
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: PanelView(model: desk.model, maxHeight: 900))
        window.setContentSize(CGSize(width: PanelView.width, height: 900))
        func press(_ code: Int, _ flags: NSEvent.ModifierFlags = [], _ letter: String) {
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber,
                context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: false,
                keyCode: UInt16(code))!
            if !desk.model.press(event) { window.sendEvent(event) }
        }
        func wait(until isDone: () -> Bool) async throws {
            for _ in 0..<200 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        }

        press(kVK_ANSI_F, [.command, .shift], "f")
        try await wait { window.firstResponder is NSTextView }
        let text = try #require(window.firstResponder as? NSTextView, "the field has the keys")
        text.insertText("One", replacementRange: text.selectedRange())
        press(kVK_ANSI_J, .shift, "J")
        press(kVK_ANSI_K, .shift, "K")
        press(kVK_Return, .shift, "\r")
        text.insertText("Two", replacementRange: text.selectedRange())
        try await wait { desk.model.feedback == "OneJK\nTwo" }
        #expect(desk.model.feedback == "OneJK\nTwo")
        #expect(desk.visited.isEmpty, "a new line sends nothing")

        press(kVK_Return, [], "\r")
        try await wait { !desk.visited.isEmpty }
        #expect(desk.visited.count == 1)
        #expect(desk.model.feedback.isEmpty)
    }

    @Test func feedbackOpensThePageAndIsOnlyGoneThen() {
        let desk = Desk()
        desk.model.feedback = String(repeating: "a", count: 100_000)
        desk.model.sendFeedback()
        #expect(desk.visited.isEmpty)
        #expect(!desk.model.feedback.isEmpty, "too long for an address, so it is kept")
        desk.model.feedback = "The list is great"
        desk.model.sendFeedback()
        #expect(desk.visited.map(\.path) == ["/eggei/PRty/issues/new"])
        #expect(desk.model.feedback.isEmpty)
        #expect(desk.fake.requests.isEmpty)
    }
}

@MainActor @Suite struct TheGlow {
    /// The first list is no news.
    private func desk() -> Desk {
        let desk = Desk(Snapshot())
        desk.model.atNotch = true
        return desk
    }

    @Test func comesOnceForEachThingThatIsNew() {
        let desk = desk()
        desk.take(requests(key(1)))
        #expect(desk.model.glowing == [.reviews])
        desk.model.open()
        #expect(desk.model.glowing.isEmpty, "you are looking at it")
        desk.model.close()
        desk.take(requests(key(1)))
        #expect(desk.model.glowing.isEmpty)
        desk.take(requests(key(1), key(2)))
        #expect(desk.model.glowing == [.reviews])
    }

    @Test func goesOutWhenYouDealtWithItOnGitHub() {
        let desk = desk()
        desk.take(requests(key(1)))
        desk.take(Snapshot())
        #expect(desk.model.glowing.isEmpty)
    }

    @Test func doesNotComeForWhatYouBroughtBackYourself() {
        let desk = desk()
        desk.take(requests(key(1)))
        desk.model.open()
        desk.model.selected = .row(key(1))
        desk.press(kVK_Delete, .command)
        desk.press(kVK_ANSI_Z, .command, "z")
        #expect(desk.listed == [key(1)])
        #expect(desk.model.glowing.isEmpty)
    }

    @Test func staysOffWhenYouTurnedItOff() {
        let desk = desk()
        desk.model.glows = false
        desk.take(requests(key(1)))
        #expect(desk.model.glowing.isEmpty)
    }
}

@MainActor @Suite struct WhenACheckGoesWrong {
    @Test func aGoodCheckFillsTheList() async throws {
        let desk = Desk()
        desk.fake.find("user-review-requested:@me", [item(1)])
        #expect(desk.model.isFirstCheck)
        try await desk.check()
        #expect(desk.listed == [key(1)])
        #expect(desk.model.trouble == nil)
    }

    @Test func oneFailureRightAfterAGoodCheckIsNotShown() async throws {
        let desk = Desk(requests(key(1)))
        desk.fake.answer("/user", status: 500)
        try await desk.check()
        #expect(desk.model.trouble == nil)
        #expect(desk.listed == [key(1)])
    }

    @Test func anOldListSaysSoAndStays() async throws {
        var saved = Saved()
        saved.login = "me"
        saved.snapshot = requests(key(1))
        saved.memory.take(saved.snapshot, now: .now)
        saved.checkedAt = .now.addingTimeInterval(-3600)
        let desk = Desk(saved: saved)
        desk.fake.answer("/user", status: 500)
        try await desk.check()
        #expect(desk.model.isStale)
        #expect(desk.listed == [key(1)])
    }

    @Test func signedOutHidesTheListAndTheGlow() async throws {
        let desk = Desk(Snapshot())
        desk.model.atNotch = true
        desk.take(requests(key(1)))
        desk.fake.signOut()
        try await desk.check()
        #expect(desk.model.isSignedOut)
        #expect(desk.listed.isEmpty)
        #expect(desk.model.glowing.isEmpty)
    }

    /// GitHub makes the wait longer for those who go on asking.
    @Test func theLimitIsWaitedForEvenIfYouRefresh() async throws {
        let desk = Desk()
        desk.fake.answer("/user", status: 429, headers: ["Retry-After": "3600"])
        try await desk.check()
        #expect(desk.model.isStale)
        try await desk.check()
        #expect(desk.fake.requests.count == 1)
    }

    /// The running check may have read a PR before what you just did to it.
    @Test func aRefreshDuringACheckComesRightAfterIt() async throws {
        let desk = Desk()
        desk.fake.find("author:@me archived", [item(2, by: "me")])
        desk.fake.answer("/pulls/2", #"{"head":{"ref":"x","sha":"abc"},"base":{"ref":"main","sha":"def"}}"#)
        desk.model.refresh()
        #expect(desk.model.isChecking)
        try await desk.check()
        #expect(desk.fake.requests.filter { $0.url?.path == "/repos/acme/web/pulls/2" }.count == 2)
    }
}

@MainActor @Suite struct TheShortcut {
    private let desk = Desk()
    /// ⌃⇧⌘↵. Return is the same key on every keyboard.
    private let keys: NSEvent.ModifierFlags = [.control, .shift, .command]

    @Test func isRecordedAndKept() {
        var used: [Shortcut?] = []
        desk.model.useShortcut = {
            used.append($0)
            return true
        }
        desk.model.startRecording()
        #expect(used == [nil], "the old keys must not open the list while you press new ones")
        desk.press(kVK_Return, keys)
        #expect(desk.model.recording == .off)
        #expect(desk.model.shortcut.keys == ["⌃", "⇧", "⌘", "↵"])
        #expect(used.last == desk.model.shortcut)
        #expect(desk.restarted().shortcut == desk.model.shortcut)
    }

    @Test func escGoesBackToTheOldOne() {
        var used: Shortcut?
        desk.model.useShortcut = {
            used = $0
            return true
        }
        desk.model.startRecording()
        desk.press(kVK_Escape)
        #expect(desk.model.recording == .off)
        #expect(used == .standard)
    }

    @Test func keysThatAppsUseThemselvesAreRefused() {
        desk.model.startRecording()
        for flags: NSEvent.ModifierFlags in [[], .command, [.option, .shift]] {
            desk.press(kVK_Return, flags)
            guard case .refused = desk.model.recording else {
                Issue.record("\(flags) was taken")
                return
            }
        }
        #expect(desk.model.shortcut == .standard)
    }

    /// VoiceOver takes every key with ⌃⌥ before any app sees it.
    @Test func keysOfVoiceOverAreRefused() {
        for flags: NSEvent.ModifierFlags in [[.control, .option], [.control, .option, .command]] {
            desk.model.startRecording()
            desk.press(kVK_Return, flags)
            guard case .refused(let why) = desk.model.recording else {
                Issue.record("\(flags) was taken")
                return
            }
            #expect(why.contains("VoiceOver"))
        }
        #expect(!Shortcut.standard.isForVoiceOver)
        #expect(Shortcut.standard.problem == nil)
    }

    @Test func whoUsedPRtyBeforeKeepsTheOldKeys() {
        let saved = Saved(login: "me", checkedAt: .now)
        #expect(Desk(saved: saved).model.shortcut == .old)
        // Kept the first time too, so a new list does not get other keys at its second start.
        let new = Desk()
        #expect(new.model.shortcut == .standard)
        new.take(requests(key(1)))
        #expect(new.restarted().shortcut == .standard)
    }

    @Test func keysThatMacOSRefusesAreNotKept() {
        desk.model.useShortcut = { $0 == nil }
        desk.model.startRecording()
        desk.press(kVK_Return, keys)
        guard case .refused = desk.model.recording else {
            Issue.record("it was taken")
            return
        }
        #expect(desk.restarted().shortcut == .standard)
    }
}

@MainActor @Suite struct TheSavedList {
    @Test func aBrokenFileStartsOver() throws {
        _ = home
        var saved = Saved()
        saved.login = "me"
        saved.write()
        #expect(Saved.load().login == "me")
        try Data("{".utf8).write(to: Saved.folder.appending(path: "state.json"))
        #expect(Saved.load().login == nil)
    }

    /// It has the titles of private PRs in it.
    @Test func onlyYouCanReadIt() throws {
        let folder = try FileManager.default.attributesOfItem(atPath: home.path)
        #expect(folder[.posixPermissions] as? Int == 0o700)
    }
}
