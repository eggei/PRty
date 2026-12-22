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

@MainActor @Suite struct ChatWindows {
    private func start(_ number: Int, in choice: TerminalChoice = .own, own: String) async throws {
        try await Terminal.start(
            [key(number)], ChatCommand("claude {prompt}"), prompt: "a b",
            urls: [URL(string: "https://github.com/acme/web/pull/\(number)")!], folder: home.path, in: choice, own: own)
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
    private func note(_ number: Int, process: Int32, tty: String = "/dev/ttys001", at date: Date = .now) throws {
        let chats = home.appending(path: "chats")
        try FileManager.default.createDirectory(at: chats, withIntermediateDirectories: true)
        let file = chats.appending(path: "acme--web-\(number).window")
        try "\(process) \(tty)\n".write(to: file, atomically: true, encoding: .utf8)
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

    /// A script run without a terminal device writes "not a tty". Its window is open all the same.
    @Test func areOpenWithoutATerminalDevice() throws {
        try note(5, process: getpid(), tty: "not a tty")
        #expect(Terminal.isOpen(key(5)))
    }

    /// macOS gives the number of a process again. PRty would bring some other window to the front.
    @Test func areNotMistakenForALaterProcess() throws {
        try note(4, process: getpid(), at: Date(timeIntervalSince1970: 0))
        #expect(!Terminal.isOpen(key(4)))
    }
}
