import AppKit
import PRtyCore

/// The one place PRty opens a link, in your browser. Only pages on github.com open (rule 8 in SECURITY.md).
@MainActor
enum Browser {
    /// False when the link is refused, and nothing opened. Tests give their own `show` instead of the browser.
    static func open(_ url: URL, show: (URL) -> Void = { NSWorkspace.shared.open($0) }) -> Bool {
        guard isGitHubPage(url) else { return false }
        show(url)
        return true
    }
}
