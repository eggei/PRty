import Foundation
import PRtyCore
import Testing

@testable import prty

private let review = "user-review-requested:@me"
private let reviewed = "reviewed-by:@me"
private let author = "is:open is:pr author:@me"

private let mention = "mentions:@me"
private let stacks = "/pulls?state=open"

@Suite struct Checks {
    private let fake = FakeGitHub()
    /// The time for the checker. It only moves when a test says so.
    private let clock = Mutex(Date.now)
    private func wait(_ seconds: TimeInterval) { clock.withLock { $0 += seconds } }

    private func checker(_ snapshot: Snapshot = Snapshot(), login: String? = "me") -> Checker {
        Checker(login: login, snapshot: snapshot, github: fake.github) { [clock] in clock.withLock { $0 } }
    }

    /// How often the PR itself was read, without its comments and reviews.
    private func reads(_ number: Int) -> Int {
        fake.requests.filter { $0.url?.path == "/repos/acme/web/pulls/\(number)" }.count
    }

    /// A PR of yours, with everything GitHub says about it.
    private func addMine(_ number: Int, merge: String = "clean", suite: String = "success") {
        fake.find(author, [item(number, by: "me")])
        fake.answer("/issues/\(number)/comments", "[]")
        fake.answer("/pulls/\(number)/comments", "[]")
        fake.answer("/pulls/\(number)/reviews", "[]")
        fake.answer(
            "/check-suites",
            #"{"check_suites":[{"status":"completed","conclusion":"\#(suite)","latest_check_runs_count":1}]}"#)
        fake.answer("/status?", #"{"statuses":[]}"#)
        setMerge(number, merge)
    }

    private func setMerge(
        _ number: Int, _ state: String, head: String = "abc", base: String = "main", isOpen: Bool = true
    ) {
        fake.answer(
            "/repos/acme/web/pulls/\(number)",
            #"{"state":"\#(isOpen ? "open" : "closed")","head":{"ref":"x","sha":"\#(head)"},"base":{"ref":"\#(base)","sha":"def"},"mergeable_state":"\#(state)"}"#,
            headers: ["ETag": "\(number) \(state) \(head) \(base) \(isOpen)"])
        // More about the PR than its own page, so these still count.
        for part in ["comments", "reviews"] { fake.answer("/pulls/\(number)/\(part)", "[]") }
    }

    /// Rules 2 and 3 in SECURITY.md, for a whole check.
    @Test func onlyReadsAndOnlyFromTheAPI() async throws {
        fake.find(review, [item(1)])
        addMine(2)
        _ = try await checker().check(floor: .distantPast, merged: true)
        #expect(fake.requests.count > 10)
        #expect(
            fake.requests.allSatisfy {
                $0.httpMethod == "GET" && $0.url?.scheme == "https" && $0.url?.host == "api.github.com"
            })
    }

    @Test func findsWhatWaitsAndWhereYourOwnStand() async throws {
        fake.find(review, [item(1)])
        addMine(2, merge: "dirty", suite: "failure")
        let result = try await checker().check(floor: .distantPast, merged: true)
        #expect(result.login == "me")
        #expect(result.snapshot.requested == [key(1)])
        #expect(result.snapshot.mine == [key(2)])
        #expect(result.snapshot.states[key(2)]?.merge == .conflicts)
        #expect(result.snapshot.states[key(2)]?.checks == .failed)
    }

    /// An organization can refuse the CLI's login on its PRs, while the search still lists them.
    @Test func aPRItMayNotReadIsStillListed() async throws {
        fake.find(reviewed, [item(1)])
        fake.answer("/repos/", status: 403)
        let result = try await checker().check(floor: .distantPast, merged: true)
        #expect(result.snapshot.reviewed == [key(1)])
    }

    @Test func aSearchThatRanOutOfTimeTakesNothingAway() async throws {
        fake.find(review, [item(1), item(2)])
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        fake.find(review, [item(1)], isPartial: true)
        #expect(try await checker.check(floor: .distantPast, merged: true).snapshot.requested == [key(1), key(2)])
        fake.find(review, [item(1)])
        #expect(try await checker.check(floor: .distantPast, merged: true).snapshot.requested == [key(1)])
    }

    @Test func theListGoesOnWithoutTheMergedOnes() async throws {
        fake.find(review, [item(1)])
        fake.answer("is:merged", status: 422)
        #expect(try await checker().check(floor: .distantPast, merged: true).snapshot.requested == [key(1)])
    }

    @Test func mergedPRsAreNotLookedForWhenOff() async throws {
        _ = try await checker().check(floor: .distantPast, merged: false)
        #expect(fake.count("is:merged") == 0)
    }

    /// The list of one account must never show under another.
    @Test func anotherAccountStartsWithNothing() async throws {
        var old = requests(key(9))
        old.merged = [key(9)]
        // Searches that keep what they had before would bring it back.
        fake.find("/search/", [], isPartial: true)
        #expect(
            try await checker(old, login: "me").check(floor: .distantPast, merged: true).snapshot.requested == [key(9)])
        #expect(try await checker(old, login: "sam").check(floor: .distantPast, merged: true).snapshot.keys.isEmpty)
    }

