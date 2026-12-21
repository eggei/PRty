import Foundation

/// True when one of the addresses is the repository's, in any form git takes: git@github.com:owner/repo.git, https://github.com/owner/repo.
public func isRepo(_ repo: String, _ remotes: [String]) -> Bool {
    remotes.contains { remote in
        let name = remote.split { $0 == "/" || $0 == ":" }.suffix(2).joined(separator: "/").lowercased()
        return (name.hasSuffix(".git") ? String(name.dropLast(4)) : name) == repo.lowercased()
    }
}
