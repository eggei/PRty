import Foundation
import Testing

@testable import PRtyCore

/// Rule 8 in SECURITY.md: only pages on github.com open.
@Suite struct OnlyGitHubPages {
    @Test(arguments: [
        "https://github.com/acme/web/pull/2", "https://github.com/acme/web/pull/2#issuecomment-1",
        "https://github.com/acme/web/stack/12",
        "https://github.com/acme/web/issues/new?title=Hi&body=There", "https://github.com:443/acme/web/pull/2",
        // Foundation keeps the case of the host, on macOS and on Linux. Browsers do not, so it is the same page.
        "https://GitHub.com/acme/web/pull/2", "HTTPS://github.com/acme/web/pull/2",
    ])
    func pages(_ address: String) throws { #expect(isGitHubPage(try #require(URL(string: address)))) }

    @Test(arguments: [
        "http://github.com/acme/web/pull/2", "javascript:alert(1)", "file:///Applications/Calculator.app",
        "data:text/html,hi",
        "ssh://git@github.com/acme/web", "github.com/acme/web", "//github.com/acme/web",
        "https://github.com.evil.example/acme/web", "https://evilgithub.com/acme/web", "https://github.com./acme/web",
        "https://github%2Ecom/acme/web",
        // The API answers with JSON for programs, not with a page.
        "https://api.github.com/repos/acme/web/pulls/2",
        // GitHub's answers about PRs never link to gists, and anyone can put a page there.
        "https://gist.github.com/octocat/1",
        // A name or password before the host: the first goes to evil.example, the second hides the real address.
        "https://github.com@evil.example/acme/web", "https://evil.example@github.com/acme/web",
        "https://octocat:secret@github.com/acme/web",
        "https://@github.com/acme/web", "https://github.com:8443/acme/web", "https://github.com:80/acme/web",
    ])
    func noOtherLinks(_ address: String) throws { #expect(!isGitHubPage(try #require(URL(string: address)))) }

    @Test func theLinksPRtyMakesOpen() throws {
        #expect(isGitHubPage(try #require(Key("acme/web", 2).stackURL(12))))
        #expect(isGitHubPage(gitHubCLIInstall))
        #expect(isGitHubPage(try #require(Feedback.url("It's broken & <odd>", version: "0.1.0", system: "14.0.0"))))
    }
}
