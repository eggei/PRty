import Foundation

/// The command from Settings that starts a chat, such as `claude {prompt}`. Empty is a plain shell.
public struct ChatCommand: Sendable, Equatable {
    public let text: String

    public init(_ text: String) { self.text = text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// `{prompt}` is the first message, `{url}` the link of the PR, or the links of several.
    public static let placeholders = ["{prompt}": "PRTY_PROMPT", "{url}": "PRTY_URL"]

    /// Why the command can't be used. A placeholder becomes a variable for your shell, so it has to be a word of its own.
    public var problem: String? {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let names = ChatCommand.placeholders.keys
        let isMixed = words.contains { word in names.contains { word.contains($0) } && !names.contains(word) }
        return isMixed ? "Put a space before and after {prompt} and {url}, and no quotes." : nil
    }

    /// What your shell runs: the command, with a quoted variable for each placeholder. Without one, the first
    /// message goes at the end. Nil for a plain shell, or a command that can't be used.
    public var line: String? {
        guard !text.isEmpty, problem == nil else { return nil }
        let names = ChatCommand.placeholders
        guard names.keys.contains(where: text.contains) else { return "\(text) \"$PRTY_PROMPT\"" }
        return names.reduce(text) { $0.replacingOccurrences(of: $1.key, with: "\"$\($1.value)\"") }
    }
}

/// The first message of a chat, from Settings. A chat CLI only takes it in: a bare link would start a review right away.
public enum FirstMessage {
    public static let standard = "Context only. Reply \"OK\" and wait for my instructions.\n\n{url}"
}

/// What `{prompt}` is: the first message, with the link of the PR, or the links of several, one per line, where it
/// says `{url}`, or at the end. Then the number of the stack, if GitHub has one. Empty is the standard message.
public func chatPrompt(_ message: String, urls: [URL], stack: Int? = nil) -> String {
    let message = message.trimmingCharacters(in: .whitespacesAndNewlines)
    let template = message.isEmpty ? FirstMessage.standard : message
    let links = urls.map(\.absoluteString).joined(separator: "\n")
    let text =
        template.contains("{url}")
        ? template.replacingOccurrences(of: "{url}", with: links) : template + "\n\n" + links
    return [text, stack.map { "It is part of the stack #\($0)." }].compactMap { $0 }.joined(separator: "\n\n")
}

/// The script a terminal runs, in `folder`. `note` holds its process and terminal device while the window is open.
/// `title` names the window, if the terminal lets it.
///
/// The prompt and the links are only ever in variables. This script quotes them itself, and your shell gets the
/// command from Settings with `"$PRTY_PROMPT"` and `"$PRTY_URL"` in it, so no text from GitHub is part of a command.
public func chatScript(
    _ command: ChatCommand, prompt: String, urls: [URL], in folder: String, shell: String, note: String,
    title: String? = nil
) -> String {
    let links = urls.map(\.absoluteString).joined(separator: " ")
    // Empty, it is a plain shell in the checkout, with the links above it. Leaving that shell is no error.
    let run =
        command.line.map { "\(shellQuoted(shell)) -lic \(shellQuoted($0))" }
        ?? "printf '%s\\n\\n' \"$PRTY_URL\"; \(shellQuoted(shell)) -li || :"
    return """
        #!/bin/sh
        # Written by PRty for one chat, and again for the next one.
        printf '%s %s\\n' "$$" "$(tty)" > \(shellQuoted(note))\(title.map { "\nprintf '\\033]0;%s\\007' \(shellQuoted($0))" } ?? "")
        trap 'rm -f \(shellQuoted(note).replacingOccurrences(of: "'", with: "'\\''"))' EXIT
        trap : INT
        PRTY_PROMPT=\(shellQuoted(prompt))
        PRTY_URL=\(shellQuoted(links))
        export PRTY_PROMPT PRTY_URL
        cd \(shellQuoted(folder)) && { \(run); } || {
          printf '\\nThe chat ended with error %s. Press Return to close.' "$?"
          read -r _
        }

        """
}

/// One word for a shell, whatever is in it.
public func shellQuoted(_ text: String) -> String {
    let plain = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/._-+:@%")
    if !text.isEmpty, text.allSatisfy(plain.contains) { return text }
    return "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// Your own command for opening a terminal, with the script where `{chat}` is, or at the end.
public func terminalCommand(_ own: String, script: String) -> String {
    let own = own.trimmingCharacters(in: .whitespacesAndNewlines)
    let script = shellQuoted(script)
    return own.contains("{chat}") ? own.replacingOccurrences(of: "{chat}", with: script) : "\(own) \(script)"
}

extension Snapshot {
    /// The number of the stack a PR is in, if GitHub has one for it.
    public func stack(of key: Key) -> Int? { pulls[key.repo]?.first { $0.number == key.number }?.stack }
}
