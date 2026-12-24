import Foundation

/// GitHub's page for a new issue, filled in with your feedback. PRty never sends it, as it only reads from GitHub: you do, on that page.
public enum Feedback {
    /// The page of PRty itself, which the logo opens.
    public static let home = URL(string: "https://github.com/eggei/PRty")!
    /// GitHub refuses an address of about 8,000 characters. This leaves some room.
    static let longest = 7000

    /// Nil when there is nothing to say, or too much for an address.
    public static func url(_ text: String, version: String, system: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let body = "\(text)\n\nPRty \(version), macOS \(system)"
        // Only letters and digits stay as they are, so nothing in the text can add to the address.
        func escaped(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: .urlUnreserved) ?? ""
        }
        let address = "\(home)/issues/new?title=\(escaped(title(text)))&body=\(escaped(body))"
        return address.utf8.count > longest ? nil : URL(string: address)
    }

    /// The first line, cut after a word if it is long.
    static func title(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        guard line.count > 72 else { return line }
        let start = line.prefix(71)
        return (start.lastIndex(of: " ").map { start[..<$0] } ?? start) + "…"
    }
}

extension CharacterSet {
    fileprivate static let urlUnreserved = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
}
