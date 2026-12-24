import AppKit
import PRtyCore
import Testing

@testable import prty

/// Where the app keeps its files in these tests, instead of your own list. Nothing may use `Saved` or `Terminal` before it.
let home: URL = {
    let folder = FileManager.default.temporaryDirectory.appending(path: "prty-tests-\(UUID().uuidString)")
    setenv("PRTY_HOME", folder.path, 1)
    Saved().write()
    atexit { try? FileManager.default.removeItem(at: home) }
    return folder
}()

/// Settings that are gone after the test. Those of a suite name would stay in your Library.
final class FakeSettings: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey name: String) -> Any? { values[name] }
    override func string(forKey name: String) -> String? { values[name] as? String }
    override func data(forKey name: String) -> Data? { values[name] as? Data }
    override func integer(forKey name: String) -> Int { values[name] as? Int ?? 0 }
    override func bool(forKey name: String) -> Bool { values[name] as? Bool ?? false }
    override func set(_ value: Any?, forKey name: String) { values[name] = value }
    override func set(_ value: Int, forKey name: String) { values[name] = value }
    override func set(_ value: Bool, forKey name: String) { values[name] = value }
}

/// Every test makes its models here. They never beep.
/// A model sets the text size of every view, and another test may be measuring one just now. So the size stays.
@MainActor func newModel(saved: Saved, defaults: UserDefaults, github: GitHub) -> AppModel {
    let size = Scale.shared.size
    defer { Scale.shared.size = size }
    let model = AppModel(saved: saved, defaults: defaults, github: github)
    model.beep = {}
    return model
}

func temporaryFolder() throws -> URL {
    let folder = home.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// GitHub without the network. It answers what a test told it to, finds nothing in a search, and has no other page.
final class FakeGitHub: @unchecked Sendable {
    struct Answer {
        var status = 200
        var headers: [String: String] = [:]
        var body = ""
    }

    private let lock = NSLock()
    private let id = UUID().uuidString
    private var answers: [(part: String, answer: Answer)] = []
    private var seen: [URLRequest] = []
    private var asked = 0
    private var isSignedOut = false

    init(login: String = "me") {
        // What every request of this one is recognized by is its token.
        lock.withLock { FakeProtocol.all.withLock { $0[id] = self } }
        answer("/user", #"{"login":"\#(login)"}"#)
    }

    /// The answer to every address that has `part` in it. The last one that fits counts.
    func answer(_ part: String, _ body: String = "", status: Int = 200, headers: [String: String] = [:]) {
        lock.withLock { answers.append((part, Answer(status: status, headers: headers, body: body))) }
    }

    /// What a search with `part` in it finds.
    func find(_ part: String, _ items: [String], isPartial: Bool = false) {
        answer(
            part,
            #"{"total_count":\#(items.count),"incomplete_results":\#(isPartial),"items":[\#(items.joined(separator: ","))]}"#
        )
    }

    func signOut() { lock.withLock { isSignedOut = true } }

    var requests: [URLRequest] { lock.withLock { seen } }
    /// How often the GitHub CLI was asked for the token.
    var logins: Int { lock.withLock { asked } }
    func count(_ part: String) -> Int { requests.filter { FakeGitHub.address($0).contains(part) }.count }

    var github: GitHub {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeProtocol.self]
        return GitHub(config) { [self] in
            try lock.withLock {
                if isSignedOut { throw Trouble.signedOut }
                asked += 1
                return "\(id) \(asked)"
            }
        }
    }

    fileprivate func answer(to request: URLRequest) -> Answer {
        lock.withLock {
            seen.append(request)
            let address = FakeGitHub.address(request)
            if let found = answers.last(where: { address.contains($0.part) }) { return found.answer }
            if address.contains("/search/") {
                return Answer(body: #"{"total_count":0,"incomplete_results":false,"items":[]}"#)
            }
            return Answer(status: 404)
        }
    }

    private static func address(_ request: URLRequest) -> String {
        request.url?.absoluteString.removingPercentEncoding ?? ""
    }
}

private final class FakeProtocol: URLProtocol {
    static let all = Mutex<[String: FakeGitHub]>([:])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let words = request.value(forHTTPHeaderField: "Authorization")?.split(separator: " ") ?? []
        guard words.count == 3, let fake = FakeProtocol.all.withLock({ $0[String(words[1])] }) else {
            Issue.record("A request without the token: \(request)")
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let answer = fake.answer(to: request)
        let response = HTTPURLResponse(
            url: request.url!, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// `Synchronization.Mutex` needs macOS 15.
final class Mutex<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func withLock<Result>(_ use: (inout Value) throws -> Result) rethrows -> Result {
        try lock.withLock { try use(&value) }
    }
}

/// A PR of acme/web as GitHub's search lists it.
func item(_ number: Int, by author: String = "dana", updated: String = "2026-12-02T10:00:00Z") -> String {
    #"{"number":\#(number),"title":"PR \#(number)","user":{"login":"\#(author)"},"html_url":"https://github.com/acme/web/pull/\#(number)","repository_url":"https://api.github.com/repos/acme/web","created_at":"2026-12-01T10:00:00Z","updated_at":"\#(updated)","body":null,"pull_request":{"url":"x"}}"#
}

func key(_ number: Int, _ repo: String = "acme/web") -> Key { Key(repo, number) }

/// Review requests for these PRs, and nothing else.
func requests(_ keys: Key...) -> Snapshot {
    var snapshot = Snapshot(requested: Set(keys))
    for key in keys {
        // Each an hour older than the one before, so the order is always the same.
        let at = Date(timeIntervalSince1970: 1_800_000_000 - Double(key.number) * 3600)
        snapshot.subjects[key] = Subject(
            key: key, title: "PR \(key.number)", author: Person("dana"),
            url: URL(string: "https://github.com/\(key.repo)/pull/\(key.number)")!, createdAt: at, updatedAt: at)
    }
    return snapshot
}
