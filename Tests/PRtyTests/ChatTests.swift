import Foundation
import PRtyCore
import Testing

@testable import prty

@Suite struct CheckoutsOnThisMac {
    private func checkout(_ remotes: [String: String]) async throws -> String {
        let folder = try temporaryFolder().path
        _ = try #require(await CLI.run("/usr/bin/git", ["init", folder]))
        for (name, address) in remotes {
            _ = try #require(await CLI.run("/usr/bin/git", ["-C", folder, "remote", "add", name, address]))
        }
        return folder
    }

    /// A chat about a PR may only start in a checkout of its own repository.
    @Test func areOnlyUsedForTheirRepository() async throws {
        let folder = try await checkout([
            "origin": "git@github.com:sam/web.git", "upstream": "https://github.com/acme/web",
        ])
        #expect(await Checkout.find("acme/web", chosen: folder) == folder)
        #expect(await Checkout.find("sam/web", chosen: folder) == folder, "a fork has both")
        #expect(await Checkout.find("acme/api", chosen: folder) == nil)
    }

    @Test func thatAreGoneAreAskedForAgain() async {
        #expect(await Checkout.find("acme/web", chosen: home.appending(path: "gone").path) == nil)
        #expect(await Checkout.find("acme/web", chosen: nil) == nil)
    }
}

/// A chat is started as from the list, with a terminal that only keeps a copy of its script. Nothing in it runs.
@MainActor @Suite(.serialized) struct CommandsOfRepositories {
    private let session = UUID()

    /// PRs of acme/web and acme/api, both with a checkout, and a chat about the first one that Claude Code can go on with.
    private func desk(_ keys: Key...) async throws -> Desk {
        var saved = Saved()
        saved.login = "me"
        for repo in ["acme/web", "acme/api"] {
            let folder = try temporaryFolder().path
            _ = try #require(await CLI.run("/usr/bin/git", ["init", folder]))
            let address = "https://github.com/\(repo)"
            _ = try #require(await CLI.run("/usr/bin/git", ["-C", folder, "remote", "add", "origin", address]))
            // Without this a chat would ask with a dialog on your screen.
            try #require(await Checkout.find(repo, chosen: folder) == folder)
            saved.memory.folders[repo] = folder
        }
        saved.memory.chats[keys[0]] = Chat(
            startedAt: .now, session: session, folder: saved.memory.folders[keys[0].repo])
        let desk = Desk(saved: saved)
        var snapshot = Snapshot()
        for key in keys {
            snapshot.requested.insert(key)
            snapshot.subjects.merge(requests(key).subjects) { old, _ in old }
        }
        desk.take(snapshot)
        desk.model.use(.own)
        desk.model.open()
        return desk
    }

