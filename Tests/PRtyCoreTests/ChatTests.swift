import Foundation
import Testing

@testable import PRtyCore

private let link = URL(string: "https://github.com/acme/web/pull/2")!

/// What the shell makes of it.
private func run(_ program: String, _ arguments: [String]) throws -> String {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: program)
    process.arguments = arguments
    process.standardOutput = pipe
    // The shells complain about a missing folder and terminal, as they should: it is no failure of a test.
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}

/// The shells a chat may run in, those on this machine. fish only if it is installed.
private let shells: [String] = [
    "/bin/sh", "/bin/bash", "/bin/zsh", "/usr/bin/fish", "/usr/local/bin/fish", "/opt/homebrew/bin/fish",
]
.filter(FileManager.default.isExecutableFile(atPath:))

/// Runs a chat's script in `folder` with `shell` as your shell, and returns what it printed. Your own shell
/// settings stay out of it: the shell's home is the folder.
///
/// An empty command is a plain shell, which waits for you. Run from a terminal, it would take that terminal
/// over, even with nothing to read. So there `true` stands in for the shell, and ends at once.
private func chat(
    _ command: String, prompt: String = "hi", urls: [URL] = [link], title: String? = nil, shell: String,
    in folder: URL, checkout: URL? = nil
) throws -> String {
    let command = ChatCommand(command)
    let shell = command.text.isEmpty ? "/usr/bin/true" : shell
    let script = chatScript(
        command, prompt: prompt, urls: urls, in: (checkout ?? folder).path, shell: shell,
        note: folder.appending(path: "window").path, title: title)
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", script]
    process.environment = [
        "PATH": "/usr/bin:/bin", "HOME": folder.path, "XDG_CONFIG_HOME": folder.path, "ZDOTDIR": folder.path,
    ]
    process.currentDirectoryURL = folder
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}

private func folder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "acme's web \(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

