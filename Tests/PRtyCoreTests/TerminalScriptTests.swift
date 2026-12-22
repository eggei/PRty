import Foundation
import Testing

@testable import PRtyCore

/// Rule 9 in SECURITY.md: the AppleScript Chat sends only selects the tab of a chat, or has Ghostty open the chat's
/// own script. It never types into a terminal or has it run anything else.
@Suite struct TerminalScripts {
    private static let apps = [TerminalScript.ghostty, TerminalScript.terminal, TerminalScript.iTerm]
    private static let all =
        apps.compactMap { TerminalScript.focus("/dev/ttys004", in: $0) } + [
            TerminalScript.open(inGhostty: "/Users/octocat/Library/Caches/prty/chats/acme--web-2")
        ]

    /// What each terminal's dictionary has for typing or running something, and what controls any app.
    @Test(arguments: all) func neverTypeOrRunAnything(_ script: [String]) {
        let text = script.joined(separator: "\n").lowercased()
        for word in [
            "do script", "write text", "input text", "keystroke", "key code", "do shell script", "system events",
            "run script", "load script", "send text",
        ] {
            #expect(!text.contains(word), "\(word) in \(text)")
        }
    }

    /// Each talks to one terminal, the one the chat is in.
    @Test(arguments: apps) func tellOnlyTheTerminalOfTheChat(_ app: String) throws {
        let script = try #require(TerminalScript.focus("/dev/ttys004", in: app))
        #expect(script.filter { $0.lowercased().contains("tell") } == ["tell application id \"\(app)\"", "end tell"])
    }

    @Test func otherTerminalsAreNotAsked() {
        #expect(TerminalScript.focus("/dev/ttys004", in: "org.alacritty") == nil)
        #expect(TerminalScript.focus("/dev/ttys004", in: nil) == nil)
    }

    /// A tab is only selected: the lines that are not the same in every script compare, select or focus.
    @Test(arguments: apps) func onlySelectATab(_ app: String) throws {
        let script = try #require(TerminalScript.focus("/dev/ttys004", in: app))
        let allowed = [
            "tell application id \"\(app)\"", "end tell", "activate", "return \"yes\"", "end if", "end repeat",
            "focus t", "set selected of t to true", "set index of w to 1", "select w", "select t", "select s",
            "repeat with t in terminals", "repeat with w in windows", "repeat with t in tabs of w",
            "repeat with s in sessions of t",
        ]
        let rest = script.filter { !allowed.contains($0) }
        #expect(rest.count == 1 && rest[0].hasPrefix("if tty of ") && rest[0].hasSuffix(" then"), "\(rest)")
    }

    /// Ghostty is only given PRty's own script, as a new tab or window.
    @Test func ghosttyOnlyGetsTheChatsScript() {
        let script = TerminalScript.open(inGhostty: "/tmp/chats/acme--web-2")
        #expect(
            script == [
                "tell application id \"com.mitchellh.ghostty\"", "set c to new surface configuration",
                "set command of c to \"/tmp/chats/acme--web-2\"", "if (count windows) > 0 then",
                "new tab in front window with configuration c", "else", "new window with configuration c", "end if",
                "activate", "end tell", "return \"yes\"",
            ])
    }

    /// The tty is one AppleScript string, whatever is in it.
    @Test(arguments: apps) func theTTYIsQuoted(_ app: String) throws {
        let tty = #"/dev/ttys0" then do shell script "touch ran" -- \"#
        let script = try #require(TerminalScript.focus(tty, in: app))
        let line = try #require(script.first { $0.hasPrefix("if tty of ") })
        let after = try #require(line.firstRange(of: " is ")).upperBound
        let (text, rest) = try #require(string(in: line[after...]))
        #expect(text == tty)
        #expect(rest == " then")
    }

    /// So is the path of the script, quoted for the shell first, as Ghostty runs the command with one.
    @Test func theScriptIsQuoted() throws {
        let path = #"/tmp/a "b" \c 'd' $(touch ran)"#
        let script = TerminalScript.open(inGhostty: path)
        let line = try #require(script.first { $0.hasPrefix("set command of c to ") })
        let (text, rest) = try #require(string(in: line.dropFirst("set command of c to ".count)))
        #expect(text == shellQuoted(path))
        #expect(rest.isEmpty)
        let shell = Process()
        let pipe = Pipe()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "printf %s \(text)"]
        shell.currentDirectoryURL = FileManager.default.temporaryDirectory
        shell.standardOutput = pipe
        try shell.run()
        let printed = pipe.fileHandleForReading.readDataToEndOfFile()
        shell.waitUntilExit()
        #expect(String(decoding: printed, as: UTF8.self) == path)
    }

    /// Resume finds the tab by what the chat's script writes down: its process, and its terminal device.
    @Test func theChatWritesDownItsTerminal() {
        let script = chatScript(
            ChatCommand(""), prompt: "a", urls: [], in: "/tmp/web", shell: "/bin/zsh", note: "/tmp/web.window")
        #expect(script.contains(#"printf '%s %s\n' "$$" "$(tty)" > /tmp/web.window"#))
    }

    /// Reads an AppleScript string at the start of `line`, as AppleScript does: `\"` and `\\` are one character, and
    /// the first other `"` ends it. Nil if it doesn't end. Then what follows it.
    private func string(in line: Substring) -> (String, Substring)? {
        guard line.first == "\"" else { return nil }
        var text = ""
        var rest = line.dropFirst()
        while let next = rest.first {
            rest = rest.dropFirst()
            switch next {
            case "\"": return (text, rest)
            case "\\":
                guard let escaped = rest.first, escaped == "\"" || escaped == "\\" else { return nil }
                text.append(escaped)
                rest = rest.dropFirst()
            default: text.append(next)
            }
        }
        return nil
    }
}
