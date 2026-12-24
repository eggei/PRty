import AppKit
import Network
import Observation
import PRtyCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// What the list asks of its window.
@MainActor
protocol ListWindow: AnyObject {
    /// Top left.
    var corner: CGPoint { get }
    func focus()
    /// The mouse moved, with its button down.
    func drag()
    func drop()
    /// The list is about to change its height, and shows it as a movement.
    func makeRoom()
}

/// Everything the windows show, and everything you can do.
@MainActor @Observable
final class AppModel {
    enum Page { case list, settings }
    typealias Tab = PRtyCore.Tab
    enum Recording: Equatable {
        case off, waiting
        case refused(String)
    }

    private(set) var board = Board()
    private(set) var login: String?
    private(set) var checkedAt: Date?
    private(set) var trouble: Trouble?
    private(set) var isChecking = false
    /// Light at the notch: something new arrived on these tabs and you have not looked yet. Each has its color.
    private(set) var glowing: Set<Tab> = []
    private(set) var isOpen = false
    /// The list stays open until you click its x.
    private(set) var isPinned: Bool
    var page = Page.list
    private(set) var tab: Tab { didSet { saved.memory.tab = tab } }
    /// The repositories that are folded, on each tab.
    private var folded: [Tab: Set<String>] { didSet { saved.memory.folded = folded } }
    var selected: Stop?
    /// The keys of Refresh and Settings show while ⌘ is held.
    var holdsCommand = false
    /// The tabs whose section at the bottom is open: Reviewed, or Merged on Mine.
    private(set) var openDone: Set<Tab> = []
    var showsDone: Bool { openDone.contains(tab) }
    /// The footer lists every key.
    private(set) var showsKeys = false
    /// Settings lists every key too, at its end.
    private(set) var showsKeyList = false
    /// The PRs selected to act on together. `selected` is the cursor.
    private(set) var selection = Selection()
    /// For a moment in the footer: "Link copied", or why a row could not be selected.
    private(set) var footnote: Footnote?
    /// Snooze and Clear take a PR out of sight with one key, so the footer offers the way back for a moment.
    private(set) var offer: Offer?
    /// The keyboard moved the cursor last, so it has a ring. The mouse shows where it is itself.
    private(set) var isByKey = false
    /// Set when the arrow keys move the selection, so the list can scroll to it.
    private(set) var reveal: Stop?
    private(set) var recording = Recording.off
    private(set) var opensAtLogin = false
    private(set) var loginNeedsApproval = false
    var hasNotch = true

