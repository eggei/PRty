import Foundation
import Testing

@testable import PRtyCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func row(
    _ title: String = "Store invoices as PDF", by author: String = "lena", repo: String = "acme/web",
    because reason: Reason? = nil, isNew: Bool = false
) -> Row {
    let subject = Subject(
        key: Key(repo, 41), title: title, author: Person(author),
        url: URL(string: "https://github.com/acme/web/pull/41")!,
        createdAt: now, updatedAt: now)
    return Row(subject: subject, reason: reason, url: subject.url, isNew: isNew, at: now, signature: "")
}

/// VoiceOver says these lines, so each is a short sentence in plain words.
@Suite struct WhatIsSaid {
    @Test func aRowSaysWhatItIsAndWhatHappened() {
        #expect(
            row("Add an export button").spoken(on: .reviews, now: now)
                == "Add an export button. lena wants your review.")
        #expect(
            row(because: .commentFrom("priya", several: false), isNew: true).spoken(on: .mine, now: now)
                == "New. Store invoices as PDF. priya left a comment.")
        #expect(row("Why does it fail?").spoken(on: .reviews, now: now) == "Why does it fail? lena wants your review.")
    }

    /// The owner is only said where the name alone does not tell which one it is.
    @Test func aRepositoryIsNamedSoThatYouKnowWhichOne() {
        let all = ["acme/api", "acme/web", "Sam/Web"]
        #expect(all.map { Spoken.name($0, among: all) } == ["api", "web of acme", "Web of Sam"])
    }

    /// They say nothing to someone who listens, and take long to say.
    @Test func noNumbersOwnersOrSigns() {
        let reasons: [Reason?] = [
            nil, .reReview, .comment, .commentFrom("priya", several: true), .mention("priya", inComment: true),
            .approved("priya"), .changesRequested("priya"), .checksFailed, .conflicts("main"),
        ]
        for reason in reasons {
            for line in [
                row(because: reason).spoken(on: .mine, now: now), row(because: reason).spoken(on: .reviews, now: now),
                Spoken.arrived([row(because: reason)]) ?? "",
            ] {
                #expect(line.hasSuffix("."), "\(line)")
                #expect(!line.contains { "#/·@…⌘".contains($0) } && !line.contains("41"), "\(line)")
            }
        }
    }

    @Test func whatArrivesIsOneLine() {
        #expect(Spoken.arrived([]) == nil)
        #expect(Spoken.arrived([row(because: .comment)]) == "New comment in web.")
        #expect(Spoken.arrived([row()]) == "lena wants your review in web.")
        #expect(Spoken.arrived([row(), row(because: .comment)]) == "2 new.")
    }

    @Test func oneIsNotSeveral() {
        #expect(Age(of: now - 60, now: now).spoken == "1 minute")
        #expect(Age(of: now - 300, now: now).spoken == "5 minutes")
        #expect(Age(of: now - 5, now: now).spoken == "less than a minute")
        #expect(Age(of: now - 3600, now: now).spoken == "1 hour")
        #expect(Spoken.old(Age(of: now - 300, now: now)) == "This list is 5 minutes old.")
        #expect(Spoken.found(0) == "Nothing new.")
        #expect(Spoken.found(2) == "2 new.")
        #expect(Spoken.done(Nap.day.spoken(1)) == "Snoozed for 24 hours. To undo, press Command Z.")
    }

    @Test func keysHaveNames() {
        #expect(Spoken.keys(["⌃", "⇧", "⌘", "P"]) == "Control Shift Command P")
        #expect(Spoken.keys(["⌘ ⌫"]) == "Command Delete")
        #expect(Spoken.keys(["esc", "⌘ W"]) == "Escape Command W")
    }
}
