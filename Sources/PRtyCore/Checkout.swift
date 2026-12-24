import Foundation

/// True when one of the addresses is the repository's, in any form git takes: git@github.com:owner/repo.git, https://github.com/owner/repo.
public func isRepo(_ repo: String, _ remotes: [String]) -> Bool {
    remotes.contains { remote in
        let name = remote.split { $0 == "/" || $0 == ":" }.suffix(2).joined(separator: "/").lowercased()
        return (name.hasSuffix(".git") ? String(name.dropLast(4)) : name) == repo.lowercased()
    }
}

/// "owner/repo" for each GitHub address among a checkout's remotes, without repeats. Takes every form git does:
/// git@github.com:owner/repo.git, https://github.com/owner/repo, or a host alias such as git@github-work:owner/repo.git.
public func gitHubRepos(_ remotes: [String]) -> [String] {
    var repos: [String] = []
    for remote in remotes {
        let address = Substring(remote.trimmingCharacters(in: .whitespaces))
        let host: Substring
        let path: Substring
        if let scheme = address.range(of: "://") {
            let rest = address[scheme.upperBound...]
            guard let slash = rest.firstIndex(of: "/") else { continue }
            (host, path) = (rest[..<slash], rest[rest.index(after: slash)...])
        } else if let colon = address.firstIndex(of: ":") {
            (host, path) = (address[..<colon], address[address.index(after: colon)...])
        } else {
            continue
        }
        var parts = path.split(separator: "/")
        guard host.lowercased().contains("github"), parts.count >= 2 else { continue }
        var name = String(parts.removeLast())
        if name.hasSuffix(".git") { name.removeLast(4) }
        let repo = "\(parts.removeLast())/\(name)"
        guard !name.isEmpty, !repos.contains(where: { $0.lowercased() == repo.lowercased() }) else { continue }
        repos.append(repo)
    }
    return repos
}

/// The folder kept for a repository.
public func checkout(of repo: String, in folders: [String: String]) -> String? { kept(for: repo, in: folders) }

/// What is kept under the name of a repository. GitHub and git may spell it in different cases.
func kept(for repo: String, in all: [String: String]) -> String? {
    all[repo] ?? all.first { $0.key.lowercased() == repo.lowercased() }?.value
}
