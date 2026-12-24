import Foundation

/// What VoiceOver says. Short sentences in plain words, for someone who only listens: no numbers of PRs,
/// no owner before a repository, no signs, and nothing technical.
public enum Spoken {
    /// "acme/web" is "web".
    public static func name(_ repository: String) -> String {
        repository.split(separator: "/").last.map(String.init) ?? repository
    }

    /// "web", or "web of acme" where another one of `all` is called web too, such as a fork and the one it came from.
    public static func name(_ repository: String, among all: [String]) -> String {
        let name = name(repository)
        guard all.count(where: { self.name($0).lowercased() == name.lowercased() }) > 1,
            let owner = repository.split(separator: "/").first
        else { return name }
        return "\(name) of \(owner)"
    }

    static func count(_ number: Int, _ one: String, _ many: String) -> String {
        "\(number) \(number == 1 ? one : many)"
    }

    // MARK: The list

    /// When the list opens, and when you go to the other tab.
    public static func waiting(_ board: Board, on tab: Tab) -> String {
        switch tab {
        case .reviews:
            board.waiting.isEmpty
                ? "Nothing waiting for you." : "\(count(board.waiting.count, "review", "reviews")) waiting for you."
        case .mine:
            board.news.isEmpty
                ? "Nothing new on yours." : "\(count(board.news.count, "of yours has", "of yours have")) news."
        }
    }

    public static func tab(_ tab: Tab) -> String { tab == .mine ? "Mine." : "Reviews." }

    /// "Checked 5 minutes ago."
    public static func checked(_ age: Age) -> String { "Checked \(age.spoken) ago." }
    /// "This list is 5 minutes old."
    public static func old(_ age: Age) -> String { "This list is \(age.spoken) old." }

    /// After a check you asked for.
    public static func found(_ fresh: Int) -> String { fresh == 0 ? "Nothing new." : "\(fresh) new." }

    /// Something new arrived while you do something else.
    public static func arrived(_ fresh: [Row]) -> String? {
        guard let row = fresh.first else { return nil }
        guard fresh.count == 1 else { return "\(fresh.count) new." }
        let place = "in \(name(row.id.repo))."
        return switch row.reason {
        case nil: "\(row.subject.author.login) wants your review \(place)"
        case .reReview: "\(row.subject.author.login) wants your review again \(place)"
        case .comment: "New comment \(place)"
        case .commentFrom(_, let several): "\(several ? "New comments" : "New comment") \(place)"
        case .mention(let who, _): "\(who) mentioned you \(place)"
        case .approved(let who): "\(who) approved yours \(place)"
        case .changesRequested(let who): "\(who) asked for changes \(place)"
        case .checksFailed: "Checks failed \(place)"
        case .conflicts: "Conflicts \(place)"
        }
    }

    // MARK: Actions

    public static func selected(_ number: Int) -> String { number == 0 ? "Nothing selected." : "\(number) selected." }

    /// After Snooze or Clear, with the way back.
    public static func done(_ text: String) -> String { "\(text). To undo, press Command Z." }

    public static func cleared(_ number: Int) -> String { number == 1 ? "News cleared" : "News cleared on \(number)" }

    /// "Control Shift Command P", for keys as they are shown: "⌃", "⌘ R", "esc".
    public static func keys(_ keys: [String]) -> String {
        let names = [
            "⌃": "Control", "⌥": "Option", "⇧": "Shift", "⌘": "Command", "↵": "Return", "⌫": "Delete", "⇥": "Tab",
            "↑": "Up Arrow", "↓": "Down Arrow", "←": "Left Arrow", "→": "Right Arrow", "esc": "Escape", ",": "Comma",
            ".": "Period", "?": "Question Mark", "-": "Minus", "=": "Equals", ";": "Semicolon", "/": "Slash",
        ]
        return keys.flatMap { $0.split(separator: " ") }.map { names[String($0)] ?? String($0) }.joined(separator: " ")
    }
}

extension Nap {
    /// "Snoozed for 24 hours", or "3 snoozed for 24 hours".
    public func spoken(_ count: Int) -> String { count == 1 ? "Snoozed for \(name)" : "\(count) snoozed for \(name)" }
}

extension Age {
    /// "less than a minute", "5 minutes", "1 hour", "3 days".
    public var spoken: String {
        switch seconds {
        case ..<60: "less than a minute"
        case ..<3600: Spoken.count(seconds / 60, "minute", "minutes")
        case ..<(48 * 3600): Spoken.count(seconds / 3600, "hour", "hours")
        default: Spoken.count(seconds / 86400, "day", "days")
        }
    }
}

extension Repository {
    /// "web, 4 pull requests. Folded. 1 new."
    public func spoken(isFolded: Bool) -> String {
        let count = Spoken.count(rows.count, "pull request", "pull requests")
        return "\(Spoken.name(id)), \(count)." + (isFolded ? " Folded." + (fresh > 0 ? " \(fresh) new." : "") : "")
    }
}

extension Row {
    /// "New. Store invoices as PDF. priya left a comment."
    public func spoken(on tab: Tab, now: Date) -> String {
        let title = subject.title.trimmingCharacters(in: .whitespacesAndNewlines)
        // A title that ends like a sentence needs no second full stop.
        let end = title.last.map { ".!?…".contains($0) } == true ? "" : "."
        return ([isNew ? "New." : nil, title + end] + happened(on: tab, now: now).map { Optional($0) }).compactMap {
            $0
        }
        .joined(separator: " ")
    }

    private func happened(on tab: Tab, now: Date) -> [String] {
        if let at = subject.mergedAt { return ["Merged \(Age(of: at, now: now).spoken) ago."] }
        if let snooze { return ["Snoozed. \(snooze.spoken(at: now)) left."] }
        if let verdict {
            return switch verdict {
            case .approved: ["You approved it."]
            case .changesRequested: ["You asked for changes."]
            case .dismissed: ["Your review no longer counts."]
            case .commented: ["You commented."]
            }
        }
        let news: String? =
            switch reason {
            case nil: tab == .mine ? nil : "\(subject.author.login) wants your review."
            case .reReview: "\(subject.author.login) wants your review again."
            case .comment: "New comment."
            case .commentFrom(let who, let several): "\(who) left \(several ? "comments" : "a comment")."
            case .mention(let who, _): "\(who) mentioned you."
            case .approved(let who): "\(who) approved it."
            case .changesRequested(let who): "\(who) asked for changes."
            case .checksFailed: "Checks failed."
            case .conflicts(let base): "Conflicts with \(base)."
            }
        return [news, tab == .mine ? status?.spoken : nil].compactMap { $0 }
    }
}

extension Standing {
    /// The same as in the list, without the number of a PR.
    var spoken: String { if case .readyAfter = self { "Ready, after the one below it." } else { text + "." } }
}

extension Snooze {
    /// "35 minutes", "23 hours", "3 days". As in the list, never less than is left.
    func spoken(at now: Date) -> String {
        let minutes = max(1, Int((until.timeIntervalSince(now) / 60).rounded(.up)))
        let hours = (minutes + 59) / 60
        return if minutes < 60 { Spoken.count(minutes, "minute", "minutes") } else if hours <= 24 {
            Spoken.count(hours, "hour", "hours")
        } else { Spoken.count((hours + 23) / 24, "day", "days") }
    }
}
