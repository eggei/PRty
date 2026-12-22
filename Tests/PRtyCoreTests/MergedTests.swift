import Foundation
import Testing

@testable import PRtyCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func hours(_ ago: Double) -> Date { start.addingTimeInterval(-ago * 3600) }

@Suite struct MergedPulls {
    private func snapshot(_ ago: [Int: Double]) -> Snapshot {
        var snapshot = Snapshot()
        for (number, ago) in ago {
            let key = Key("acme/web", number)
            snapshot.merged.insert(key)
            snapshot.subjects[key] = Subject(
                key: key, title: "PR \(number)", author: Person("me"),
                url: URL(string: "https://github.com/acme/web/pull/\(number)")!, createdAt: hours(500),
                updatedAt: hours(ago), mergedAt: hours(ago))
        }
        return snapshot
    }

    private func board(_ snapshot: Snapshot, _ choice: MergedFor = .standard) -> Board {
        var memory = Memory()
        memory.take(Snapshot(), now: hours(600))
        memory.take(snapshot, now: start)
        return Board(snapshot, memory: memory, me: "me", mergedSince: choice.since(start))
    }

    @Test func theLatestIsOnTopAndOldOnesAreGone() {
        let all = snapshot([1: 47, 2: 1, 3: 49, 4: 150])
        #expect(board(all).merged.map(\.id.number) == [2, 1])
        #expect(board(all, .day).merged.map(\.id.number) == [2])
        #expect(board(all, .week).merged.map(\.id.number) == [2, 1, 3, 4])
        #expect(board(all, .never).merged.isEmpty)
    }

    @Test func theyAreOnlyInMerged() {
        let board = board(snapshot([1: 1]))
        #expect(
            board.count == 0 && board.waiting.isEmpty && board.news.isEmpty && board.mine.isEmpty
                && board.reviewed.isEmpty)
        #expect(board.repositories(.mine).isEmpty)
        #expect(board.done(.mine).map(\.id.number) == [1] && board.done(.reviews).isEmpty)
        #expect(board.row(Key("acme/web", 1))?.isNew == false)
        #expect(board.tabsWithNew.isEmpty)
    }

    /// One search can still list it as open when another knows it is merged.
    @Test func aMergedPullIsNoLongerOpen() {
        var both = snapshot([1: 0])
        let key = Key("acme/web", 1)
        both.mine.insert(key)
        both.details[key] = Details(readFor: start)
        both.states[key] = PullState(head: "a", checks: .failed)
        both.forgetRest()
        #expect(both.mine.isEmpty && both.subjects[key] != nil && both.details.isEmpty)
        #expect(both.needDetails(since: hours(600)).isEmpty, "a merged PR costs no more requests")
        #expect(board(both).merged.map(\.id) == [key])
    }

    @Test func itsChatStays() {
        var memory = Memory()
        let key = Key("acme/web", 1)
        let all = snapshot([1: 1])
        memory.take(all, now: hours(1))
        memory.chats[key] = Chat(startedAt: hours(1), session: UUID(), folder: "/x")
        memory.take(all, now: start)
        #expect(memory.chats[key] != nil)
    }

    @Test func anOlderSavedListOpens() throws {
        var all = try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot([1: 1]))) as! [String: Any]
        #expect(all.removeValue(forKey: "merged") != nil)
        #expect(
            try JSONDecoder().decode(Snapshot.self, from: JSONSerialization.data(withJSONObject: all)).merged.isEmpty)
        #expect(
            try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot([1: 1]))).subjects[
                Key("acme/web", 1)]?.mergedAt == hours(1))
    }

    @Test func theSearchCoversTheLongestChoice() {
        #expect(
            MergedFor.search(now: Date(timeIntervalSince1970: 1_800_000_000))
                == "is:pr is:merged author:@me merged:>=2027-01-08")
        #expect(MergedFor.allCases.max { $0.rawValue < $1.rawValue } == .week)
        #expect(MergedFor.allCases.map(\.name) == ["Never", "24 hours", "48 hours", "3 days", "1 week"])
    }
}

@Suite struct FeedbackPages {
    private func items(_ text: String) -> [String: String]? {
        Feedback.url(text, version: "1.2", system: "15.1.0").flatMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems
        }
        .map { Dictionary(uniqueKeysWithValues: $0.map { ($0.name, $0.value ?? "") }) }
    }

    @Test func theFirstLineIsTheTitle() {
        #expect(
            items("  The list is empty\nafter a restart \n") == [
                "title": "The list is empty", "body": "The list is empty\nafter a restart\n\nPRty 1.2, macOS 15.1.0",
            ])
    }

    @Test func aLongTitleEndsAfterAWord() {
        let title = Feedback.title(String(repeating: "word ", count: 40))
        #expect(title.hasSuffix("word…") && title.count <= 72)
        #expect(Feedback.title(String(repeating: "x", count: 100)).count == 72)
    }

    /// Whatever you write stays text: it cannot add a label or lead to another page.
    @Test func theTextCannotChangeTheAddress() throws {
        let text = "a&labels=bug#x?y=%20+é 👋 \"q\""
        #expect(items(text) == ["title": text, "body": text + "\n\nPRty 1.2, macOS 15.1.0"])
        let url = try #require(Feedback.url(text, version: "1", system: "15"))
        #expect(
            url.scheme == "https" && url.host == "github.com" && url.path == "/eggei/PRty/issues/new"
                && url.fragment == nil)
    }

    @Test func nothingOrTooMuchHasNoPage() {
        #expect(items(" \n ") == nil)
        #expect(items(String(repeating: "a", count: 8000)) == nil)
        #expect(items(String(repeating: "a", count: 6000)) != nil)
    }
}
