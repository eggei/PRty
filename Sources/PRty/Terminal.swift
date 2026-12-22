import AppKit
import PRtyCore
import UniformTypeIdentifiers

/// Where a chat opens.
enum TerminalChoice: Equatable {
    /// The app your Mac opens scripts with.
    case automatic
    case app(URL)
    case own

    init(_ saved: String?) {
        self =
            switch saved {
            case nil, "": .automatic
            case "own": .own
            case let path?: .app(URL(fileURLWithPath: path))
            }
    }

    var saved: String {
        switch self {
        case .automatic: ""
        case .own: "own"
        case .app(let url): url.path
        }
    }
}

/// Starts chats in a terminal, and finds the ones whose window is still open.
@MainActor
enum Terminal {
    struct Failure: Error { var text: String }

    /// The apps that say they run scripts, the one macOS uses first.
    static var installed: [URL] {
        let all = NSWorkspace.shared.urlsForApplications(toOpen: .unixExecutable).filter {
            $0.standardizedFileURL != Bundle.main.bundleURL.standardizedFileURL
        }
        guard let first = standard else { return all }
        return [first] + all.filter { $0 != first }
    }
    static var standard: URL? { NSWorkspace.shared.urlForApplication(toOpen: .unixExecutable) }
    static func isGhostty(_ app: URL) -> Bool { Bundle(url: app)?.bundleIdentifier == TerminalScript.ghostty }
    static func name(_ app: URL) -> String {
        FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: "")
    }

    /// Without a space in the path, so it also fits in a command of your own.
    private static var folder: URL {
        if ProcessInfo.processInfo.environment["PRTY_HOME"] != nil { return Saved.folder.appending(path: "chats") }
        return URL.cachesDirectory.appending(path: "prty/chats")
    }
    /// Without a dot, or macOS would not see a script in it. A `.command` file is one too, but editors say they open
    /// those, so they would be in the list of terminals. An owner never has two dashes. A chat about several PRs has
    /// all their numbers.
    private static func file(_ keys: [Key]) -> URL {
        folder.appending(
            path:
                "\(keys[0].repo.replacingOccurrences(of: "/", with: "--").replacingOccurrences(of: ".", with: "_"))-\(keys.map { String($0.number) }.joined(separator: "-"))"
        )
    }
    private static func note(_ key: Key) -> URL { note([key]) }
    private static func note(_ keys: [Key]) -> URL { file(keys).appendingPathExtension("window") }

    // MARK: Starting

    /// One chat about `keys`, all of one repository, with the command from Settings.
    static func start(
        _ keys: [Key], _ command: ChatCommand, prompt: String, urls: [URL], title: String? = nil, folder: String,
        in choice: TerminalChoice, own: String
    ) async throws {
        let script = file(keys)
        do {
            try FileManager.default.createDirectory(
                at: Self.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try chatScript(
                command, prompt: prompt, urls: urls, in: folder, shell: CLI.shell, note: note(keys).path, title: title
            ).write(to: script, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        } catch { throw Failure(text: "The chat’s script could not be saved.") }

        let app: URL
        switch choice {
        case .own:
            guard !own.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw Failure(text: "The command that opens your terminal is empty.")
            }
            guard await CLI.launch(CLI.shell, ["-lc", terminalCommand(own, script: script.path)]) else {
                throw Failure(text: "The command that opens your terminal failed.")
            }
            return
        case .automatic:
            guard let found = standard else { throw Failure(text: "No terminal was found.") }
            app = found
        case .app(let url):
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw Failure(text: "\(name(url)) is not installed anymore.")
            }
            app = url
        }
        // Ghostty asks before it opens a script, every time. Asked by AppleScript, it does not. Where macOS doesn't
        // let PRty control Ghostty, it opens the script as a file, and Ghostty asks.
        if isGhostty(app), await osascript(TerminalScript.open(inGhostty: script.path)) == "yes" {
            return
        }
        do {
            _ = try await NSWorkspace.shared.open([script], withApplicationAt: app, configuration: .init())
        } catch {
            throw Failure(
                text: "\(name(app)) didn’t open. Choose another terminal, or open \(name(app)) and try the chat again.")
        }
    }

    /// What the AppleScript returns, or nil when it fails. macOS may first ask you if PRty may control the app.
    private static func osascript(_ script: [String]) async -> String? {
        await CLI.run("/usr/bin/osascript", script.flatMap { ["-e", $0] }, seconds: 60)
    }

    // MARK: Windows that are still open

    private struct Window {
        var process: pid_t
        /// The terminal device of the window, such as `/dev/ttys004`. Nil when the script had none.
        var tty: String?
    }

    static func isOpen(_ key: Key) -> Bool { window(key) != nil }

    /// What the script wrote down, unless its process is gone. A later one can have the same number, but it started
    /// after the note.
    private static func window(_ key: Key) -> Window? {
        let note = note(key)
        guard let words = try? String(contentsOf: note, encoding: .utf8).split(whereSeparator: \.isWhitespace),
            let first = words.first, let process = pid_t(first),
            let written = (try? FileManager.default.attributesOfItem(atPath: note.path))?[.modificationDate] as? Date,
            let started = info(process)?.kp_proc.p_starttime, Double(started.tv_sec) <= written.timeIntervalSince1970
        else { return nil }
        let tty = words.count > 1 && words[1].hasPrefix("/dev/") ? String(words[1]) : nil
        return Window(process: process, tty: tty)
    }

    private static func info(_ process: pid_t) -> kinfo_proc? {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, process]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        return sysctl(&query, 4, &info, &size, nil, 0) == 0 && size > 0 ? info : nil
    }

    /// The app the window belongs to: the first one above the script.
    private static func app(of process: pid_t) -> NSRunningApplication? {
        var process = process
        while process > 1 {
            if let app = NSRunningApplication(processIdentifier: process), app.bundleURL?.pathExtension == "app" {
                return app
            }
            guard let parent = info(process)?.kp_eproc.e_ppid else { return nil }
            process = parent
        }
        return nil
    }

    /// Brings the tab of a chat to the front, in Ghostty, Terminal and iTerm. Other terminals only come to the front
    /// themselves. False when its window is closed.
    static func show(_ key: Key, else choice: TerminalChoice) async -> Bool {
        guard let window = window(key) else { return false }
        let chosen: URL? = if case .app(let url) = choice { url } else if choice == .automatic { standard } else { nil }
        guard let app = Self.app(of: window.process)?.bundleURL ?? chosen else { return true }
        if let tty = window.tty, let script = TerminalScript.focus(tty, in: Bundle(url: app)?.bundleIdentifier),
            await osascript(script) == "yes"
        {
            return true
        }
        // Not a terminal that can be asked for one tab, or macOS doesn't let PRty ask.
        _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: .init())
        return true
    }
}