    var atNotch: Bool {
        didSet {
            defaults.set(atNotch, forKey: "atNotch")
            if !atNotch { glowing = [] }
        }
    }
    var glows: Bool {
        didSet {
            defaults.set(glows, forKey: "glows")
            if !glows { glowing = [] }
        }
    }
    private(set) var shortcut: Shortcut
    var chatCommand: String { didSet { defaults.set(chatCommand, forKey: "chatCommand") } }
    private(set) var terminal: TerminalChoice { didSet { defaults.set(terminal.saved, forKey: "terminal") } }
    var ownTerminal: String { didSet { defaults.set(ownTerminal, forKey: "ownTerminal") } }
    /// Everything the list and Settings show grows with it.
    var textSize: TextSize {
        didSet {
            defaults.set(textSize.rawValue, forKey: "textSize")
            Scale.shared.size = textSize
        }
    }
    /// VoiceOver is on, so what happens is also said.
    var hasVoiceOver = false
    var theme: ThemeChoice { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    var nap: Nap { didSet { defaults.set(nap.rawValue, forKey: "nap") } }
    /// How long your merged PRs stay on Mine.
    var mergedFor: MergedFor {
        didSet {
            defaults.set(mergedFor.rawValue, forKey: "mergedFor")
            show()
            // While it was off, no check looked for them.
            if oldValue == .never, mergedFor != .never, !isSignedOut { check() }
        }
    }
    /// What you write under Feedback in Settings, until it is on GitHub's page.
    var feedback = ""
    /// The keys go to that text.
    var isAtFeedback = false
    var interval: Interval {
        didSet {
            defaults.set(interval.rawValue, forKey: "interval")
            // At once, not after the old wait: from the last check, or now if that is past.
            if trouble == nil, !isChecking, !isAsleep, let checkedAt {
                wait(until: checkedAt.addingTimeInterval(interval.delay(isLow: isLow)))
            }
        }
    }
    /// Why the last chat did not open.
    private(set) var chatTrouble: String?
    /// Where chats about each repository start, by "owner/repo": chosen when a chat asked, or in Settings.
    private(set) var folders: [String: String] { didSet { saved.memory.folders = folders } }
    /// The chat commands of repositories that have one of their own, by "owner/repo". Only you write them, in Settings.
    private(set) var commands: [String: String] { didSet { saved.memory.commands = commands } }
    /// The chats whose window is still open.
    private var openChats: Set<Key> = []

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var saved: Saved
    @ObservationIgnored private var checker: Checker
    @ObservationIgnored private var next: Task<Void, Never>?
    @ObservationIgnored private var glowEnd: Task<Void, Never>?
    @ObservationIgnored private var footnoteEnd: Task<Void, Never>?
    @ObservationIgnored private var offerEnd: Task<Void, Never>?
    /// What the list moves with right now, for the heights it only learns after a change. Nil when they jump.
    @ObservationIgnored private(set) var motion: Motion.Change?
    @ObservationIgnored private var isTryingGlow = false
    @ObservationIgnored private var isAsleep = false
    /// You asked for a refresh that has not started yet.
    @ObservationIgnored private var wantsAll = false
    /// Few of GitHub's requests were left at the last check.
    @ObservationIgnored private var isLow = false
    @ObservationIgnored private var wroteAt = Date.distantPast
    /// After Tab, Space and Enter belong to the focused button.
    @ObservationIgnored private var isTabbing = false
    /// What was selected on the other tab.
    @ObservationIgnored private var other: Stop?
    /// The list has the keys, so you are looking at it.
    @ObservationIgnored private var isFocused = false
    /// How tall the list is, with its header and footer.
    @ObservationIgnored var height: CGFloat = 0
    /// Where the list was put, as the top left corner. Nil under the notch.
    @ObservationIgnored var corner: CGPoint?
    @ObservationIgnored weak var window: (any ListWindow)?
    @ObservationIgnored private let network = NWPathMonitor()
    @ObservationIgnored private var voiceOver: NSKeyValueObservation?
    /// Says a line to someone who uses VoiceOver. True for the one the list opens with.
    @ObservationIgnored var voice: (String, Bool) -> Void = { _, _ in }
    /// The list closed because another app comes to the front: a browser, a terminal, or what you clicked.
    @ObservationIgnored private(set) var isLeaving = false
    /// How much was new at the last check.
    @ObservationIgnored private var found = 0
    /// The check that runs is one you asked for.
    @ObservationIgnored private var isAnswering = false
    /// Registers the shortcut, or nothing while new keys are recorded.
    @ObservationIgnored var useShortcut: (Shortcut?) -> Bool = { _ in true }
    /// Opens a link in the browser. False when it is not a page on GitHub, and nothing opened.
    @ObservationIgnored var visit: (URL) -> Bool = { Browser.open($0) }
    /// The sound for something that cannot be done.
    @ObservationIgnored var beep: () -> Void = { NSSound.beep() }

    init(saved: Saved = .load(), defaults: UserDefaults = .standard, github: GitHub = GitHub()) {
        self.saved = saved
        self.defaults = defaults
        atNotch = defaults.object(forKey: "atNotch") as? Bool ?? false
        glows = defaults.object(forKey: "glows") as? Bool ?? true
        shortcut = AppModel.shortcut(in: defaults, isNew: saved.checkedAt == nil)
        chatCommand = defaults.string(forKey: "chatCommand") ?? ChatCommand.standard
        terminal = TerminalChoice(defaults.string(forKey: "terminal"))
        ownTerminal = defaults.string(forKey: "ownTerminal") ?? ""
        theme = defaults.string(forKey: "theme").flatMap(ThemeChoice.init) ?? .system
        textSize = TextSize(rawValue: defaults.integer(forKey: "textSize")) ?? .standard
        nap = Nap(rawValue: defaults.integer(forKey: "nap")) ?? .day
        mergedFor = (defaults.object(forKey: "mergedFor") as? Int).flatMap(MergedFor.init) ?? .standard
        interval = Interval(rawValue: defaults.integer(forKey: "interval")) ?? .standard
        checker = Checker(login: saved.login, snapshot: saved.snapshot, github: github)
        (folders, commands) = (saved.memory.folders, saved.memory.commands)
        login = saved.login
        checkedAt = saved.checkedAt
        (tab, folded) = (saved.memory.tab, saved.memory.folded)
        (isPinned, corner) = (saved.memory.pinnedAt != nil, saved.memory.pinnedAt)
        if let login {
            board = Board(saved.snapshot, memory: saved.memory, me: login, mergedSince: mergedFor.since(.now))
        }
        Scale.shared.size = textSize
    }

    /// The keys you chose. Who used PRty before ⌃⇧⌘P keeps ⌃⌥⌘P, and either is saved, so it never changes by itself.
    private static func shortcut(in defaults: UserDefaults, isNew: Bool) -> Shortcut {
        if let saved = defaults.data(forKey: "shortcut").flatMap({ try? JSONDecoder().decode(Shortcut.self, from: $0) })
        {
            return saved
        }
        let first = isNew && !defaults.bool(forKey: "askedForLogin") ? Shortcut.standard : .old
        defaults.set(try? JSONEncoder().encode(first), forKey: "shortcut")
        return first
    }

    // MARK: What the windows ask

    var isFirstCheck: Bool { checkedAt == nil && !isSignedOut }
    var isSignedOut: Bool { trouble == .signedOut || trouble == .noCLI }
    /// The list is old: GitHub cannot be reached or asks to wait.
    var isStale: Bool { trouble != nil && !isSignedOut }
    var usesNotch: Bool { atNotch && hasNotch }
    /// What the arrow keys walk, from top to bottom.
    var stops: [Stop] {
        guard !isSignedOut, !isFirstCheck else { return [] }
        return board.repositories(tab).stops(folded: folded[tab] ?? [])
            + (showsDone ? board.done(tab).map { .row($0.id) } : [])
    }
    /// The rows among them.
    var walk: [Row] {
        let rows = Dictionary(board.rows.map { ($0.id, $0) }) { first, _ in first }
        return stops.compactMap { $0.row.flatMap { rows[$0] } }
    }
    var selectedRow: Row? { walk.first { $0.id == selected?.row } }
    func isFolded(_ repository: String) -> Bool { folded[tab]?.contains(repository) == true }
    var summary: String {
        if trouble == .noCLI { return "PRty: GitHub CLI is missing" }
        if isSignedOut { return "PRty: GitHub CLI is signed out" }
        if isFirstCheck { return trouble == nil ? "Checking GitHub…" : "Can’t reach GitHub" }
        let parts = [
            board.waiting.isEmpty ? nil : "\(board.waiting.count) waiting on you",
            board.news.isEmpty ? nil : "\(board.news.count) of your PRs with news",
        ].compactMap { $0 }
        return parts.isEmpty ? "Nothing waiting on you" : parts.joined(separator: ", ")
    }

    // MARK: What VoiceOver says

    /// The count, at the notch or in the menu bar.
    var spokenSummary: String {
        // Read again after every check, so an old list tells its age of now.
        _ = isChecking
        if let trouble, isSignedOut || isFirstCheck { return "PRty. \(spoken(trouble))" }
        if isFirstCheck { return "PRty. Checking." }
        let waits = board.count == 0 ? "Nothing waiting for you." : "\(board.count) waiting for you."
        guard isStale, let checkedAt else { return "PRty. \(waits)" }
        return "PRty. \(waits) \(Spoken.checked(Age(of: checkedAt, now: .now)))"
    }

    var spokenShortcut: String {
        let keys = "Shortcut to open PRty. \(Spoken.keys(shortcut.keys))."
        return shortcut.isForVoiceOver && hasVoiceOver
            ? "\(keys) VoiceOver uses these keys itself, so they do nothing while it is on." : keys
    }

    /// Only while VoiceOver is on.
    private func speak(_ lines: String?..., isOpening: Bool = false) {
        guard hasVoiceOver else { return }
        let text = lines.compactMap { $0 }.joined(separator: " ")
        if !text.isEmpty { voice(text, isOpening) }
    }

    private func spoken(_ trouble: Trouble) -> String {
        let old = checkedAt.map { " " + Spoken.old(Age(of: $0, now: .now)) } ?? ""
        return switch trouble {
        case .offline: "No connection.\(old)"
        case .failed: "GitHub did not answer.\(old)"
        case .limited: "GitHub asks PRty to wait a while.\(old)"
        case .noCLI: "GitHub is not set up yet."
        case .signedOut: "You are signed out of GitHub."
        }
    }

    /// The row or the heading under the cursor.
    private var spokenCursor: String? {
        switch selected {
        case .row: selectedRow?.spoken(on: tab, now: .now)
        case .repository(let name): spokenHeading(name)
        case nil: nil
        }
    }

    private func spokenHeading(_ name: String) -> String? {
        board.repositories(tab).first { $0.id == name }?.spoken(isFolded: isFolded(name))
    }

    /// What waits on this tab, and the row you are on.
    private var spokenList: String {
        if let chatTrouble { return chatTrouble }
        if let trouble, isSignedOut || isFirstCheck { return spoken(trouble) }
        if isFirstCheck { return "Checking." }
        return [Spoken.waiting(board, on: tab), trouble.map(spoken), spokenCursor].compactMap { $0 }
            .joined(separator: " ")
    }

    /// VoiceOver went to a row or a heading by itself, so the keys of the list are for that one.
    func read(_ stop: Stop) {
        guard selected != stop, stops.contains(stop) else { return }
        (selected, isByKey) = (stop, true)
    }

    // MARK: Motion

    /// Makes a change that shows on the screen as a movement.
    private func move(waits: Bool = false, _ change: () -> Void) {
        guard !Motion.isOff else { return change() }
        let new = Motion.Change(delay: waits ? Motion.wait : 0)
        motion = new
        window?.makeRoom()
        DispatchQueue.main.asyncAfter(deadline: .now() + new.lasts) { [weak self] in
            if self?.motion === new { self?.motion = nil }
        }
        var transaction = Transaction(animation: new.animation)
        transaction.waits = waits
        withTransaction(transaction, change)
    }

    /// Goes to Settings, or back to the list.
    func turn(to new: Page) {
        isAtFeedback = false
        move { (page, showsKeyList) = (new, false) }
        if isOpen { speak(new == .settings ? "Settings." : spokenList) }
    }

    /// To the text under Feedback in Settings, from anywhere in the app.
    func writeFeedback() {
        if page != .settings { turn(to: .settings) }
        isAtFeedback = true
    }

    func toggleKeyList() { move(waits: showsKeyList) { showsKeyList.toggle() } }

    // MARK: Checking

    func start() {
        hasVoiceOver = NSWorkspace.shared.isVoiceOverEnabled
        voiceOver = NSWorkspace.shared.observe(\.isVoiceOverEnabled) { [weak self] _, _ in
            Task { @MainActor in self?.hasVoiceOver = NSWorkspace.shared.isVoiceOverEnabled }
        }
        let center = NSWorkspace.shared.notificationCenter
        for (name, sleeps) in [
            (NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false),
            (NSWorkspace.willSleepNotification, true), (NSWorkspace.didWakeNotification, false),
        ] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sleep(sleeps) }
            }
        }
        network.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            Task { @MainActor in
                // Only when something went wrong: every change of network would be too many checks.
                if isOnline, self?.trouble == .offline { self?.check() }
            }
        }
        network.start(queue: .global(qos: .utility))
        check()
    }

    private func sleep(_ sleeps: Bool) {
        guard sleeps != isAsleep else { return }
        isAsleep = sleeps
        if sleeps { next?.cancel() } else { check() }
    }

    /// You asked for it, so everything is read again. While a check runs or GitHub asks to wait, that comes right after.
    func refresh() {
        wantsAll = true
        check()
        if isChecking { speak("Checking.") } else if let trouble { speak(spoken(trouble)) }
    }

    /// The app asks by itself: quiet PRs are read in turns.
    private func check() {
        guard !isChecking else { return }
        // Asking again before the limit ends only makes it longer.
        if case .limited(let until) = trouble, until > .now { return wait(until: until) }
        next?.cancel()
        isChecking = true
        let all = wantsAll
        wantsAll = false
        isAnswering = all
        Task {
            let (wasFirst, old) = (isFirstCheck, trouble)
            var delay = interval.delay(isLow: isLow)
            do {
                let result = try await checker.check(
                    floor: saved.memory.floor(now: .now), merged: mergedFor != .never, all: all)
                // The first list is read out as a whole, not as news.
                isAnswering = all || wasFirst && isFocused
                take(result)
                if wasFirst, isFocused { speak(spokenList) } else if all { speak(Spoken.found(found)) }
                isLow = result.isLow
                delay = interval.delay(isLow: isLow)
            } catch let found as Trouble {
                // One failed check is no news. Try again soon before saying so.
                switch found {
                case .offline, .failed:
                    if interval.isRecent(checkedAt, now: .now) { delay = 10 } else { trouble = found }
                case .limited(let until):
                    trouble = found
                    delay = max(5, until.timeIntervalSinceNow)
                case .noCLI, .signedOut:
                    trouble = found
                    glowing = []
                }
                if all || isFocused && trouble != nil && old == nil { speak(spoken(found)) }
            } catch {}
            (isChecking, isAnswering) = (false, false)
            // A snooze also ends while GitHub cannot be reached.
            if login != nil, saved.memory.wake(now: .now) { show() }
            guard !isAsleep else { return }
            if wantsAll { check() } else { wait(until: .now.addingTimeInterval(delay)) }
        }
    }

    private func wait(until time: Date) {
        next?.cancel()
        next = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(1, time.timeIntervalSinceNow)))
            if !Task.isCancelled { self?.check() }
        }
    }

    func take(_ result: Checker.Result) {
        if saved.login != nil, saved.login != result.login {
            saved = Saved()
            // How you left the list has nothing to do with the account.
            (saved.memory.tab, saved.memory.folded) = (tab, folded)
            // Neither have your checkouts and their commands.
            (saved.memory.folders, saved.memory.commands) = (folders, commands)
        }
        saved.login = result.login
        saved.snapshot = result.snapshot
        saved.memory.take(result.snapshot, now: .now)
        for (key, at) in result.read { saved.memory.acknowledge(key, upTo: at) }
        saved.checkedAt = .now
        login = result.login
        let hadList = checkedAt != nil && trouble == nil
        checkedAt = .now
        trouble = nil
        show(moves: hadList)
        // The list hardly changes, so do not write it at every check.
        if Date.now.timeIntervalSince(wroteAt) > 600 { write() }
    }

    /// Sorts the list again after a check or a click. `then` is part of the same change: a row that comes in does not see a cursor that moves right after it.
    private func show(moves: Bool = true, then: () -> Void = {}) {
        let before = stops
        let old = board
        let new = Board(saved.snapshot, memory: saved.memory, me: login ?? "", mergedSince: mergedFor.since(.now))
        // A row that goes to another place leaves the old one too.
        let left = old.repositories(tab).stops(folded: [])
        let stay = new.repositories(tab).stops(folded: [])
        func change() {
            board = new
            let after = stops
            // The selected row moved away: take the one that slid into its place.
            if selected.map(after.contains) != true { selected = after.follower(of: selected, in: before) }
            keepSelection()
            then()
        }
        if moves {
            move(
                waits: left.filter(stay.contains) != stay.filter(left.contains) || !Set(left).isSubset(of: stay), change
            )
        } else {
            change()
        }
        let fresh = saved.memory.announce(board)
        found = fresh.count
        if !fresh.isEmpty { glow(board.tabs(of: fresh)) }
        // As with the glow, but also without a notch. With the list open you hear it anyway.
        if glows || isFocused, !isAnswering { speak(Spoken.arrived(fresh)) }
        // A color goes out once you dealt with all of its news on GitHub.
        if !isTryingGlow, !glowing.isSubset(of: board.tabsWithNew) { glowing.formIntersection(board.tabsWithNew) }
        if old.waiting.map(\.signature) != board.waiting.map(\.signature)
            || old.news.map(\.signature) != board.news.map(\.signature)
            || old.reviewed.map(\.id) != board.reviewed.map(\.id) || old.merged.map(\.id) != board.merged.map(\.id)
        {
            write()
        }
    }

    /// Settings: your feedback as an issue on GitHub, which you read and send in the browser.
    var feedbackURL: URL? {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        return Feedback.url(
            feedback, version: AppModel.version,
            system: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)")
    }

    func sendFeedback() {
        guard let url = feedbackURL else { return }
        guard visit(url) else { return refuseLink() }
        feedback = ""
        close(forAnotherApp: true)
    }

    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0" }

    func write() {
        wroteAt = .now
        saved.memory.pinnedAt = isPinned ? corner : nil
        saved.write()
    }

    private func glow(_ tabs: Set<Tab>) {
        guard glows, usesNotch else { return }
        glowing = isTryingGlow ? tabs : glowing.union(tabs)
        isTryingGlow = false
        glowEnd?.cancel()
        // You are looking at the list already, so a moment is enough. A pinned one can be open without you.
        if isFocused { endGlowSoon() }
    }

    /// The button in Settings: the same light for a moment, with nothing new and also when the glow is off.
    func tryGlow() {
        guard usesNotch else { return }
        glowing = board.tabsWaiting.isEmpty ? [.reviews] : board.tabsWaiting
        isTryingGlow = true
        endGlowSoon()
    }

    private func endGlowSoon() {
        glowEnd?.cancel()
        glowEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(7))
            guard !Task.isCancelled, let self else { return }
            glowing = []
            isTryingGlow = false
        }
    }

    // MARK: The list

    func open() {
        guard !isOpen else {
            window?.focus()
            return
        }
        page = .list
        openDone = []
        (showsKeys, showsKeyList) = (false, false)
        footnote = nil
        selection.clear()
        selected = stops.start
        isByKey = false
        other = nil
        // While VoiceOver is on it has no end of its own.
        if hasVoiceOver { withdrawOffer() }
        isLeaving = false
        isOpen = true
        catchUp()
    }

    /// Closes the list, or only leaves it if it is pinned.
    func close(forAnotherApp: Bool = false) {
        // The window says that it lost the keys after it closed too.
        if isOpen { isLeaving = forAnotherApp }
        if recording != .off { stopRecording() }
        chatTrouble = nil
        holdsCommand = false
        guard !isPinned else { return }
        isOpen = false
        corner = nil
        selection.clear()
    }

    /// A pinned list only comes to the front.
    func toggle() { isOpen && !isPinned ? close() : open() }

    func togglePin() {
        if !isPinned, corner == nil { corner = window?.corner }
        isPinned.toggle()
        speak(isPinned ? "Pinned. The list stays open." : "Not pinned any more.")
        write()
    }

    /// The x of a pinned list, the only thing that closes it.
    func unpinAndClose() {
        togglePin()
        close()
    }

    func look() {
        isFocused = true
        // A pinned list was open before.
        catchUp()
        speak("PRty.", page == .settings ? "Settings." : spokenList, isOpening: true)
    }

    /// The keys went to another window.
    func lookAway() {
        isFocused = false
        close(forAnotherApp: true)
    }

    /// What can have changed while you did not look, and the glow, which has done its work.
    private func catchUp() {
        isTabbing = false
        findOpenChats()
        readLoginItem()
        glowing = []
        isTryingGlow = false
        glowEnd?.cancel()
    }

    private func open(_ row: Row) {
        withdrawOffer()
        guard visit(row.url) else { return refuseLink() }
        close(forAnotherApp: true)
        saved.memory.open(row, in: saved.snapshot)
        show()
        write()
    }

    // MARK: What you can do with a row

    func actions(on row: Row) -> [RowAction] { row.actions(on: tab, canResume: canResume(row.id)) }

    /// The selected rows, in the order of the list.
    var selectedRows: [Row] { walk.filter { selection.contains($0.id) } }

    /// What the menu of a row offers: for all selected rows when it is one of several.
    func menuActions(on row: Row) -> [RowAction] {
        selection.actions(for: row, among: selectedRows + [row], on: tab, canResume: canResume(row.id))
    }

    /// The rows a key or the menu of `row` acts on.
    func rows(for row: Row, always: Bool = false) -> [Row] {
        let keys = selection.rows(for: row.id, always: always)
        return keys == [row.id] ? [row] : selectedRows.filter { keys.contains($0.id) }
    }

    /// A key or a menu: on all selected rows when `row` is one of several, otherwise on it alone.
    func act(_ action: RowAction, on row: Row, always: Bool = false) {
        switch action {
        case .select: return select(row.id, true)
        case .unselect: return select(row.id, false)
        case .unselectAll: return unselectAll()
        default: break
        }
        let rows = rows(for: row, always: always)
        if rows.count > 1 { run(action, on: rows) } else { run(action, on: rows.first ?? row) }
    }

    /// A menu can hold a row that has left the list meanwhile. The action is still about that PR.
    func run(_ action: RowAction, on row: Row) {
        let rows = walk
        let at = rows.firstIndex { $0.id == row.id }
        let next = at.flatMap { i in i + 1 < rows.count ? rows[i + 1] : i > 0 ? rows[i - 1] : nil }
        let before = saved.memory
        let place = place
        switch action {
        case .open: return open(row)
        case .chat, .resume: return chat(about: row)
        case .copyLink: return copyLinks(of: [row])
        case .openStack(let number): return openStack(number, of: row.id)
        case .snooze:
            saved.memory.snooze(row.id, for: nap, now: .now)
            offer(
                Undo(nap.done(1), of: [row.id], from: before, to: saved.memory), at: place,
                spoken: nap.spoken(1))
        case .wake:
            withdrawOffer()
            saved.memory.unsnooze(row.id)
            speak("Back in the list.")
            // It is back because you said so, so nothing glows for it.
            _ = saved.memory.announce(Board(saved.snapshot, memory: saved.memory, me: login ?? ""))
        case .clear:
            saved.memory.open(row, in: saved.snapshot)
            offer(
                Undo(clearedText(1, ofSelection: false), of: [row.id], from: before, to: saved.memory), at: place,
                spoken: Spoken.cleared(1))
        case .select, .unselect, .unselectAll: return act(action, on: row)
        }
        show {
            // A review request only loses its dot. Anything else has moved, so go on with the next row.
            if let next, action != .clear || board.row(row.id)?.reason != row.reason,
                walk.contains(where: { $0.id == next.id })
            {
                selected = .row(next.id)
            }
        }
        reveal = selected
        write()
    }

    /// The same on several rows of one repository. Afterwards nothing is selected, unless the links were only copied.
    private func run(_ action: RowAction, on rows: [Row]) {
        let before = saved.memory
        let place = place
        switch action {
        case .copyLink: return copyLinks(of: rows)
        case .openStack(let number): return openStack(number, of: rows[0].id)
        case .chat, .resume: chat(about: rows)
        case .open:
            withdrawOffer()
            let opened = rows.filter { visit($0.url) }
            for row in opened { saved.memory.open(row, in: saved.snapshot) }
            if opened.count < rows.count { refuseLink() } else { close(forAnotherApp: true) }
        case .snooze:
            let rows = rows.filter { $0.snooze == nil }
            for row in rows { saved.memory.snooze(row.id, for: nap, now: .now) }
            offer(
                Undo(nap.done(rows.count), of: rows.map(\.id), from: before, to: saved.memory), at: place,
                spoken: nap.spoken(rows.count))
        case .wake:
            withdrawOffer()
            for row in rows { saved.memory.unsnooze(row.id) }
            speak("\(rows.count) back in the list.")
            _ = saved.memory.announce(Board(saved.snapshot, memory: saved.memory, me: login ?? ""))
        case .clear:
            let rows = rows.filter(\.isClearable)
            for row in rows { saved.memory.open(row, in: saved.snapshot) }
            offer(
                Undo(clearedText(rows.count, ofSelection: true), of: rows.map(\.id), from: before, to: saved.memory),
                at: place, spoken: Spoken.cleared(rows.count))
        case .select, .unselect, .unselectAll: return
        }
        // The bar under the list leaves with the rows.
        move(waits: true) { selection.clear() }
        show()
        reveal = selected
        write()
    }

    // MARK: Undo

    /// Where you were in the list.
    struct Place {
        fileprivate var tab: Tab
        fileprivate var cursor: Stop?
        fileprivate var selection: Selection
    }

    /// What ⌘Z takes back, and where you were.
    struct Offer {
        var undo: Undo
        fileprivate var place: Place
    }

    private var place: Place { Place(tab: tab, cursor: selected, selection: selection) }

    private func offer(_ undo: Undo, at place: Place, spoken: String) {
        speak(Spoken.done(spoken))
        withAnimation(Motion.isOff ? nil : Motion.light) {
            footnote = nil
            offer = Offer(undo: undo, place: place)
        }
        offerEnd?.cancel()
        // Listening takes longer than reading, so then it stays until you go on with something else.
        guard !hasVoiceOver else { return }
        offerEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Undo.lasts))
            if !Task.isCancelled { self?.withdrawOffer() }
        }
    }

    /// The time is up, or you went on with something else.
    private func withdrawOffer() {
        offerEnd?.cancel()
        guard offer != nil else { return }
        withAnimation(Motion.isOff ? nil : Motion.light) { offer = nil }
    }

    /// Takes back the last Snooze or Clear: the PRs, the cursor and what was selected.
    func undo() {
        guard let offer else { return }
        withdrawOffer()
        offer.undo.putBack(in: &saved.memory)
        // It is no news: you have seen it.
        _ = saved.memory.announce(Board(saved.snapshot, memory: saved.memory, me: login ?? ""))
        show(offer.place.tab)
        show {
            selection = offer.place.selection
            keepSelection()
            if let cursor = offer.place.cursor, stops.contains(cursor) { selected = cursor }
        }
        reveal = selected
        speak("Undone.")
        write()
    }

    // MARK: Selecting several rows

    /// ⌘→ and ⌘←, or Select and Unselect in the menu.
    func select(_ key: Key, _ on: Bool) {
        if !on { return pick { $0.remove(key) } }
        if !pick({ $0.add(key) }) { refuseSelection() }
    }

    /// Checks, lights and the bar under the list come and go. The rows stay where they are.
    @discardableResult
    private func pick<Result>(_ change: (inout Selection) -> Result) -> Result {
        var new = selection
        let result = change(&new)
        if new != selection {
            move(waits: new.isEmpty) { selection = new }
            speak(Spoken.selected(selection.count))
        }
        return result
    }

    /// A click opens the row. With ⌘ it selects the row or unselects it, with ⇧ it selects the rows up to it.
    func click(_ row: Row) {
        switch NSApp.currentEvent?.modifierFlags.intersection(Shortcut.modifiers) ?? [] {
        case .command: toggleSelection(row.id)
        case .shift: extendSelection(to: row.id)
        default: run(.open, on: row)
        }
    }

    /// ⌘-click.
    func toggleSelection(_ key: Key) {
        selected = .row(key)
        if !pick({ $0.toggle(key) }) { refuseSelection() }
    }

    /// ⇧↑ ⇧↓, from the cursor to the next row of its repository.
    private func extendSelection(_ step: Int) {
        guard let key = selected?.row, let block = block(of: key) else { return }
        guard let to = pick({ $0.extend(from: key, by: step, in: block) }) else { return refuseSelection() }
        selected = .row(to)
        isByKey = true
        reveal = selected
    }

    /// ⇧-click, from the cursor or from where the range started.
    func extendSelection(to key: Key) {
        guard let block = block(of: key) else { return }
        let from = selected?.row
        if !pick({ $0.extend(from: from, to: key, in: block) }) { return refuseSelection() }
        selected = .row(key)
    }

    func unselectAll() { pick { $0.clear() } }

    private func refuseSelection() {
        beep()
        if let refusal = selection.refusal, let repository = selection.repository {
            say(refusal, spoken: "Unselect \(Spoken.name(repository)) first.")
        }
    }

    /// The rows next to `key` in its repository, that ⇧↑ ⇧↓ go through.
    private func block(of key: Key) -> [Key]? {
        selectionBlocks(board.repositories(tab), folded: folded[tab] ?? [], done: showsDone ? board.done(tab) : [])
            .first { $0.contains(key) }
    }

    private func keepSelection() { selection.keep(Set(walk.map(\.id))) }

    /// What starts the chats about a repository.
    func command(for repo: String) -> ChatCommand { ChatCommand(for: repo, own: commands, general: chatCommand) }

    private func canResume(_ key: Key) -> Bool {
        openChats.contains(key) || command(for: key.repo).resumes && known(key) != nil
    }

    /// The chat Claude Code can go on with.
    private func known(_ key: Key) -> Chat? {
        saved.memory.chats[key].flatMap {
            $0.session != nil && $0.folder.map(FileManager.default.fileExists(atPath:)) == true ? $0 : nil
        }
    }

    private func findOpenChats() { openChats = Set(saved.memory.chats.keys.filter(Terminal.isOpen)) }

    /// Brings the PR's chat to the front, goes on with it, or starts one.
    private func chat(about row: Row) {
        let key = row.id
        let command = self.command(for: key.repo)
        let tab = tab
        let last = known(key)
        let old = command.resumes ? last : nil
        let prompt = chatPrompt(row.subject.url, stack: saved.snapshot.stack(of: key))
        withdrawOffer()
        close(forAnotherApp: true)
        Task {
            if await Terminal.show(key, else: terminal) { return }
            var folder = old?.folder
            if folder == nil { folder = await Checkout.find(key.repo, chosen: checkout(of: key.repo, in: folders)) }
            if folder == nil {
                folder = await Checkout.ask(key.repo)
                keep(folder, for: key.repo)
            }
            guard let folder else { return comeBack(to: key, on: tab) }
            var chat = Chat(startedAt: .now, session: command.resumes ? old?.session ?? UUID() : nil, folder: folder)
            do {
                try await Terminal.start(
                    [key], command.lines(prompt, chat: chat, isAgain: old != nil), folder: folder, in: terminal,
                    own: ownTerminal)
                // This command cannot go on with the chat of Claude Code. Keep that one for when you go back to it.
                if !command.resumes, let last { (chat.session, chat.folder) = (last.session, last.folder) }
                saved.memory.chats[key] = chat
                findOpenChats()
                write()
            } catch {
                comeBack(to: key, on: tab)
                chatTrouble =
                    (error as? Terminal.Failure)?.text ?? "The chat didn’t open. Choose another terminal, or try again."
            }
        }
    }

    /// One new chat with the links of several PRs, in the checkout of their repository. It is never resumed, so it is not kept.
    private func chat(about rows: [Row]) {
        let repo = rows[0].id.repo
        let keys = rows.map(\.id)
        let tab = tab
        let lines = command(for: repo).lines(chatPrompt(rows.map(\.subject.url)), chat: nil, isAgain: false)
        withdrawOffer()
        close(forAnotherApp: true)
        Task {
            var folder = await Checkout.find(repo, chosen: checkout(of: repo, in: folders))
            if folder == nil {
                folder = await Checkout.ask(repo)
                keep(folder, for: repo)
            }
            guard let folder else { return comeBack(to: keys[0], on: tab) }
            do {
                try await Terminal.start(
                    keys, lines, title: chatTitle(count: keys.count, repo: repo), folder: folder, in: terminal,
                    own: ownTerminal)
            } catch {
                comeBack(to: keys[0], on: tab)
                chatTrouble =
                    (error as? Terminal.Failure)?.text ?? "The chat didn’t open. Choose another terminal, or try again."
            }
        }
    }

    /// The repositories Settings lists: those with a folder, or with a command of their own.
    var checkouts: [String] {
        Set(folders.keys).union(commands.keys).sorted { ($0.lowercased(), $0) < ($1.lowercased(), $1) }
    }

    /// Keeps a folder under the spelling already kept, so a repository is listed once. Nil forgets it.
    private func keep(_ folder: String?, for repo: String) {
        let name = checkouts.first { $0.lowercased() == repo.lowercased() } ?? repo
        folders[name] = folder
        write()
    }

    /// Settings: the chat command of one listed repository. Empty is the general one.
    func setCommand(_ text: String, for repo: String) {
        // A field also says what it has when you only go through it.
        guard text != commands[repo] ?? "" else { return }
        // Without a folder it is only listed for its command, and must not go away while you type another one.
        commands[repo] = text.isEmpty && folders[repo] != nil ? nil : text
        write()
    }

    /// Settings: choose a checkout, and keep it for every repository its remotes name.
    func addCheckout() {
        close(forAnotherApp: true)
        Task {
            if let (folder, repos) = await Checkout.choose() { for repo in repos { keep(folder, for: repo) } }
            open()
            page = .settings
        }
    }

    /// Settings: forgets the folder and the command. The next chat about the repository asks again.
    func removeCheckout(_ repo: String) {
        commands[repo] = nil
        keep(nil, for: repo)
    }

    private func comeBack(to key: Key, on tab: Tab) {
        open()
        show(tab)
        if stops.contains(.row(key)) { selected = .row(key) }
    }

    func use(_ terminal: TerminalChoice) { self.terminal = terminal }

    /// Any app, for a terminal that does not say it runs scripts. The list makes room for the dialog and comes back after it.
    func chooseTerminal() {
        close(forAnotherApp: true)
        let dialog = NSOpenPanel()
        dialog.directoryURL = .applicationDirectory
        dialog.allowedContentTypes = [.application]
        dialog.prompt = "Choose"
        // Over a pinned list.
        dialog.level = .modalPanel
        NSApp.activate()
        dialog.begin { [weak self] answer in
            MainActor.assumeIsolated {
                if answer == .OK, let app = dialog.url { self?.terminal = .app(app) }
                self?.open()
                self?.page = .settings
            }
        }
    }

    /// Goes to a tab, where what you had selected still is.
    func show(_ new: Tab) {
        if page != .list { turn(to: .list) }
        guard new != tab else { return }
        // The other list is just there.
        motion = nil
        selection.clear()
        (tab, selected, other) = (new, other, selected)
        if selected.map(stops.contains) != true { selected = stops.start }
        reveal = selected
        if isOpen { speak(Spoken.tab(new), spokenList) }
        write()
    }

    /// Folds a repository or opens it, on this tab only. It stays like that the next time.
    func fold(_ repository: String, _ folds: Bool) {
        guard folds != isFolded(repository) else { return }
        move(waits: folds) {
            // Whatever was selected in it is hidden now.
            if folds { selected = .repository(repository) }
            if folds { folded[tab, default: []].insert(repository) } else { folded[tab]?.remove(repository) }
            keepSelection()
        }
        reveal = selected
        speak(spokenHeading(repository))
        write()
    }

    /// A click on a heading, or Enter.
    func toggle(_ repository: String) {
        selected = .repository(repository)
        fold(repository, !isFolded(repository))
    }

    /// Opens the page of a stack on GitHub. It takes in no news: you have not seen any PR of it yet.
    func openStack(_ number: Int, of key: Key) {
        guard let url = key.stackURL(number) else { return }
        withdrawOffer()
        guard visit(url) else { return refuseLink() }
        close(forAnotherApp: true)
    }

    /// A link that is not a page on GitHub stays closed, and the list says so.
    private func refuseLink() { say("Only links to GitHub open") }

    func toggleKeys() { showsKeys.toggle() }

    /// Puts the links of PRs on the clipboard, one per line, and says so for a moment.
    private func copyLinks(of rows: [Row]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(rows.map(\.subject.url.absoluteString).joined(separator: "\n"), forType: .string)
        withdrawOffer()
        say(rows.count == 1 ? "Link copied" : "\(rows.count) links copied", isDone: true)
    }

    /// In the footer for a moment, and for VoiceOver.
    private func say(_ text: String, isDone: Bool = false, spoken: String? = nil) {
        speak(spoken ?? text + ".")
        withAnimation(Motion.isOff ? nil : Motion.light) { footnote = Footnote(text: text, isDone: isDone) }
        footnoteEnd?.cancel()
        footnoteEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(isDone ? 2 : 4))
            if !Task.isCancelled { withAnimation(Motion.isOff ? nil : Motion.light) { self?.footnote = nil } }
        }
    }

    /// Opens or closes Reviewed, or Merged on Mine.
    func toggleDone() {
        move(waits: showsDone) {
            openDone.formSymmetricDifference([tab])
            if showsDone {
                selected = board.done(tab).first.map { .row($0.id) }
            } else if selected.map(stops.contains) != true {
                selected = stops.last
            }
            keepSelection()
        }
        reveal = selected
        let name = tab == .mine ? "Merged" : "Reviewed"
        if showsDone { speak("\(name).", spokenCursor) } else { speak("\(name) is closed.") }
    }

    /// The pointer is over a row or a heading.
    func point(at stop: Stop) {
        if selected != stop { selected = stop }
        if isByKey { isByKey = false }
    }

    private func move(_ step: Int) {
        let all = stops
        guard !all.isEmpty else { return }
        let at = all.firstIndex { $0 == selected }
        selected = all[at.map { min(max($0 + step, 0), all.count - 1) } ?? 0]
        isByKey = true
        reveal = selected
        speak(spokenCursor)
    }

    /// The repository whose heading is the cursor. Space, ← and → fold it; on a row ← and → do nothing.
    var selectedHeading: String? { if case .repository(let name) = selected { name } else { nil } }

    /// True when the list used the key.
    func press(_ event: NSEvent) -> Bool {
        if recording != .off { return record(event) }
        let flags = event.modifierFlags.intersection(Shortcut.modifiers)
        let letter = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let row = page == .list ? selectedRow : nil
        if flags == .command {
            switch event.keyCode {
            case 36 where page == .list, 76 where page == .list:
                if let row = row ?? selectedRows.first { act(.chat, on: row, always: true) }
                return true
            case 51 where page == .list:
                if tab == .reviews, let row { act(menuActions(on: row).contains(.wake) ? .wake : .snooze, on: row) }
                return true
            case 123 where page == .list, 124 where page == .list:
                if let row { select(row.id, event.keyCode == 124) }
                return true
            default: break
            }
            // The text fields in Settings. Without a menu bar, nothing else handles these.
            if page == .settings,
                let edit = [
                    "x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)),
                    "a": #selector(NSText.selectAll(_:)),
                ][letter],
                let text = event.window?.firstResponder as? NSText
            {
                text.perform(edit, with: nil)
                return true
            }
            switch letter {
            case ",": turn(to: page == .list ? .settings : .list)
            case "r" where page == .list: refresh()
            // While signed out, the commands on the page can be copied.
            case "c" where page == .list && !isSignedOut:
                if let row = row ?? selectedRows.first { act(.copyLink, on: row, always: true) }
            case "1" where !isSignedOut && !isFirstCheck: show(.reviews)
            case "2" where !isSignedOut && !isFirstCheck: show(.mine)
            case "z" where page == .list: undo()
            case "p": togglePin()
            case "." where page == .list: if let row { MenuArea.show(row.id) }
            case "w": close()
            default: return false
            }
            return true
        }
        // Not ⌘F, which finds things everywhere else.
        if flags == [.command, .shift], letter == "f" {
            writeFeedback()
            return true
        }
        guard flags.isEmpty || flags == .shift else { return false }
        if event.keyCode == 53 {
            // A menu that is open takes esc itself.
            switch selection.escape(inSettings: page == .settings) {
            case .unselect: unselectAll()
            case .back: turn(to: .list)
            case .close: close()
            }
            return true
        }
        if event.keyCode == 48 {
            isTabbing = true
            return false
        }
        // ↵ sends the feedback, so ⇧↵ starts a new line in it, as in a chat.
        if isAtFeedback, flags == .shift, event.keyCode == 36 || event.keyCode == 76,
            let text = event.window?.firstResponder as? NSTextView
        {
            text.insertNewlineIgnoringFieldEditor(nil)
            return true
        }
        guard page == .list else { return false }
        // Where ? is depends on the keyboard, and it needs ⇧ on most.
        if event.characters == "?" {
            toggleKeys()
            return true
        }
        if flags == .shift, event.keyCode == 36 || event.keyCode == 76, !isTabbing {
            if let row,
                let stack = menuActions(on: row).lazy.compactMap({
                    if case .openStack(let number) = $0 { number } else { nil }
                }).first
            {
                run(.openStack(stack), on: row)
            }
            return true
        }
        if flags == .shift, event.keyCode == 125 || event.keyCode == 126 {
            isTabbing = false
            extendSelection(event.keyCode == 125 ? 1 : -1)
            return true
        }
        guard flags.isEmpty else { return false }
        switch (event.keyCode, letter) {
        case (125, _), (_, "j"):
            isTabbing = false
            move(1)
        case (126, _), (_, "k"):
            isTabbing = false
            move(-1)
        case (123, _), (124, _):
            isTabbing = false
            if let repository = selectedHeading { fold(repository, event.keyCode == 123) }
        case (36, _) where !isTabbing, (76, _) where !isTabbing:
            if let row { act(.open, on: row) } else if case .repository(let name) = selected { toggle(name) }
        case (51, _) where !isTabbing:
            if let row, selection.allows(.clear, for: row, among: rows(for: row)) { act(.clear, on: row) }
        case (49, _) where !isTabbing:
            switch spaceKey(at: selected, hasDone: !board.done(tab).isEmpty && !isSignedOut) {
            case .fold(let name): toggle(name)
            case .done: toggleDone()
            case nil: break
            }
        default: return false
        }
        return true
    }

    // MARK: Settings

    func startRecording() {
        recording = .waiting
        _ = useShortcut(nil)
        speak("Press the new keys, or Escape to cancel.")
    }

    func stopRecording() {
        recording = .off
        _ = useShortcut(shortcut)
    }

    private func record(_ event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            stopRecording()
            return true
        }
        guard recording == .waiting, let new = Shortcut(event) else { return recording == .waiting }
        if let problem = new.problem {
            recording = .refused(problem.text)
            speak(problem.spoken)
        } else if !useShortcut(new) {
            recording = .refused("macOS didn’t accept **\(new.keys.joined())**. Try other keys.")
            speak("Your Mac did not accept these keys. Try other ones.")
        } else {
            shortcut = new
            defaults.set(try? JSONEncoder().encode(new), forKey: "shortcut")
            recording = .off
            speak("The shortcut is now \(Spoken.keys(new.keys)).")
        }
        return true
    }

    /// On by default: asked for once, the first time the installed app runs.
    func openAtLoginByDefault() {
        let folders = [URL.applicationDirectory, URL.homeDirectory.appending(path: "Applications")].map {
            $0.standardizedFileURL.path + "/"
        }
        guard !defaults.bool(forKey: "askedForLogin"),
            folders.contains(where: { Bundle.main.bundleURL.standardizedFileURL.path.hasPrefix($0) })
        else { return }
        defaults.set(true, forKey: "askedForLogin")
        setOpensAtLogin(true)
    }

    func setOpensAtLogin(_ opens: Bool) {
        if opens { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        readLoginItem()
        if loginNeedsApproval, opens, isOpen { SMAppService.openSystemSettingsLoginItems() }
    }

    private func readLoginItem() {
        let status = SMAppService.mainApp.status
        opensAtLogin = status == .enabled
        loginNeedsApproval = status == .requiresApproval
    }

    // MARK: For the pictures of every state

    /// Selects rows as ⌘→ would.
    func pretend(folders: [String: String], commands: [String: String] = [:]) {
        (self.folders, self.commands) = (folders, commands)
    }

    func pretend(shortcut: Shortcut) { self.shortcut = shortcut }

    func pretend(keyedTo stop: Stop) { (selected, isByKey) = (stop, true) }

    func pretend(selecting keys: [Key], refused: String? = nil) {
        for key in keys { select(key, true) }
        if let refused { footnote = Footnote(text: refused, isDone: false) }
    }

    func pretend(
        trouble: Trouble? = nil, isChecking: Bool = false, recording: Recording = .off, opensAtLogin: Bool = true,
        checkedAt: Date? = .now, chatTrouble: String? = nil, hasCopied: Bool = false
    ) {
        footnote = hasCopied ? Footnote(text: "Link copied", isDone: true) : nil
        self.chatTrouble = chatTrouble
        self.trouble = trouble
        self.isChecking = isChecking
        self.recording = recording
        self.opensAtLogin = opensAtLogin
        self.checkedAt = checkedAt
    }
}

/// A line in the footer for a moment. Done ones have a check.
struct Footnote: Equatable {
    var text: String
    var isDone: Bool
}
