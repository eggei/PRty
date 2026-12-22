import Testing

@testable import PRtyCore

@Suite struct InstallResults {
    private let v = Version("1.3.0")!

    @Test func readsTheLastLine() {
        let log = "2026-01-02 10:00:00 Installing\n2026-01-02 10:00:01 Opening the new app\nresult: installed 1.3.0\n"
        #expect(InstallResult(log: log) == .installed(v))
        #expect(InstallResult(log: "result: rolled back 1.3.0") == .notInstalled(v))
        #expect(InstallResult(log: "result: refused 1.3.0\n") == .notInstalled(v))
        #expect(InstallResult(log: "result: failed 1.3.0\n\n") == .notInstalled(v))
    }

    @Test func aSwapStillGoingHasNoResult() {
        #expect(InstallResult(log: "result: rolled back 1.3.0\n2026-01-02 10:00:01 Opening the new app\n") == nil)
        #expect(InstallResult(log: "") == nil)
    }

    @Test func anythingElseIsNoResult() {
        for line in [
            "result: rolled back", "result: rolled back v1.3.0", "result: rolled back 1.3", "result: installed  1.3.0",
            "result: rolled  back 1.3.0", "result: deleted 1.3.0", "Result: refused 1.3.0", " result: refused 1.3.0",
            "result: refused 1.3.0 extra", "result: refused 1.3.0; rm -rf /", "result:refused 1.3.0", "result: 1.3.0",
        ] {
            #expect(InstallResult(log: line) == nil, "\(line)")
        }
    }
}
