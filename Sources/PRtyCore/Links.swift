import Foundation

/// Rule 8 in SECURITY.md: the only links PRty opens are pages on github.com. They come from GitHub's
/// answers, so nothing else gets through: no other scheme, host or port, and no name or password before the host.
public func isGitHubPage(_ url: URL) -> Bool {
    url.scheme?.lowercased() == "https" && url.host(percentEncoded: true)?.lowercased() == "github.com"
        && url.user == nil && url.password == nil && (url.port ?? 443) == 443
}

/// GitHub CLI's own page on how to install it, for every system and package manager.
public let gitHubCLIInstall = URL(string: "https://github.com/cli/cli#installation")!
