import AppKit
import Darwin
import Foundation
import Observation
import PRtyCore

/// Looks for a new release of PRty once a day, downloads it, checks it, and unpacks it in the staging folder,
/// ready to install. Nothing it downloads is run here. "Updates" in docs/rules.md says what it does and refuses.
/// "Restart & Install" hands the swap to `install-update.sh` in this app's bundle and quits.
@MainActor @Observable
final class Updater {
    /// A new PRty that passed every check, waiting to be installed.
    struct Ready: Equatable, Sendable {
        var version: Version
        /// The unpacked PRty.app in the staging folder.
        var app: URL
    }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case downloading(Version)
        case ready(Ready)
        /// Why the last check or download did not work. The next daily check tries again.
        case failed(String)
        /// The last Restart & Install of this version put the old app back. The daily check doesn't offer it
        /// again; "Check for updates" tries once more, and a newer version ends it.
        case notInstalled(Version)
    }

    static let shared = Updater()

    private(set) var state = State.idle
    /// Whether it looks once a day by itself. "Check for updates" works either way.
    var isAutomatic: Bool { didSet { defaults.set(isAutomatic, forKey: Keys.automatic) } }
    /// Only a release build with the key looks for updates. Anything else never contacts the network here.
    private(set) var isAvailable: Bool
    /// Whether this copy can put a new one in its place: its folder and the app itself can be written to.
    /// A standard user's /Applications can't, so the install command has to run again.
    private(set) var canReplace: Bool

    var ready: Ready? {
        if case .ready(let ready) = state { return ready }
        return nil
    }

    /// An update that "Restart & Install" can install.
    var installable: Ready? { isAvailable && canReplace ? ready : nil }

    /// The same for the note at the top of the list, until you dismiss it. Settings keeps its button.
    var noted: Ready? { isNoteDismissed ? nil : installable }
    /// Never saved, so the note is back the next time PRty runs.
    private var isNoteDismissed = false
    /// Makes a change that brings or takes the note, so an open list can move with it.
    @ObservationIgnored var moves: (() -> Void) -> Void = { $0() }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let current: Version?
    @ObservationIgnored private let bundleID: String?
    @ObservationIgnored private var fetcher: Fetcher?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var isRunning = false
    /// From the helper's log at launch: a version that couldn't be installed.
    @ObservationIgnored private var notInstalled: Version?

    private enum Keys {
        static let automatic = "updatesAutomatically"
        static let checkedAt = "updateCheckedAt"
        /// The ETag of an answer that had nothing newer than `etagFor`, the version that was running.
        static let etag = "updateETag"
        static let etagFor = "updateETagFor"
        /// A newer version found by the last check, until a check finds nothing newer.
        static let found = "updateFound"
    }

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        current = (info["CFBundleShortVersionString"] as? String).flatMap { Version($0) }
        bundleID = Bundle.main.bundleIdentifier
        let isAvailable =
            info["PRtyUpdates"] as? Bool == true && Update.isKey(UpdateKey.publicKey) && current != nil
            && bundleID != nil
        self.isAvailable = isAvailable
        isAutomatic = UserDefaults.standard.object(forKey: Keys.automatic) as? Bool ?? true
        canReplace = isAvailable && Updater.canReplace(Bundle.main.bundleURL)
    }

    /// The staging folder. `PRTY_HOME` moves it, for tests.
    nonisolated static var folder: URL {
        if ProcessInfo.processInfo.environment["PRTY_HOME"] != nil { return Saved.folder.appending(path: "updates") }
        return URL.cachesDirectory.appending(path: "prty/updates")
    }

    /// After launch: the first check a minute later if one is due, then once a day.
    func start() {
        guard isAvailable, loop == nil, let current else { return }
        fetcher = Fetcher(version: current.description)
        if case .notInstalled(let version)? = Updater.lastInstall(), version > current {
            notInstalled = version
            state = .notInstalled(version)
        }
        // Nothing an earlier run left is trusted. An update found then is downloaded and checked again.
        try? FileManager.default.removeItem(at: Updater.folder)
        loop = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            var atLaunch = true
            while !Task.isCancelled {
                guard let self else { return }
                if isAutomatic, isDue(atLaunch: atLaunch) { await run(manual: false) }
                atLaunch = false
                // A Mac that slept past the time checks within the hour after it wakes.
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    /// "Check for updates".
    func check() {
        guard isAvailable else { return }
        Task { await run(manual: true) }
    }

    /// "Restart & Install": starts the helper in this app's bundle with plain paths and this app's pid, and
    /// quits, which saves the list. Once PRty has quit, the helper swaps the apps and opens the new one, and
    /// puts this one back if the new one doesn't start. Nothing from GitHub goes into the command.
    func install() {
        guard let ready = installable else { return }
        let app = Bundle.main.bundleURL
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            Updater.helper(in: app).path, String(ProcessInfo.processInfo.processIdentifier), app.path, ready.app.path,
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            state = .failed("PRty could not start the install.")
            return
        }
        NSApp.terminate(nil)
    }

    func dismissNote() { isNoteDismissed = true }

    /// For `prty --pictures` and the tests: shows a state without looking for anything. Nil goes back to a build without updates.
    func pretend(_ state: State?, canReplace: Bool = true) {
        isAvailable = state != nil
        self.state = state ?? .idle
        self.canReplace = canReplace
        if state == nil { isNoteDismissed = false }
    }

    /// The helper's log, next to the staging folder, so it outlives it.
    nonisolated static var log: URL { folder.deletingLastPathComponent().appending(path: "install-update.log") }

    /// How the last install ended, from the log's last line. Only its end is read, only from a plain file,
    /// and it is only matched against a fixed form.
    private nonisolated static func lastInstall() -> InstallResult? {
        let kind = try? log.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard kind?.isRegularFile == true, kind?.isSymbolicLink == false,
            let file = try? FileHandle(forReadingFrom: log)
        else { return nil }
        defer { try? file.close() }
        guard let end = try? file.seekToEnd(),
            (try? file.seek(toOffset: end - min(end, UInt64(InstallResult.largestTail)))) != nil,
            let tail = try? file.read(upToCount: InstallResult.largestTail)
        else { return nil }
        return InstallResult(log: String(decoding: tail, as: UTF8.self))
    }

    /// The swap helper, sealed in the bundle's signature by `script/bundle.sh`.
    private nonisolated static func helper(in app: URL) -> URL {
        app.appending(path: "Contents/Resources/install-update.sh")
    }

    private nonisolated static func canReplace(_ app: URL) -> Bool {
        let files = FileManager.default
        return app.pathExtension == "app" && files.isWritableFile(atPath: app.deletingLastPathComponent().path)
            && files.isWritableFile(atPath: app.path) && files.isReadableFile(atPath: helper(in: app).path)
    }

    private func isDue(atLaunch: Bool) -> Bool {
        guard let checkedAt = defaults.object(forKey: Keys.checkedAt) as? Date else { return true }
        let since = Date.now.timeIntervalSince(checkedAt)
        // Below zero, the clock went back.
        if since >= 24 * 3600 || since < 0 { return true }
        let found = defaults.string(forKey: Keys.found).flatMap { Version($0) }
        if atLaunch, let found, let current, found > current { return true }
        return false
    }

    private func run(manual: Bool) async {
        guard let current, let bundleID, let fetcher, !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        // One that is ready stays ready, unless a newer one passes every check. So does one that couldn't be
        // installed, for the daily check.
        let ready = ready
        let resting = ready.map { State.ready($0) } ?? (manual ? nil : notInstalled.map { State.notInstalled($0) })
        if resting == nil { state = .checking }
        defaults.set(Date.now, forKey: Keys.checkedAt)
        let tag =
            defaults.string(forKey: Keys.etagFor) == current.description ? defaults.string(forKey: Keys.etag) : nil
        do {
            let offer: Offer
            switch try await fetcher.latest(tag: tag) {
            case .unchanged, .none:
                return upToDate(resting, etag: nil)
            case .release(let release, let etag):
                guard let found = Update.offer(release, over: current) else { return upToDate(resting, etag: etag) }
                offer = found
            }
            forgetETag()
            defaults.set(offer.version.description, forKey: Keys.found)
            if let ready, ready.version >= offer.version {
                state = .ready(ready)
                return
            }
            if !manual, let notInstalled, offer.version <= notInstalled {
                state = .notInstalled(notInstalled)
                return
            }
            notInstalled = nil
            moves { state = .downloading(offer.version) }
            let staged = try await fetcher.stage(
                offer, publicKey: UpdateKey.publicKey, bundleID: bundleID, current: current)
            moves { state = .ready(staged) }
        } catch {
            let reason: String
            switch error {
            case let refusal as Refusal: reason = refusal.reason
            case let error as URLError where error.code == .cancelled:
                reason = "A download was sent somewhere PRty does not download from."
            default: reason = "Could not reach GitHub."
            }
            state = resting ?? .failed(reason)
        }
    }

    /// Nothing newer. A 304 or a 404 keeps the saved ETag as it is; a 404 is what a private repository says.
    private func upToDate(_ resting: State?, etag: String?) {
        defaults.removeObject(forKey: Keys.found)
        if let etag, let current {
            defaults.set(etag, forKey: Keys.etag)
            defaults.set(current.description, forKey: Keys.etagFor)
        }
        state = resting ?? .upToDate
    }

    private func forgetETag() {
        defaults.removeObject(forKey: Keys.etag)
        defaults.removeObject(forKey: Keys.etagFor)
    }
}