    /// GitHub forgets whether a PR conflicts after every merge into its base, and works it out again.
    @Test func conflictsStayWhileGitHubThinks() async throws {
        addMine(2, merge: "dirty")
        let first = try await checker().check(floor: .distantPast, merged: true)
        setMerge(2, "unknown")
        // Started again, so the PR is asked about at once.
        let second = try await checker(first.snapshot).check(floor: .distantPast, merged: true)
        #expect(second.snapshot.states[key(2)]?.merge == .conflicts)
    }

    /// A check runs every 30 seconds, so a quiet PR may not cost requests each time.
    @Test func aQuietPRIsNotReadAgain() async throws {
        fake.find(reviewed, [item(1)])
        for part in ["/issues/1/comments", "/pulls/1/comments", "/pulls/1/reviews"] { fake.answer(part, "[]") }
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        _ = try await checker.check(floor: .distantPast, merged: true)
        #expect(fake.count("/issues/1/comments") == 1)
        fake.find(reviewed, [item(1, updated: "2026-12-03T10:00:00Z")])
        _ = try await checker.check(floor: .distantPast, merged: true)
        #expect(fake.count("/issues/1/comments") == 2)
    }

    // MARK: Closed PRs

    /// GitHub goes on saying that a merged PR of a stack conflicts, and the searches list it for a while longer.
    @Test func aClosedPRIsNowhereOnTheList() async throws {
        addMine(2)
        fake.find(mention, [item(2, by: "me")])
        fake.answer(
            "/issues/2/comments",
            #"[{"id":1,"user":{"login":"dana"},"body":"@me look","html_url":"https://github.com/acme/web/pull/2#c1","created_at":"2026-12-02T10:00:00Z"}]"#
        )
        let checker = checker()
        var memory = Memory()
        memory.take(Snapshot(), now: .distantPast)
        func board() async throws -> Board {
            let result = try await checker.check(floor: .distantPast, merged: true)
            memory.take(result.snapshot, now: .now)
            return Board(result.snapshot, memory: memory, me: "me")
        }
        #expect(try await board().rows.map(\.id) == [key(2)])

        setMerge(2, "dirty", isOpen: false)
        wait(Pace.states + 1)
        #expect(try await board().rows.isEmpty)
        #expect(memory.problems.isEmpty)
        let asked = reads(2)
        for _ in 0..<2 {
            wait(30)
            #expect(try await board().rows.isEmpty, "the search still lists it")
        }
        #expect(reads(2) == asked, "and it costs no more requests")
    }

    /// The first look at it can be after the merge.
    @Test func aPRThatWasClosedBeforeIsNeverListed() async throws {
        addMine(2)
        setMerge(2, "dirty", isOpen: false)
        let snapshot = try await checker().check(floor: .distantPast, merged: true).snapshot
        #expect(snapshot.open.isEmpty && snapshot.states.isEmpty)
    }

    @Test func aMergedPRIsStillUnderMerged() async throws {
        addMine(2)
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        setMerge(2, "dirty", isOpen: false)
        fake.find(mention, [item(2, by: "me")])
        fake.find("is:merged", [item(2, by: "me")])
        let snapshot = try await checker.check(floor: .distantPast, merged: true).snapshot
        #expect(snapshot.merged == [key(2)] && snapshot.open.isEmpty)
        #expect(snapshot.subjects[key(2)] != nil)
    }

    @Test func aPRThatWasOpenedAgainComesBack() async throws {
        addMine(2)
        setMerge(2, "clean", isOpen: false)
        let checker = checker()
        #expect(try await checker.check(floor: .distantPast, merged: true).snapshot.mine.isEmpty)
        setMerge(2, "clean")
        fake.find(author, [item(2, by: "me", updated: "2026-12-03T10:00:00Z")])
        #expect(try await checker.check(floor: .distantPast, merged: true).snapshot.mine == [key(2)])
    }

    // MARK: A refresh you ask for

    @Test func aRefreshYouAskForReadsEverythingAgain() async throws {
        addMine(2)
        fake.answer(stacks, "[]")
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        _ = try await checker.check(floor: .distantPast, merged: true)
        #expect(reads(2) == 1 && fake.count(stacks) == 1, "by itself it keeps its pace")
        _ = try await checker.check(floor: .distantPast, merged: true, all: true)
        #expect(reads(2) == 2 && fake.count(stacks) == 2)
        let last = fake.requests.last { $0.url?.path == "/repos/acme/web/pulls/2" }
        #expect(last?.value(forHTTPHeaderField: "If-None-Match") != nil, "an answer that is the same costs nothing")
    }