@Suite struct Chats {
    @Test func theChatWaitsForYou() {
        #expect(
            chatPrompt(FirstMessage.standard, urls: [link]) == """
                Context only. Reply "OK" and wait for my instructions.

                https://github.com/acme/web/pull/2
                """)
        #expect(chatPrompt("  ", urls: [link]) == chatPrompt(FirstMessage.standard, urls: [link]), "empty is standard")
    }

    @Test func aStackIsOnlyItsNumber() {
        var snapshot = Snapshot()
        snapshot.pulls["acme/web"] = [
            PullRef(1, base: "main", head: "b1", stack: 7), PullRef(2, base: "b1", head: "b2", stack: 7),
            PullRef(3, base: "b2", head: "b3"),
        ]
        #expect(snapshot.stack(of: Key("acme/web", 3)) == nil)
        #expect(snapshot.stack(of: Key("acme/api", 2)) == nil)
        #expect(
            chatPrompt(FirstMessage.standard, urls: [link], stack: snapshot.stack(of: Key("acme/web", 2))) == """
                Context only. Reply "OK" and wait for my instructions.

                https://github.com/acme/web/pull/2

                It is part of the stack #7.
                """)
    }

    @Test func yourOwnFirstMessage() {
        #expect(
            chatPrompt("Look at {url} with me", urls: [link]) == "Look at https://github.com/acme/web/pull/2 with me")
        #expect(
            chatPrompt("Hello", urls: [link]) == "Hello\n\nhttps://github.com/acme/web/pull/2", "the link at the end")
    }

    @Test(arguments: [
        ("claude", #"claude "$PRTY_PROMPT""#), ("claude {prompt}", #"claude "$PRTY_PROMPT""#),
        ("codex --full-auto  {prompt}", #"codex --full-auto  "$PRTY_PROMPT""#),
        ("aider --message {prompt} {url}", #"aider --message "$PRTY_PROMPT" "$PRTY_URL""#),
        ("cd ~/dev && claude", #"cd ~/dev && claude "$PRTY_PROMPT""#), (" open {url} ", #"open "$PRTY_URL""#),
    ])
    func theCommandGetsVariables(_ command: String, _ line: String) {
        #expect(ChatCommand(command).problem == nil)
        #expect(ChatCommand(command).line == line)
    }

    @Test(arguments: ["'{url}'", "\"{prompt}\"", "x{url}", "{url}x", "--message={prompt}", "{prompt}{url}", "a {url};"])
    func aPlaceholderIsAWordOfItsOwn(_ command: String) {
        #expect(ChatCommand("claude \(command)").problem != nil)
        #expect(ChatCommand("claude \(command)").line == nil)
    }

    @Test func emptyIsAPlainShell() {
        #expect(ChatCommand("  ").text.isEmpty)
        #expect(ChatCommand("").line == nil)
        #expect(ChatCommand("").problem == nil)
    }

    @Test(arguments: ["plain", "two words", "it's", "$(echo no) `no` \"x\"", "a\n\nb", "", "~"])
    func quotingSurvivesTheShell(_ text: String) throws {
        #expect(try run("/bin/sh", ["-c", "printf %s \(shellQuoted(text))"]) == text)
    }

    @Test func theCommandGetsThePromptAndTheLinks() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let two = [link, URL(string: "https://github.com/acme/web/pull/3")!]
        for shell in shells {
            #expect(try chat("printf '<%s>'", prompt: "a b", shell: shell, in: folder) == "<a b>", "\(shell)")
            #expect(
                try chat("printf '<%s>' {url} {prompt}", prompt: "a\nb", urls: two, shell: shell, in: folder)
                    == "<https://github.com/acme/web/pull/2 https://github.com/acme/web/pull/3><a\nb>", "\(shell)")
        }
    }

    /// An empty command is your shell, with the links above it. A stand-in ends at once (see `chat`), and
    /// `theScriptRunsOnlyTheChatCommand` checks that the real one starts as a login shell.
    @Test func aPlainShellShowsTheLinks() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let said = try chat("", shell: "/bin/sh", in: folder)
        #expect(said.hasPrefix("https://github.com/acme/web/pull/2\n"))
        #expect(!said.contains("ended with error"), "leaving the shell is no error")
    }

    @Test func theScriptStopsWhenTheFolderIsGone() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // Which error depends on the shell: 1 on a Mac, 2 on Linux.
        let said = try chat("echo one", shell: "/bin/sh", in: folder, checkout: folder.appending(path: "gone"))
        #expect(said.contains("ended with error "), "the folder is gone")
        #expect(!said.contains("one"), "nothing runs in another folder")
        #expect(try chat("pwd; echo {url}", shell: "/bin/sh", in: folder).hasPrefix(folder.path + "\n"))
        #expect(try chat("sh -c 'exit 7' {prompt}", shell: "/bin/sh", in: folder).contains("ended with error 7"))
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "window").path), "gone when it closes")
    }

    @Test(arguments: [
        ("git@github.com:Acme/web.git", true), ("https://github.com/acme/web", true),
        ("https://github.com/acme/web.git/", true), ("ssh://git@github.com/acme/web.git", true),
        ("git@github-work:acme/web.git", true), ("git@github.com:acme/web-app.git", false),
        ("git@github.com:dana/web.git", false), ("web", false), ("", false),
    ])
    func whichRepository(_ remote: String, _ isIt: Bool) { #expect(isRepo("acme/web", [remote]) == isIt) }

    @Test func aCheckoutNamesItsGitHubRepositories() {
        #expect(gitHubRepos(["git@github.com:acme/web.git"]) == ["acme/web"])
        #expect(
            gitHubRepos(["https://github.com/dana/web", "git@github.com:acme/web.git"]) == ["dana/web", "acme/web"],
            "a fork and the one it came from")
        #expect(
            gitHubRepos([
                "https://github.com/acme/web.git/", "ssh://git@github.com/Acme/Web.git", "git@github-work:acme/web.git",
            ]) == ["acme/web"], "once")
        #expect(gitHubRepos(["https://token@github.com:443/acme/web"]) == ["acme/web"])
        #expect(
            gitHubRepos(["git@gitlab.com:acme/web.git", "/srv/git/web.git", "web", "", "https://github.com/acme"])
                .isEmpty)
    }

    @Test func aKeptCheckoutIsFoundInAnyCase() {
        #expect(checkout(of: "acme/web", in: ["Acme/Web": "/a"]) == "/a")
        #expect(checkout(of: "acme/web", in: ["acme/web-app": "/a"]) == nil)
    }

    /// PRty used to keep a session and a folder for each chat. A list saved then still opens.
    @Test func aListWithChatsFromBeforeStillLoads() throws {
        var all = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Memory())) as! [String: Any]
        all["chats"] = [
            ["repo": "acme/web", "number": 2],
            ["startedAt": 0, "session": "0B5C1F6E-8E0A-4E7E-9B57-1D8D6E0C7A11", "folder": "/tmp/web"],
        ]
        all["folders"] = ["acme/web": "/tmp/web"]
        let memory = try JSONDecoder().decode(Memory.self, from: JSONSerialization.data(withJSONObject: all))
        #expect(memory.folders == ["acme/web": "/tmp/web"])
        let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(memory)) as! [String: Any]
        #expect(saved["chats"] == nil, "and they are not saved again")
    }

    @Test func yourOwnTerminalCommand() {
        #expect(terminalCommand("wezterm start -- {chat}", script: "/tmp/a") == "wezterm start -- /tmp/a")
        #expect(terminalCommand("kitty ", script: "/tmp/a b") == "kitty '/tmp/a b'")
    }
}