/// Why an update was refused, in a few words for Settings.
private struct Refusal: Error {
    var reason: String
    init(_ reason: String) { self.reason = reason }
}

/// The network and disk work, away from the main thread. Its own session: no token, no cookies, no cache.
private actor Fetcher {
    enum Latest {
        case unchanged
        /// No release at all, or a private repository.
        case none
        case release(Release, etag: String?)
    }

    private let session: URLSession

    init(version: String) {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 15 * 60
        config.httpAdditionalHeaders = ["User-Agent": "PRty/\(version)"]
        session = URLSession(configuration: config, delegate: UpdateRedirects(), delegateQueue: nil)
    }

    func latest(tag: String?) async throws -> Latest {
        var headers = ["Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"]
        if let tag { headers["If-None-Match"] = tag }
        let answer = try await get(Update.latest, api: true, cap: Update.largestAnswer, headers: headers)
        switch answer.status {
        case 304: return .unchanged
        case 404: return .none
        case 200:
            guard let release = try? Update.release(answer.data) else {
                throw Refusal("GitHub sent something unexpected.")
            }
            return .release(release, etag: answer.etag)
        default: throw Refusal("GitHub answered \(answer.status).")
        }
    }

    /// Downloads the release, checks its signature, unpacks it and checks the app. The bytes are checked
    /// in memory: nothing unsigned is ever written to disk.
    func stage(_ offer: Offer, publicKey: String, bundleID: String, current: Version) async throws -> Updater.Ready {
        let signature = try await download(offer.signature, cap: Update.largestSignature)
        let zip = try await download(offer.zip, cap: Update.largestZip)
        guard zip.count == offer.size else { throw Refusal("The download is not the size GitHub lists.") }
        return try await place(
            zip, signature: signature, offer: offer, publicKey: publicKey, bundleID: bundleID, current: current)
    }

    /// Checks the signature over the downloaded bytes, then writes, unpacks and checks the app.
    private func place(
        _ zip: Data, signature: Data, offer: Offer, publicKey: String, bundleID: String, current: Version
    ) async throws -> Updater.Ready {
        guard Update.isSigned(zip, signature: String(decoding: signature, as: UTF8.self), publicKey: publicKey) else {
            throw Refusal("The download is not signed with PRty's key.")
        }
        let files = FileManager.default
        let staging = Updater.folder
        let folder = staging.appending(path: offer.version.description, directoryHint: .isDirectory)
        do {
            try? files.removeItem(at: folder)
            try files.createDirectory(
                at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let file = folder.appending(path: Update.zipName)
            let unpacked = folder.appending(path: "unpacked", directoryHint: .isDirectory)
            try zip.write(to: file, options: .withoutOverwriting)
            try files.createDirectory(at: unpacked, withIntermediateDirectories: false)
            guard await run("/usr/bin/ditto", ["-x", "-k", file.path, unpacked.path]) else {
                throw Refusal("The download could not be unpacked.")
            }
            try? files.removeItem(at: file)
            let app = try await check(unpacked, version: offer.version, bundleID: bundleID, current: current)
            removeQuarantine(app)
            for other in (try? files.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)) ?? []
            where other.lastPathComponent != folder.lastPathComponent {
                try? files.removeItem(at: other)
            }
            return Updater.Ready(version: offer.version, app: app)
        } catch {
            try? files.removeItem(at: folder)
            throw error
        }
    }

    /// Exactly one PRty.app, with this app's bundle ID, the release's version, newer than this one, and a
    /// signature that macOS accepts.
    private func check(_ folder: URL, version: Version, bundleID: String, current: Version) async throws -> URL {
        let name = "PRty.app"
        guard (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) == [name] else {
            throw Refusal("The download does not hold just PRty.")
        }
        let app = folder.appending(path: name, directoryHint: .isDirectory)
        let kind = try? app.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard kind?.isDirectory == true, kind?.isSymbolicLink == false else {
            throw Refusal("The download does not hold just PRty.")
        }
        let plist = try? Data(contentsOf: app.appending(path: "Contents/Info.plist"))
        let info =
            plist.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [String: Any]
        guard let info, info["CFBundleIdentifier"] as? String == bundleID else {
            throw Refusal("The download is not this PRty.")
        }
        let short = (info["CFBundleShortVersionString"] as? String).flatMap { Version($0) }
        let long = (info["CFBundleVersion"] as? String).flatMap { Version($0) }
        guard short == version, long == version, version > current else {
            throw Refusal("The app in the download is not version \(version).")
        }
        guard await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) else {
            throw Refusal("macOS does not accept the app's signature.")
        }
        return app
    }

    private struct Answer {
        var status: Int
        var etag: String?
        var data: Data
    }

    private func download(_ url: URL, cap: Int) async throws -> Data {
        let answer = try await get(url, api: false, cap: cap)
        guard answer.status == 200 else { throw Refusal("GitHub answered \(answer.status) to a download.") }
        return answer.data
    }

    /// A plain GET, refused unless the address and every redirect pass the check for its kind, and cut off
    /// past `cap` bytes, by what the server announces and by what arrives.
    private func get(_ url: URL, api: Bool, cap: Int, headers: [String: String] = [:]) async throws -> Answer {
        guard api ? Update.isAPI(url) : Update.isDownload(url) else {
            throw Refusal("A download was sent somewhere PRty does not download from.")
        }
        var request = URLRequest(url: url)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, let last = http.url,
            api ? Update.isAPI(last) : Update.isDownload(last)
        else {
            bytes.task.cancel()
            throw Refusal("A download was sent somewhere PRty does not download from.")
        }
        let etag = http.value(forHTTPHeaderField: "ETag")
        guard http.statusCode == 200 else {
            bytes.task.cancel()
            return Answer(status: http.statusCode, etag: etag, data: Data())
        }
        guard http.expectedContentLength <= cap else {
            bytes.task.cancel()
            throw Refusal("The download is too large.")
        }
        var data = Data(capacity: Int(max(0, min(http.expectedContentLength, Int64(cap)))))
        var chunk: [UInt8] = []
        chunk.reserveCapacity(1 << 16)
        for try await byte in bytes {
            chunk.append(byte)
            guard chunk.count == 1 << 16 else { continue }
            data.append(contentsOf: chunk)
            chunk.removeAll(keepingCapacity: true)
            if data.count > cap {
                bytes.task.cancel()
                throw Refusal("The download is too large.")
            }
        }
        data.append(contentsOf: chunk)
        guard data.count <= cap else { throw Refusal("The download is too large.") }
        return Answer(status: 200, etag: etag, data: data)
    }

    /// Runs a program of macOS with plain arguments, never through a shell. True when it ends well.
    private func run(_ program: String, _ arguments: [String]) async -> Bool {
        await withCheckedContinuation { done in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: program)
            process.arguments = arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = {
                done.resume(returning: $0.terminationReason == .exit && $0.terminationStatus == 0)
            }
            do { try process.run() } catch { return done.resume(returning: false) }
            DispatchQueue.global().asyncAfter(deadline: .now() + 120) { if process.isRunning { process.terminate() } }
        }
    }

    /// A file downloaded by a browser would carry it. PRty checked the app itself, so macOS need not ask again.
    private func removeQuarantine(_ app: URL) {
        let inside = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects ?? []
        for url in [app] + inside.compactMap({ $0 as? URL }) {
            removexattr(url.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        }
    }
}

/// Follows a redirect only to where its kind of request may go: the API to api.github.com, downloads to
/// github.com and *.githubusercontent.com. Anything else cancels the request.
private final class UpdateRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        let isAPI = task.originalRequest?.url.map { Update.isAPI($0) } == true
        guard let url = request.url, isAPI ? Update.isAPI(url) : Update.isDownload(url) else {
            task.cancel()
            return nil
        }
        var next = request
        next.setValue(nil, forHTTPHeaderField: "Authorization")
        next.setValue(nil, forHTTPHeaderField: "Cookie")
        return next
    }

    /// Only the server's certificate is checked, the usual way. No password is ever given.
    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?)
    {
        challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
            ? (.performDefaultHandling, nil) : (.cancelAuthenticationChallenge, nil)
    }
}
