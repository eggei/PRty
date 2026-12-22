import AppKit
import PRtyCore

/// The folder a repository is checked out in on this Mac.
enum Checkout {
    /// The one you chose, while it is still a checkout of the repository.
    static func find(_ repo: String, chosen: String?) async -> String? {
        guard let chosen, await holds(repo, in: chosen) else { return nil }
        return chosen
    }

    private static func holds(_ repo: String, in folder: String) async -> Bool {
        isRepo(repo, await remotes(in: folder))
    }

    /// The addresses of the folder's git remotes.
    private static func remotes(in folder: String) async -> [String] {
        let said = await git(folder, "config", "--get-regexp", #"^remote\..*\.url$"#) ?? ""
        return said.split(separator: "\n").compactMap { $0.split(separator: " ", maxSplits: 1).last.map(String.init) }
    }

    private static func git(_ folder: String, _ arguments: String...) async -> String? {
        await CLI.run("/usr/bin/git", ["-C", folder] + arguments)
    }

    /// Asks until you choose a checkout of it. Nil when you cancel.
    @MainActor static func ask(_ repo: String) async -> String? {
        let dialog = panel("Where is \(repo) on this Mac? Chats about its PRs start in that folder.")
        while true {
            NSApp.activate()
            guard await dialog.begin() == .OK, let folder = dialog.url?.path else { return nil }
            if await holds(repo, in: folder) { return await git(folder, "rev-parse", "--show-toplevel") ?? folder }
            dialog.message = "That folder is not a checkout of \(repo). Choose the one that is."
        }
    }

    /// Asks until you choose a checkout of a GitHub repository: its folder, and every repository its remotes name,
    /// such as a fork and the one it came from. Nil when you cancel.
    @MainActor static func choose() async -> (folder: String, repos: [String])? {
        let dialog = panel("Choose a checkout. Chats about the PRs of its repository start in that folder.")
        while true {
            NSApp.activate()
            guard await dialog.begin() == .OK, let folder = dialog.url?.path else { return nil }
            let repos = gitHubRepos(await remotes(in: folder))
            if !repos.isEmpty { return (await git(folder, "rev-parse", "--show-toplevel") ?? folder, repos) }
            dialog.message = "That folder is not a checkout of a GitHub repository. Choose one that is."
        }
    }

    @MainActor private static func panel(_ message: String) -> NSOpenPanel {
        let dialog = NSOpenPanel()
        dialog.canChooseFiles = false
        dialog.canChooseDirectories = true
        dialog.prompt = "Choose"
        // Over a pinned list.
        dialog.level = .modalPanel
        dialog.message = message
        return dialog
    }
}
