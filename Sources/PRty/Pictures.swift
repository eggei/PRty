import AppKit
import PRtyCore
import SwiftUI

/// Draws every state with made-up PRs into PNG files: `prty --pictures folder`.
@MainActor
enum Pictures {
    private static let me = "octocat", now = Date.now
    private static var width: CGFloat { PanelView.width + 48 }

    static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        Motion.isStill = true
        // Opening a row saves the list. Keep the made-up one away from yours.
        let home = FileManager.default.temporaryDirectory.appending(
            path: "prty-pictures-\(ProcessInfo.processInfo.processIdentifier)")
        setenv("PRTY_HOME", home.path, 1)
        defer { try? FileManager.default.removeItem(at: home) }
        // Settings changed for a picture are not for the next one.
        defer { UserDefaults().removePersistentDomain(forName: "pictures") }
        func panel(
            _ name: String, dark: Bool = false, strong: Bool = false, maxHeight: CGFloat = 1100,
            _ change: (AppModel) -> Void = { _ in },
            then: ((AppModel) -> Void)? = nil
        ) throws {
            UserDefaults().removePersistentDomain(forName: "pictures")
            let model = sample()
            model.open()
            model.pretend()
            change(model)
            // macOS only has its own colors for this while the setting is on.
            ThemeChoice.isStrong = strong
            defer { ThemeChoice.isStrong = false }
            try draw(
                PanelView(model: model, maxHeight: maxHeight).padding(24), width: width, dark: dark,
                to: folder.appending(path: name + ".png"), then: then.map { then in { then(model) } })
        }
        try panel("list")
        try panel("list-dark", dark: true)
        try panel("list-reviewed") { $0.toggleDone() }
        for dark in [false, true] {
            let end = dark ? "-dark" : ""
            try panel("list-folded" + end, dark: dark) {
                $0.toggle("acme/web")
                $0.fold("acme/infra", true)
                $0.selected = .repository("acme/web")
            }
            try panel("mine-folded" + end, dark: dark) {
                $0.show(.mine)
                $0.toggle("acme/api")
            }
            try panel("list-keys" + end, dark: dark) {
                $0.selected = .row(Key("acme/web", 497))
                $0.toggleKeys()
            }
            try panel("mine-keys" + end, dark: dark) {
                $0.show(.mine)
                $0.toggleKeys()
            }
        }
        try panel("list-keys-heading") {
            $0.selected = .repository("acme/api")
            $0.toggleKeys()
        }
        try panel("list-keys-scrolls", maxHeight: 420) { $0.toggleKeys() }
        try panel("list-copied") { $0.pretend(hasCopied: true) }
        for dark in [false, true] {
            // Three in acme/web, the cursor on the last.
            try panel("list-selected" + (dark ? "-dark" : ""), dark: dark) {
                $0.pretend(selecting: [Key("acme/web", 497), Key("acme/web", 496), Key("acme/web", 495)])
                $0.selected = .row(Key("acme/web", 495))
            }
            // Snoozed, with the way back. The arrow keys moved the cursor, so it has a ring.
            try panel("list-undo" + (dark ? "-dark" : ""), dark: dark) { model in
                if let row = model.walk.first(where: { $0.id.number == 482 }) { model.run(.snooze, on: row) }
                model.pretend(keyedTo: .row(Key("acme/api", 490)))
            }
        }
        try panel("list-undo-many") { model in
            model.pretend(selecting: [Key("acme/api", 482), Key("acme/api", 490)])
            if let row = model.walk.first(where: { $0.id.number == 482 }) { model.run(.snooze, on: row) }
        }
        try panel("list-selected-refused") {
            $0.pretend(selecting: [Key("acme/api", 482)], refused: "Unselect acme/api first")
        }
        try panel("list-selected-scrolls", maxHeight: 420) { $0.pretend(selecting: [Key("acme/api", 482)]) }
        try panel("list-keys-copied") {
            $0.toggleKeys()
            $0.pretend(hasCopied: true)
        }
        try panel("list-scrolls", maxHeight: 420)
        try panel("list-command") { $0.holdsCommand = true }
        try panel("mine") { $0.show(.mine) }
        try panel("mine-dark", dark: true) { $0.show(.mine) }
        for dark in [false, true] {
            try panel("mine-merged" + (dark ? "-dark" : ""), dark: dark) {
                $0.show(.mine)
                $0.toggleDone()
            }
        }
        try panel("mine-merged-keys") {
            $0.show(.mine)
            $0.toggleDone()
            $0.toggleKeys()
        }
        try panel("mine-merged-never") {
            $0.show(.mine)
            $0.mergedFor = .never
        }
        try panel("mine-quiet") { model in
            model.visit = { _ in true }
            for row in model.board.news { model.run(.open, on: row) }
            model.open()
            model.show(.mine)
        }
        func snooze(_ model: AppModel) {
            for number in [490, 482] {
                if let row = model.walk.first(where: { $0.id.number == number }) { model.run(.snooze, on: row) }
            }
            model.toggleDone()
        }
        try panel("list-snoozed", snooze)
        try panel("list-snoozed-dark", dark: true, snooze)
        for dark in [false, true] {
            let end = dark ? "-dark" : ""
            try panel("list-pinned" + end, dark: dark) { $0.togglePin() }
            try panel("list-short" + end, dark: dark, maxHeight: Spot.least) { $0.togglePin() }
        }
        try panel("list-pinned-keys") {
            $0.togglePin()
            $0.toggleKeys()
        }
        try panel("list-short-keys", maxHeight: Spot.least) {
            $0.togglePin()
            $0.toggleKeys()
        }
        try panel("list-pinned-command") {
            $0.togglePin()
            $0.holdsCommand = true
        }
        try panel("settings-pinned") {
            $0.togglePin()
            $0.page = .settings
        }
        try panel("chat-trouble") {
            $0.pretend(
                chatTrouble: "Ghostty didn’t open. Choose another terminal, or open Ghostty and try the chat again.")
        }
        for size in TextSize.allCases where size != .standard {
            for dark in [false, true] {
                let end = "-\(size)" + (dark ? "-dark" : "")
                try panel("size-list" + end, dark: dark, maxHeight: 1800) {
                    $0.textSize = size
                    $0.pretend(selecting: [Key("acme/web", 497), Key("acme/web", 496)])
                    $0.selected = .row(Key("acme/web", 495))
                }
                try panel("size-mine" + end, dark: dark, maxHeight: 1800) {
                    $0.textSize = size
                    $0.show(.mine)
                    $0.toggleDone()
                }
                try panel("size-settings" + end, dark: dark, maxHeight: 2600) {
                    $0.textSize = size
                    $0.page = .settings
                    $0.toggleKeyList()
                }
            }
            try panel("size-keys-\(size)", maxHeight: 900) {
                $0.textSize = size
                $0.toggleKeys()
            }
            try panel("size-short-\(size)", maxHeight: Spot.least * size.factor) {
                $0.textSize = size
                $0.togglePin()
                $0.toggleKeys()
            }
            try panel("size-pinned-\(size)", maxHeight: 700) {
                $0.textSize = size
                $0.togglePin()
                $0.pretend(trouble: .offline, checkedAt: now - 250)
            }
            try panel("size-signed-out-\(size)") {
                $0.textSize = size
                $0.pretend(trouble: .signedOut, checkedAt: nil)
            }
            try panel("size-no-cli-\(size)") {
                $0.textSize = size
                $0.pretend(trouble: .noCLI, checkedAt: nil)
            }
            try panel("size-first-check-\(size)") {
                $0.textSize = size
                $0.pretend(checkedAt: nil)
            }
        }
        // Increase Contrast in macOS.
        for dark in [false, true] {
            try panel("list-contrast" + (dark ? "-dark" : ""), dark: dark, strong: true)
        }
        // Reduce Motion in macOS.
        Motion.isReduced = true
        try panel("list-refreshing-still") { $0.pretend(isChecking: true, checkedAt: now - 30) }
        Motion.isReduced = false
        try panel("settings-voiceover") {
            $0.page = .settings
            $0.hasVoiceOver = true
            $0.hasNotch = false
        }
        try panel("settings-voiceover-old-keys") {
            $0.page = .settings
            $0.pretend(shortcut: .old)
            $0.hasVoiceOver = true
        }
        try panel("settings-refused-voiceover") {
            $0.page = .settings
            $0.pretend(recording: .refused("VoiceOver uses **⌃⌥** itself. Leave one of them out."))
        }
        try panel("list-refreshing") { $0.pretend(isChecking: true, checkedAt: now - 30) }
        try panel("offline") { $0.pretend(trouble: .offline, checkedAt: now - 250) }
        try panel("limited") { $0.pretend(trouble: .limited(until: now + 900), checkedAt: now - 130) }
        try panel("signed-out") { $0.pretend(trouble: .signedOut, checkedAt: nil) }
        try panel("no-cli") { $0.pretend(trouble: .noCLI, checkedAt: nil) }
        try panel("first-check") { $0.pretend(checkedAt: nil) }
        try panel("settings") { $0.page = .settings }
        try panel("settings-dark", dark: true) { $0.page = .settings }
        for dark in [false, true] {
            try panel("settings-feedback" + (dark ? "-dark" : ""), dark: dark, maxHeight: 1800) {
                $0.page = .settings
                $0.feedback =
                    "The list opens on the wrong screen when I plug in a second one. It should open where I am working."
            }
        }
        try panel("settings-feedback-too-long", maxHeight: 1800) {
            $0.page = .settings
            $0.feedback = String(repeating: "It is too long. ", count: 500)
        }
        for dark in [false, true] {
            try panel("settings-at-notch" + (dark ? "-dark" : ""), dark: dark) {
                $0.page = .settings
                $0.atNotch = true
            }
        }
        for theme in ThemeChoice.themes where theme != .light && theme != .dark {
            // On the other wall, as on a Mac that is not in the mode of the theme.
            let dark = theme.isDark == false
            try panel("theme-\(theme)-list", dark: dark) {
                $0.theme = theme
                $0.pretend(selecting: [Key("acme/web", 497), Key("acme/web", 496)])
                $0.selected = .row(Key("acme/web", 495))
            }
            try panel("theme-\(theme)-mine", dark: dark) {
                $0.theme = theme
                $0.show(.mine)
                $0.toggleDone()
            }
            try panel("theme-\(theme)-settings", dark: dark) {
                $0.theme = theme
                $0.page = .settings
            }
        }
        try panel("settings-recording") {
            $0.page = .settings
            $0.pretend(recording: .waiting)
        }
        try panel("settings-refused") {
            $0.page = .settings
            $0.pretend(recording: .refused("Apps use **⌘K** themselves. Add ⌃ or ⌥."))
        }
        try panel("settings-scrolls", maxHeight: 600) { $0.page = .settings }
        for dark in [false, true] {
            try panel("settings-keys" + (dark ? "-dark" : ""), dark: dark, maxHeight: 1400) {
                $0.page = .settings
                $0.toggleKeyList()
            }
        }
        try panel("settings-keys-scrolls", maxHeight: 600) {
            $0.page = .settings
        } then: {
            $0.toggleKeyList()
        }
        // One uses the general command, one has no folder yet, and one has long words.
        for size in TextSize.allCases {
            for dark in [false, true] {
                let end = (size == .standard ? "" : "-\(size)") + (dark ? "-dark" : "")
                try panel("settings-checkouts" + end, dark: dark, maxHeight: 2600) {
                    $0.textSize = size
                    $0.page = .settings
                    $0.pretend(
                        folders: [
                            "acme/web": URL.homeDirectory.appending(path: "code/web").path,
                            "acme/api": "/Volumes/Work/api",
                            "octocat/a-repository-with-a-very-long-name-that-needs-two-lines":
                                URL.homeDirectory.appending(path: "code/clients/a-repository-with-a-very-long-name")
                                .path,
                        ],
                        commands: [
                            "acme/web": "codex", "acme/infra": "claude-work",
                            "octocat/a-repository-with-a-very-long-name-that-needs-two-lines":
                                "CLAUDE_CONFIG_DIR=~/.claude-work claude --model opus",
                        ])
                }
            }
        }
        for theme in [ThemeChoice.strongLight, .strongDark] {
            try panel("settings-checkouts-\(theme)", dark: theme.isDark == false, maxHeight: 1400) {
                $0.theme = theme
                $0.page = .settings
                $0.pretend(
                    folders: ["acme/web": "/Volumes/Work/web", "acme/api": "/Volumes/Work/api"],
                    commands: ["acme/web": "codex"])
            }
        }
        try panel("settings-own-terminal") {
            $0.page = .settings
            $0.use(.own)
        }
        try panel("settings-own-terminal-strong") {
            $0.page = .settings
            $0.theme = .strongLight
            $0.chatCommand = ""
            $0.use(.own)
        }
        try panel("settings-no-notch") {
            $0.page = .settings
            $0.hasNotch = false
        }
        try panel("settings-every-5-minutes", maxHeight: 1200) {
            $0.page = .settings
            $0.interval = .fiveMinutes
        }
        try panel("offline-every-5-minutes") {
            $0.interval = .fiveMinutes
            $0.pretend(trouble: .offline, checkedAt: nil)
        }
        let empty = AppModel(saved: Saved(login: me, checkedAt: now), defaults: UserDefaults(suiteName: "pictures")!)
        for tab in [AppModel.Tab.reviews, .mine] {
            empty.show(tab)
            for dark in [false, true] {
                let name = (tab == .mine ? "mine-empty" : "empty") + (dark ? "-dark" : "")
                try draw(
                    PanelView(model: empty, maxHeight: 1000).padding(24), width: width, dark: dark,
                    to: folder.appending(path: name + ".png"))
            }
        }
        for theme in ThemeChoice.themes {
            empty.theme = theme
            try draw(
                PanelView(model: empty, maxHeight: 1000).padding(24), width: width, dark: theme.isDark == false,
                to: folder.appending(path: "theme-\(theme)-empty.png"))
        }
        empty.theme = .system
        for size in TextSize.allCases where size != .standard {
            empty.textSize = size
            try draw(
                PanelView(model: empty, maxHeight: 1000).padding(24), width: width,
                to: folder.appending(path: "size-empty-\(size).png"))
        }
        empty.textSize = .standard
        empty.toggleKeys()
        try draw(
            PanelView(model: empty, maxHeight: 1000).padding(24), width: width,
            to: folder.appending(path: "mine-empty-keys.png"))
        empty.togglePin()
        try draw(
            PanelView(model: empty, maxHeight: 1000).padding(24), width: width,
            to: folder.appending(path: "mine-empty-pinned-keys.png"))
        for dark in [false, true] {
            try draw(
                indicators, width: 420, dark: dark, to: folder.appending(path: "indicator\(dark ? "-dark" : "").png"))
        }
    }

    private static var indicators: some View {
        // All end at the right edge of the notch.
        VStack(alignment: .trailing, spacing: 36) {
            let states: [(Indicator, Set<AppModel.Tab>)] = [
                (Indicator(tabs: [.reviews], mark: "9"), []), (Indicator(tabs: [.reviews], mark: "9"), [.reviews]),
                (Indicator(tabs: [.mine], mark: "1"), [.mine]),
                (Indicator(tabs: [.reviews, .mine], mark: "10"), [.reviews, .mine]), (Indicator(), []),
                (Indicator(mark: "9", isDim: true), []), (Indicator(mark: "!"), []), (Indicator(isDim: true), []),
            ]
            ForEach(states.indices, id: \.self) { i in
                let (indicator, glowing) = states[i]
                let size = CGSize(width: 186 + PillView.wing(indicator.mark), height: 32)
                PillView(indicator: indicator, height: 32).padding(.trailing, 186)
                    .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10))
                    .background(alignment: .top) {
                        if !glowing.isEmpty, let light = Light(size, tabs: glowing).image(at: 5) {
                            Image(decorative: light, scale: 1).interpolation(.high)
                        }
                    }
            }
            // In the menu bar.
            HStack(spacing: 24) { ForEach(0..<4, id: \.self) { i in Image(nsImage: states[[4, 0, 2, 3][i]].0.image) } }
        }
        .padding(60)
    }

    private static func draw(
        _ view: some View, width: CGFloat, dark: Bool = false, to file: URL,
        then: (() -> Void)? = nil
    ) throws {
        let wall = dark ? Color(hex: 0x2a2f2f) : Color(hex: 0xdde5e5)
        let host = NSHostingView(rootView: view.frame(width: width).background(wall))
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        // The list measures itself, so give it a few rounds.
        for round in 0..<(then == nil ? 4 : 8) {
            // What you do once it is open.
            if round == 4 { then?() }
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now + 0.05)
            window.setContentSize(host.fittingSize)
        }
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }

    private static func sample() -> AppModel {
        var snapshot = Snapshot()
        var memory = Memory()
        memory.take(Snapshot(), now: now - 86400)
        func add(
            _ repo: String, _ number: Int, _ title: String, by author: String, at minutes: Double,
            verdict: Verdict? = nil
        ) -> Key {
            let key = Key("acme/\(repo)", number)
            let at = now - minutes * 60
            snapshot.subjects[key] = Subject(
                key: key, title: title, author: Person(author),
                url: URL(string: "https://github.com/acme/\(repo)/pull/\(number)")!, createdAt: at, updatedAt: at)
            snapshot.details[key] = Details(
                readFor: at, myReviews: verdict.map { [MyReview($0, at: now - 80000 - minutes * 60)] } ?? [])
            if verdict != nil { snapshot.reviewed.insert(key) }
            return key
        }
        func note(_ key: Key, by who: String, at minutes: Double, mentionsMe: Bool) {
            let url = snapshot.subjects[key]!.url
            snapshot.details[key]?.notes.append(
                Note(id: "c1", author: Person(who), at: now - minutes * 60, url: url, mentionsMe: mentionsMe))
        }
        let again = add(
            "api", 482, "Retry webhook deliveries with backoff", by: "priya", at: 5, verdict: .changesRequested)
        note(
            add("web", 471, "Cache session lookups", by: "tomas", at: 10, verdict: .approved), by: "tomas", at: 10,
            mentionsMe: false)
        note(
            add("infra", 468, "Postgres 17 upgrade plan", by: "dana", at: 20, verdict: .commented), by: "dana", at: 20,
            mentionsMe: true)
        snapshot.requested = [
            again, add("web", 497, "Add an export button to invoices", by: "lena", at: 30),
            add("web", 496, "Stream CSV rows from the API", by: "lena", at: 31),
            add("web", 495, "Add the export job table", by: "lena", at: 32),
            add("web", 512, "Show seat usage on the billing page", by: "omar", at: 40),
            add("web", 510, "Count active seats per day", by: "omar", at: 41),
            add(
                "api", 490, "Fix the flaky date test in CI, which only fails on the last day of a month", by: "kofi",
                at: 50),
            add("api", 498, "Page the audit log", by: "nadia", at: 51),
        ]
        _ = add("api", 481, "Split the webhook worker", by: "priya", at: 100, verdict: .approved)
        _ = add("web", 465, "Drop the legacy invoice view", by: "nadia", at: 110, verdict: .changesRequested)
        _ = add("infra", 459, "Document the on-call rotation", by: "dana", at: 120, verdict: .commented)
        func chain(_ numbers: ClosedRange<Int>, _ stack: Int?) -> [PullRef] {
            numbers.map {
                PullRef($0, base: $0 == numbers.lowerBound ? "main" : "b\($0 - 1)", head: "b\($0)", stack: stack)
            }
        }
        snapshot.pulls = ["acme/web": chain(495...497, 499) + chain(509...513, 514), "acme/api": chain(498...499, nil)]
        memory.take(snapshot, now: now - 60)
        // Everything asked of you is opened already, except one.
        for row in Board(snapshot, memory: memory, me: me).review.flatMap(\.rows) where row.id.number != 490 {
            memory.open(row, in: snapshot)
        }
        func own(
            _ repo: String, _ number: Int, _ title: String, at minutes: Double, _ state: PullState,
            _ reviews: (String, Verdict)...
        ) {
            let key = add(repo, number, title, by: me, at: minutes)
            snapshot.mine.insert(key)
            snapshot.states[key] = state
            for (i, (who, verdict)) in reviews.enumerated() {
                snapshot.details[key]!.reviews.append(
                    Review(
                        id: "r\(i)", author: Person(who), verdict: verdict, at: now - minutes * 60,
                        url: snapshot.subjects[key]!.url))
            }
        }
        own(
            "web", 521, "Validate addresses at checkout", at: 5, PullState(head: "a", merge: .ready),
            ("lena", .approved))
        own(
            "api", 514, "Batch the nightly exports", at: 20, PullState(head: "a", merge: .blocked),
            ("tomas", .changesRequested))
        own(
            "api", 508, "Store invoices as PDF", at: 30,
            PullState(head: "a", asked: ["priya", "omar"], merge: .blocked), ("priya", .commented))
        own(
            "web", 530, "Rename the address fields", at: 400,
            PullState(head: "a", asked: ["sam"], merge: .blocked, checks: .failed))
        own(
            "web", 527, "Show the address book in settings", at: 300,
            PullState(head: "a", asked: ["omar"], merge: .blocked))
        own(
            "web", 526, "Edit and delete saved addresses", at: 301,
            PullState(head: "a", asked: ["omar"], merge: .blocked))
        own(
            "web", 525, "Add a table for saved addresses", at: 302, PullState(head: "a", merge: .blocked),
            ("lena", .approved))
        own(
            "api", 503, "Cache exchange rates for an hour", at: 310,
            PullState(head: "a", asked: ["sam"], merge: .blocked))
        own("web", 498, "Try the new date picker", at: 320, PullState(isDraft: true, head: "a"))
        snapshot.pulls["acme/web"]! += chain(525...527, 528)
        for (repo, number, title, hours) in [
            ("web", 519, "Sort the address book by name", 3.0), ("api", 501, "Retry a failed export once", 26),
            ("web", 507, "Remove the old checkout page", 45), ("infra", 455, "Rotate the staging certificates", 100),
        ] {
            let key = Key("acme/\(repo)", number)
            let at = now - hours * 3600
            snapshot.merged.insert(key)
            snapshot.subjects[key] = Subject(
                key: key, title: title, author: Person(me),
                url: URL(string: "https://github.com/acme/\(repo)/pull/\(number)")!, createdAt: at - 86400,
                updatedAt: at, mergedAt: at)
        }
        memory.take(snapshot, now: now - 50)
        memory.chats[Key("acme/web", 496)] = Chat(startedAt: now - 3600, session: UUID(), folder: NSHomeDirectory())
        let defaults = UserDefaults(suiteName: "pictures")!
        // This list was checked before, but its keys are those of a new one.
        defaults.set(try? JSONEncoder().encode(Shortcut.standard), forKey: "shortcut")
        return AppModel(saved: Saved(login: me, snapshot: snapshot, memory: memory, checkedAt: now), defaults: defaults)
    }
}
