import Foundation
import PRtyCore
import Testing

@testable import prty

private let review = "user-review-requested:@me"
private let reviewed = "reviewed-by:@me"
private let author = "is:open is:pr author:@me"

@Suite struct Checks {
    private let fake = FakeGitHub()
    private func checker(_ snapshot: Snapshot = Snapshot(), login: String? = "me") -> Checker {
        Checker(login: login, snapshot: snapshot, github: fake.github)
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

    private func setMerge(_ number: Int, _ state: String) {
        fake.answer(
            "/repos/acme/web/pulls/\(number)",
            #"{"head":{"ref":"x","sha":"abc"},"base":{"ref":"main","sha":"def"},"mergeable_state":"\#(state)"}"#)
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
}
