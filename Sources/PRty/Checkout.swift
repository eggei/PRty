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
        let said = await git(folder, "config", "--get-regexp", #"^remote\..*\.url$"#) ?? ""
        return isRepo(repo, said.split(separator: "\n").compactMap { $0.split(separator: " ", maxSplits: 1).last.map(String.init) })
    }

    private static func git(_ folder: String, _ arguments: String...) async -> String? { await CLI.run("/usr/bin/git", ["-C", folder] + arguments) }

    /// Asks until you choose a checkout of it. Nil when you cancel.
    @MainActor static func ask(_ repo: String) async -> String? {
        let dialog = NSOpenPanel()
        dialog.canChooseFiles = false
        dialog.canChooseDirectories = true
        dialog.prompt = "Choose"
        // Over a pinned list.
        dialog.level = .modalPanel
        dialog.message = "Where is \(repo) on this Mac? Chats about its PRs start in that folder."
        while true {
            NSApp.activate()
            guard await dialog.begin() == .OK, let folder = dialog.url?.path else { return nil }
            if await holds(repo, in: folder) { return await git(folder, "rev-parse", "--show-toplevel") ?? folder }
            dialog.message = "That folder is not a checkout of \(repo). Choose the one that is."
        }
    }
}
