import AppKit
import PRtyCore

/// The one place PRty opens a link, in your browser. Only pages on github.com open (rule 8 in SECURITY.md).
@MainActor
enum Browser {
    /// False when the link is refused, and nothing opened.
    static func open(_ url: URL) -> Bool {
        guard isGitHubPage(url) else { return false }
        NSWorkspace.shared.open(url)
        return true
    }
}
