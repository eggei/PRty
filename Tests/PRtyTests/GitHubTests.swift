import Foundation
import PRtyCore
import Testing

@testable import prty

private let numbers: @Sendable (Data) throws -> [Int] = { try JSONDecoder().decode([Int].self, from: $0) }

@Suite struct AskingGitHub {
    private let fake = FakeGitHub()

    @Test func readsEveryPage() async throws {
        fake.answer(
            "/list", "[1]",
            headers: [
                "Link":
                    #"<https://api.github.com/more?page=2>; rel="next", <https://api.github.com/more?page=9>; rel="last""#
            ])
        fake.answer("/more?page=2", "[2]", headers: ["Link": #"<https://api.github.com/list>; rel="prev""#])
        #expect(try await fake.github.list("/list", parse: numbers) == [1, 2])
    }

    @Test func stopsAtTheLastPageAsked() async throws {
        fake.answer("/list", "[1]", headers: ["Link": #"<https://api.github.com/list>; rel="next""#])
        #expect(try await fake.github.list("/list", pages: 3, parse: numbers) == [1, 1, 1])
    }

    /// Rule 2 in SECURITY.md. The address comes from an answer, so it could name any server.
    @Test func neverFollowsAPageToAnotherServer() async {
        fake.answer("/list", "[1]", headers: ["Link": #"<https://evil.com/list?page=2>; rel="next""#])
        await #expect(throws: Trouble.failed("Bad address.")) { try await fake.github.list("/list", parse: numbers) }
        #expect(fake.requests.map { $0.url?.host } == ["api.github.com"])
    }

    /// Such an answer is free, and has no list in it.
    @Test func keepsAListThatHasNotChanged() async throws {
        let github = fake.github
        fake.answer("/list", "[1,2]", headers: ["ETag": "\"a\""])
        _ = try await github.list("/list", parse: numbers)
        fake.answer("/list", status: 304)
        #expect(try await github.list("/list", parse: numbers) == [1, 2])
        #expect(fake.requests.map { $0.value(forHTTPHeaderField: "If-None-Match") } == [nil, "\"a\""])
    }

    @Test func aNewLoginInTheCLIIsPickedUp() async throws {
        let github = fake.github
        _ = try await github.one("/user", parse: GitHubJSON.login)
        fake.answer("/user", status: 401)
        await #expect(throws: Trouble.signedOut) { try await github.one("/user", parse: GitHubJSON.login) }
        #expect(fake.logins == 2, "the CLI is asked once more before you are told that you are signed out")
        // You signed in again. Nothing has to be restarted.
        fake.answer("/user", #"{"login":"me"}"#)
        #expect(try await github.one("/user", parse: GitHubJSON.login) == "me")
        #expect(fake.logins == 3)
    }

    @Test(arguments: [
        (500, Trouble.offline), (503, .offline), (404, .failed("GitHub answered 404.")),
        (403, .failed("GitHub answered 403.")),
    ])
    func saysWhatWentWrong(_ status: Int, _ trouble: Trouble) async {
        fake.answer("/list", status: status)
        await #expect(throws: trouble) { try await fake.github.list("/list", parse: numbers) }
    }

    @Test func anAnswerItCannotReadIsNoCrash() async {
        fake.answer("/list", "<html>")
        await #expect(throws: Trouble.failed("GitHub sent something unexpected.")) {
            try await fake.github.list("/list", parse: numbers)
        }
    }

    /// The search has a small limit of its own, which says nothing about the hour's.
    @Test func onlyTheHoursLimitCanBeLow() async throws {
        let github = fake.github
        fake.answer("/list", "[]", headers: ["x-ratelimit-limit": "5000", "x-ratelimit-remaining": "100"])
        _ = try await github.list("/list", parse: numbers)
        #expect(await github.isLow)
        fake.answer("/list", "[]", headers: ["x-ratelimit-limit": "30", "x-ratelimit-remaining": "29"])
        _ = try await github.list("/list", parse: numbers)
        #expect(await github.isLow)
    }
}

@Suite struct Programs {
    @Test func giveWhatTheyPrint() async { #expect(await CLI.run("/bin/echo", ["a b"]) == "a b") }

    @Test func thatFailGiveNothing() async {
        #expect(await CLI.run("/bin/sh", ["-c", "echo half; exit 1"]) == nil)
        #expect(await CLI.run("/no/such/program", []) == nil)
    }

    @Test func thatHangAreEnded() async {
        let start = Date.now
        #expect(await CLI.run("/bin/sleep", ["60"], seconds: 0.2) == nil)
        #expect(Date.now.timeIntervalSince(start) < 30)
    }
}