/// Rule 1 in SECURITY.md: a chat opens your checkout as it is and runs only the chat command.
@Suite struct ChatsLeaveTheCheckout {
    @Test(arguments: ["claude", "claude {prompt}", "codex {prompt}", "aider", ""])
    func noGitAndNoGH(_ command: String) {
        let script = chatScript(
            ChatCommand(command), prompt: chatPrompt(FirstMessage.standard, urls: [link], stack: 7), urls: [link],
            in: "/tmp/web", shell: "/bin/zsh", note: "/tmp/web.window", title: "acme/web#2")
        #expect(script.firstMatch(of: /\b(git|gh)\b/) == nil, "\(script)")
    }

    /// A stand-in shell writes down what it is asked to run, and stand-ins for git and gh write down that they ran.
    @Test func theScriptRunsOnlyTheChatCommand() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "acme web \(UUID())")
        let bin = folder.appending(path: "bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = shellQuoted(folder.appending(path: "log").path)
        func tool(_ name: String, _ body: String) throws -> String {
            let path = bin.appending(path: name).path
            try "#!/bin/sh\n\(body)\n".write(toFile: path, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
            return path
        }
        for name in ["git", "gh"] { _ = try tool(name, "echo \(name) >> \(log)") }
        let shell = try tool("shell", "printf '%s ' \"$(pwd)\" \"$@\" >> \(log); echo >> \(log)")
        for command in ["claude {prompt}", ""] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [
                "-c",
                chatScript(
                    ChatCommand(command), prompt: "a b", urls: [link], in: folder.path, shell: shell,
                    note: folder.appending(path: "window").path),
            ]
            process.environment = ["PATH": "\(bin.path):/usr/bin:/bin"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
        }
        #expect(
            try String(contentsOfFile: folder.appending(path: "log").path, encoding: .utf8)
                == "\(folder.path) -lic claude \"$PRTY_PROMPT\" \n\(folder.path) -li \n")
    }
}

/// Rule 8 in SECURITY.md: no text from GitHub is ever run, in any shell. It is only in variables, never in a command.
@Suite struct ChatsNeverRunGitHubText {
    /// Each would write a file named `ran` if a shell took it for a command: sh, bash and zsh, fish, or a quote that ends.
    static let hostile = [
        "$(touch ran)", "`touch ran`", "'; touch ran; '", "\"; touch ran; \"", "(touch ran)", "\ntouch ran\n",
        "x'\"$(touch ran)\"'y", "$PRTY_PROMPT; touch ran", "{url} {prompt}", "%s %n \\ \u{1b}]0;x\u{07}",
    ]

    @Test func inThePromptTheLinksAndTheTitle() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let ran = folder.appending(path: "ran").path
        // A link may hold $ ( ) ' ; & and more: GitHub decides what it is.
        let urls = try [
            #require(URL(string: "https://github.com/acme/web/pull/1$(touch%20ran)")),
            #require(URL(string: "https://github.com/acme/web/pull/2';touch$IFS'ran';'")),
            #require(URL(string: "https://github.com/acme/web/pull/3&&touch$IFS;ran")),
        ]
        for shell in shells {
            for text in Self.hostile {
                for command in ["printf '<%s>'", "printf '<%s>' {prompt} {url}", ""] {
                    _ = try chat(command, prompt: text, urls: urls, title: text, shell: shell, in: folder)
                    #expect(!FileManager.default.fileExists(atPath: ran), "\(shell), \(command): \(text)")
                    try? FileManager.default.removeItem(atPath: ran)
                }
                // And it arrives as it is.
                #expect(try chat("printf '<%s>'", prompt: text, shell: shell, in: folder) == "<\(text)>", "\(shell)")
            }
        }
    }

    /// The command is yours, so it is the only text the shell reads. GitHub's text is not in it, nor in the script
    /// outside the quoted variables.
    @Test func theScriptHasNoGitHubTextOutsideItsVariables() {
        for text in Self.hostile {
            let script = chatScript(
                ChatCommand("claude {prompt}"), prompt: text, urls: [link], in: "/tmp/web", shell: "/bin/zsh",
                note: "/tmp/w")
            let line = script.split(separator: "\n").first { $0.contains(" -lic ") }
            #expect(line == "cd /tmp/web && { /bin/zsh -lic 'claude \"$PRTY_PROMPT\"'; } || {")
            #expect(script.contains("PRTY_PROMPT=\(shellQuoted(text))\n"))
        }
    }
}