    @Test func itStaysGentleWhileFewRequestsAreLeft() async throws {
        addMine(2)
        fake.answer(
            stacks, "[]", headers: ["X-RateLimit-Remaining": "10", "X-RateLimit-Limit": "5000"])
        let checker = checker()
        #expect(try await checker.check(floor: .distantPast, merged: true).isLow)
        _ = try await checker.check(floor: .distantPast, merged: true, all: true)
        #expect(reads(2) == 1 && fake.count(stacks) == 1)
    }

    // MARK: Conflicts

    /// What GitHub said about another commit or base says nothing about this one.
    @Test(arguments: [("new", "main"), ("abc", "develop")])
    func aNewCommitOrBaseStartsOver(head: String, base: String) async throws {
        addMine(2, merge: "dirty")
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        setMerge(2, "unknown", head: head, base: base)
        let next = try await checker.check(floor: .distantPast, merged: true, all: true)
        #expect(next.snapshot.states[key(2)]?.merge == .unknown)
    }

    /// In the middle of a stack merge GitHub can report a conflict for a moment.
    @Test func aNewConflictCountsWhenItLasts() async throws {
        addMine(2)
        let checker = checker()
        func merge(all: Bool = false) async throws -> PullState.Merge? {
            try await checker.check(floor: .distantPast, merged: true, all: all).snapshot.states[key(2)]?.merge
        }
        #expect(try await merge() == .ready)

        setMerge(2, "dirty")
        #expect(try await merge(all: true) == .unknown)
        setMerge(2, "clean")
        wait(30)
        #expect(try await merge() == .ready, "it was only for a moment")

        setMerge(2, "dirty")
        #expect(try await merge(all: true) == .unknown, "an earlier one that went away does not count")
        wait(5)
        #expect(try await merge(all: true) == .unknown, "too soon to be sure")
        wait(30)
        #expect(try await merge() == .conflicts, "asked again at the next check")
        setMerge(2, "unknown")
        wait(Pace.states + 1)
        #expect(try await merge() == .conflicts)
        setMerge(2, "dirty")
        wait(30)
        #expect(try await merge() == .conflicts)
    }

    @Test func aConflictOnAnotherCommitIsNoSecondReading() async throws {
        addMine(2)
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        for head in ["one", "two"] {
            setMerge(2, "dirty", head: head)
            wait(Pace.states + 1)
            let found = try await checker.check(floor: .distantPast, merged: true)
            #expect(found.snapshot.states[key(2)]?.merge == .unknown)
        }
    }

    /// What is wrong at the first look is no news. A conflict that counts only later would be.
    @Test func aConflictAtTheFirstLookIsNoNews() async throws {
        addMine(2, merge: "dirty")
        let checker = checker()
        var memory = Memory()
        for _ in 0..<2 {
            let result = try await checker.check(floor: .distantPast, merged: true)
            memory.take(result.snapshot, now: .now)
            let board = Board(result.snapshot, memory: memory, me: "me")
            #expect(result.snapshot.states[key(2)]?.merge == .conflicts)
            #expect(board.news.isEmpty)
            wait(Pace.states + 1)
        }
    }

    // MARK: Stacks

    @Test func stacksAreReadAgainWhenOneOfYoursLeaves() async throws {
        addMine(2)
        addMine(3)
        fake.find(author, [item(2, by: "me"), item(3, by: "me")])
        fake.answer(stacks, "[]")
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        fake.find(author, [item(3, by: "me")])
        for _ in 0..<2 { _ = try await checker.check(floor: .distantPast, merged: true) }
        #expect(fake.count(stacks) == 2, "the search no longer lists it")
    }

    @Test func stacksAreReadAgainWhenOneOfYoursIsClosed() async throws {
        addMine(2)
        addMine(3)
        fake.find(author, [item(2, by: "me"), item(3, by: "me")])
        fake.answer(stacks, "[]")
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        setMerge(2, "dirty", isOpen: false)
        wait(Pace.states + 1)
        for _ in 0..<2 { _ = try await checker.check(floor: .distantPast, merged: true) }
        #expect(fake.count(stacks) == 2)
    }

    @Test func stacksAreReadAgainWhenABaseChanges() async throws {
        addMine(2)
        fake.answer(stacks, "[]")
        let checker = checker()
        _ = try await checker.check(floor: .distantPast, merged: true)
        setMerge(2, "clean", base: "develop")
        wait(Pace.states + 1)
        for _ in 0..<2 { _ = try await checker.check(floor: .distantPast, merged: true) }
        #expect(fake.count(stacks) == 2)
    }
}
