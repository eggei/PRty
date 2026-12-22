import Foundation

/// How the last "Restart & Install" ended, from the last line `script/install-update.sh` writes to its log:
/// `result: installed 1.2.3`, `result: rolled back 1.2.3`, `result: refused 1.2.3` or `result: failed 1.2.3`.
/// The line is only matched against this fixed form, never run.
public enum InstallResult: Equatable, Sendable {
    case installed(Version)
    /// Rolled back, refused or failed: the old app is the one that runs.
    case notInstalled(Version)

    /// The most of the log's end that is read.
    public static let largestTail = 4096

    /// The result in the log's last line, or nil when that line is anything else, such as a swap still going.
    public init?(log: String) {
        let lines = log.split(separator: "\n", omittingEmptySubsequences: true)
        guard let last = lines.last, last.hasPrefix("result: ") else { return nil }
        let words = last.dropFirst("result: ".count).split(separator: " ", omittingEmptySubsequences: false)
        guard let number = words.last, let version = Version(String(number)) else { return nil }
        switch words.dropLast().joined(separator: " ") {
        case "installed": self = .installed(version)
        case "rolled back", "refused", "failed": self = .notInstalled(version)
        default: return nil
        }
    }
}