    private func row(_ key: Key, on desk: Desk) throws -> Row { try #require(desk.model.walk.first { $0.id == key }) }

    /// The commands of the script that a chat about `key`, or about what is selected, hands to the terminal.
    private func chat(_ key: Key, on desk: Desk) async throws -> [String] {
        let copy = try temporaryFolder().appending(path: "copy")
        desk.model.ownTerminal = "cp -p {chat} \(copy.path).part && mv \(copy.path).part \(copy.path)"
        desk.model.open()
        desk.model.act(.chat, on: try row(key, on: desk), always: true)
        for _ in 0..<1000 where !FileManager.default.fileExists(atPath: copy.path) {
            try await Task.sleep(for: .milliseconds(10))
        }
        let script = try String(contentsOf: copy, encoding: .utf8)
        // The chat is kept right after the terminal opened.
        try await Task.sleep(for: .milliseconds(200))
        return script.split(separator: " -lic ").dropFirst().map(String.init)
    }

    @Test func areOnlyForTheirRepository() async throws {
        let desk = try await desk(key(61), key(62, "acme/api"))
        desk.model.setCommand("codex", for: "acme/web")
        #expect(try await chat(key(61), on: desk).allSatisfy { $0.hasPrefix("'codex ") })
        #expect(try await chat(key(62, "acme/api"), on: desk).allSatisfy { $0.hasPrefix("'claude --session-id ") })
        desk.model.setCommand("  ", for: "acme/web")
        #expect(desk.model.command(for: "acme/web").text == "claude")
        #expect(desk.model.command(for: "Acme/Web").text == "claude")
    }

    @Test func areForSeveralPRsToo() async throws {
        let desk = try await desk(key(63), key(64))
        desk.model.setCommand("claude-work", for: "acme/web")
        for number in [63, 64] { desk.model.select(key(number), true) }
        let commands = try await chat(key(63), on: desk)
        #expect(commands.count == 1)
        #expect(commands[0].hasPrefix("'claude-work "))
        #expect(commands[0].contains("pull/63") && commands[0].contains("pull/64"))
    }

    /// From claude to another command and back: each does what it can, and the chat of Claude Code is still there.
    @Test func sayWhetherAChatGoesOn() async throws {
        let desk = try await desk(key(65))
        let id = session.uuidString.lowercased()
        #expect(desk.model.actions(on: try row(key(65), on: desk)).contains(.resume))
        desk.model.setCommand("codex", for: "acme/web")
        #expect(desk.model.actions(on: try row(key(65), on: desk)).contains(.chat))
        let other = try await chat(key(65), on: desk)
        #expect(other.count == 1)
        #expect(!other[0].contains(id))

        // Another account of Claude Code does not have the chat, so the second command starts it there.
        desk.model.setCommand("CLAUDE_CONFIG_DIR=~/.work claude", for: "acme/web")
        #expect(desk.model.actions(on: try row(key(65), on: desk)).contains(.resume))
        let back = try await chat(key(65), on: desk)
        #expect(back.count == 2)
        #expect(back[0].hasPrefix("'CLAUDE_CONFIG_DIR=~/.work claude --resume \(id)' || "))
        #expect(back[1].hasPrefix("'CLAUDE_CONFIG_DIR=~/.work claude --session-id \(id) "))

        // So does an alias for another account.
        desk.model.setCommand("claude-work", for: "acme/web")
        #expect(desk.model.actions(on: try row(key(65), on: desk)).contains(.resume))
        let alias = try await chat(key(65), on: desk)
        #expect(alias.count == 2)
        #expect(alias[0].hasPrefix("'claude-work --resume \(id)' || "))

        desk.model.chatCommand = "codex"
        desk.model.setCommand("", for: "acme/web")
        #expect(desk.model.actions(on: try row(key(65), on: desk)).contains(.chat), "the general one")
    }

    @Test func areKeptUntilYouClearThem() async throws {
        let desk = try await desk(key(66))
        desk.model.setCommand("codex", for: "acme/web")
        #expect(desk.restarted().command(for: "acme/web").text == "codex")
        desk.take(requests(key(66)), login: "sam")
        #expect(desk.restarted().command(for: "acme/web").text == "codex", "another account on GitHub")
        #expect(desk.restarted().folders == desk.model.folders)
        desk.model.setCommand("", for: "acme/web")
        #expect(desk.restarted().commands.isEmpty)
        #expect(desk.model.checkouts == ["acme/api", "acme/web"])
        desk.model.setCommand("codex", for: "acme/web")
        desk.model.removeCheckout("acme/web")
        #expect(desk.model.checkouts == ["acme/api"])
        #expect(desk.restarted().command(for: "acme/web").text == "claude")
    }

    /// Its folder can go while its command stays: a chat asked for the folder, and you canceled.
    @Test func areListedWithoutAFolder() {
        let desk = Desk()
        desk.model.pretend(folders: [:], commands: ["acme/web": "codex"])
        #expect(desk.model.checkouts == ["acme/web"])
        desk.model.setCommand("", for: "acme/web")
        #expect(desk.model.checkouts == ["acme/web"], "the field stays while you type another one")
    }
}

@MainActor @Suite struct ChatWindows {
    private func start(_ number: Int, in choice: TerminalChoice = .own, own: String) async throws {
        try await Terminal.start([key(number)], ["claude 'a b'"], folder: home.path, in: choice, own: own)
    }

    @Test func yourOwnCommandGetsAScriptItCanRun() async throws {
        let copy = try temporaryFolder().appending(path: "copy").path
        try await start(1, own: "cp -p {chat} \(copy)")
        #expect(FileManager.default.isExecutableFile(atPath: copy))
        #expect(try FileManager.default.attributesOfItem(atPath: copy)[.posixPermissions] as? Int == 0o700)
        #expect(try String(contentsOfFile: copy, encoding: .utf8).contains("claude"))
        #expect(await CLI.run("/bin/sh", ["-n", copy]) != nil)
    }

    /// Each of these says why in the list, instead of doing nothing.
    @Test func whatCannotOpenSaysSo() async {
        await #expect(throws: Terminal.Failure.self) { try await start(2, own: "  ") }
        await #expect(throws: Terminal.Failure.self) { try await start(2, own: "false") }
        await #expect(throws: Terminal.Failure.self) {
            try await start(2, in: .app(home.appending(path: "Gone.app")), own: "")
        }
    }

    /// What the script of a chat writes down while its window is open.
    private func note(_ number: Int, process: Int32, at date: Date = .now) throws {
        let chats = home.appending(path: "chats")
        try FileManager.default.createDirectory(at: chats, withIntermediateDirectories: true)
        let file = chats.appending(path: "acme--web-\(number).window")
        try "\(process) /dev/ttys001\n".write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
    }

    @Test func areOpenWhileTheirProcessRuns() throws {
        #expect(!Terminal.isOpen(key(3)))
        try note(3, process: getpid())
        #expect(Terminal.isOpen(key(3)))
        let ended = Process()
        ended.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try ended.run()
        ended.waitUntilExit()
        try note(3, process: ended.processIdentifier)
        #expect(!Terminal.isOpen(key(3)))
    }

    /// macOS gives the number of a process again. PRty would bring some other window to the front.
    @Test func areNotMistakenForALaterProcess() throws {
        try note(4, process: getpid(), at: Date(timeIntervalSince1970: 0))
        #expect(!Terminal.isOpen(key(4)))
    }
}
