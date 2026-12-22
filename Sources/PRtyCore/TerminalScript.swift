/// The AppleScript Chat sends to a terminal, and nothing else (rule 9 in SECURITY.md). It only selects the tab of a
/// chat, or has Ghostty run the script PRty wrote for one. `Terminal.swift` runs it, one line for each `-e`.
public enum TerminalScript {
    public static let ghostty = "com.mitchellh.ghostty"
    public static let terminal = "com.apple.Terminal"
    public static let iTerm = "com.googlecode.iterm2"

    /// Selects the tab whose terminal device is `tty`, and brings it to the front. Nil for a terminal that can't be
    /// asked for one tab: it is only brought to the front.
    public static func focus(_ tty: String, in app: String?) -> [String]? {
        let tty = quoted(tty)
        return switch app {
        case ghostty:
            [
                "tell application id \"\(ghostty)\"", "repeat with t in terminals", "if tty of t is \(tty) then",
                "focus t", "activate", "return \"yes\"", "end if", "end repeat", "end tell",
            ]
        case terminal:
            [
                "tell application id \"\(terminal)\"", "repeat with w in windows", "repeat with t in tabs of w",
                "if tty of t is \(tty) then", "set selected of t to true", "set index of w to 1", "activate",
                "return \"yes\"", "end if", "end repeat", "end repeat", "end tell",
            ]
        case iTerm:
            [
                "tell application id \"\(iTerm)\"", "repeat with w in windows", "repeat with t in tabs of w",
                "repeat with s in sessions of t", "if tty of s is \(tty) then", "select w", "select t", "select s",
                "activate", "return \"yes\"", "end if", "end repeat", "end repeat", "end repeat", "end tell",
            ]
        default: nil
        }
    }

    /// Has Ghostty run `script`, the chat's own, in a new tab of its front window, or a new window. Opened as a file,
    /// Ghostty would ask before it runs it, every time.
    public static func open(inGhostty script: String) -> [String] {
        [
            "tell application id \"\(ghostty)\"", "set c to new surface configuration",
            "set command of c to \(quoted(shellQuoted(script)))", "if (count windows) > 0 then",
            "new tab in front window with configuration c", "else", "new window with configuration c", "end if",
            "activate", "end tell", "return \"yes\"",
        ]
    }

    /// One AppleScript string, whatever is in it.
    public static func quoted(_ text: String) -> String {
        "\"\(text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\""
    }
}
