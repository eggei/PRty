import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#endif

/// A version of PRty: three numbers, such as 1.2.3. Releases are tagged v1.2.3.
public struct Version: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    /// Nil for anything but three numbers with dots between them.
    public init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            // Only ASCII digits: no signs, spaces or other scripts, and few enough to fit in an Int.
            guard (1...9).contains(part.count), part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part)
            else { return nil }
            numbers.append(number)
        }
        (major, minor, patch) = (numbers[0], numbers[1], numbers[2])
    }

    /// "v1.2.3" is 1.2.3. Nil for any other tag.
    public init?(tag: String) {
        guard tag.hasPrefix("v") else { return nil }
        self.init(String(tag.dropFirst()))
    }

    public var description: String { "\(major).\(minor).\(patch)" }

    public static func < (a: Version, b: Version) -> Bool {
        (a.major, a.minor, a.patch) < (b.major, b.minor, b.patch)
    }
}

/// What GitHub says about the latest release.
public struct Release: Decodable, Sendable, Equatable {
    public struct Asset: Decodable, Sendable, Equatable {
        public var name: String
        public var url: String?
        public var size: Int

        enum CodingKeys: String, CodingKey {
            case name, size
            case url = "browser_download_url"
        }
    }

    public var tag: String
    public var isDraft: Bool
    public var isPrerelease: Bool
    public var assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case isDraft = "draft"
        case isPrerelease = "prerelease"
        case assets
    }
}

/// A newer release of PRty, with the two files to download.
public struct Offer: Sendable, Equatable {
    public var version: Version
    public var zip: URL
    /// The size GitHub lists for the zip.
    public var size: Int
    public var signature: URL
}

/// How PRty finds, checks and accepts a new release of itself. The app does the downloading.
public enum Update {
    /// GitHub's latest release that is neither a draft nor a prerelease. Asked without the token.
    public static let latest = URL(string: "https://api.github.com/repos/eggei/PRty/releases/latest")!
    public static let zipName = "PRty.zip"
    public static let signatureName = "PRty.zip.sig"
    /// Larger downloads are refused: the zip, its signature, and what GitHub says about the release.
    public static let largestZip = 100 * 1024 * 1024
    public static let largestSignature = 1024
    public static let largestAnswer = 1024 * 1024

    public static func release(_ data: Data) throws -> Release {
        try JSONDecoder().decode(Release.self, from: data)
    }

    /// The release, when it is newer than `current`, published, and has both files at addresses PRty
    /// downloads from. Never the same version or an older one.
    public static func offer(_ release: Release, over current: Version) -> Offer? {
        guard !release.isDraft, !release.isPrerelease, let version = Version(tag: release.tag), version > current
        else { return nil }
        func asset(_ name: String) -> Release.Asset? {
            let found = release.assets.filter { $0.name == name }
            return found.count == 1 ? found[0] : nil
        }
        guard let zip = asset(zipName), let signature = asset(signatureName),
            let zipURL = zip.url.flatMap(URL.init(string:)),
            let signatureURL = signature.url.flatMap(URL.init(string:)),
            isDownload(zipURL), isDownload(signatureURL), (1...largestZip).contains(zip.size)
        else { return nil }
        return Offer(version: version, zip: zipURL, size: zip.size, signature: signatureURL)
    }

    /// Where a download, or any of its redirects, may go: over https to `github.com` or a host under
    /// `githubusercontent.com`, with no port, name or password in the address.
    public static func isDownload(_ url: URL) -> Bool {
        guard let host = plainHost(url) else { return false }
        return host == "github.com" || host.hasSuffix(".githubusercontent.com")
    }

    /// Where the question about the latest release, or any of its redirects, may go.
    public static func isAPI(_ url: URL) -> Bool { plainHost(url) == "api.github.com" }

    /// The host of an https address that has nothing else in front of its path, and only lowercase letters,
    /// digits, dots and dashes in its name.
    static func plainHost(_ url: URL) -> String? {
        guard url.scheme == "https", let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
            parts.user == nil, parts.password == nil, parts.port == nil,
            let host = parts.percentEncodedHost, !host.isEmpty, url.host == host,
            host.unicodeScalars.allSatisfy({ allowedInHost.contains($0) }),
            !host.hasPrefix("."), !host.hasSuffix("."), !host.contains("..")
        else { return nil }
        return host
    }

    private static let allowedInHost = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")

    /// Whether the key can check signatures. An empty or broken key turns updates off.
    public static func isKey(_ publicKey: String) -> Bool {
        #if canImport(CryptoKit)
            return key(publicKey) != nil
        #else
            return false
        #endif
    }

    /// Whether `signature` (base64, as in PRty.zip.sig) was made over exactly these bytes with the private
    /// half of `publicKey`. False for an empty or broken key or signature, and wherever CryptoKit is missing.
    public static func isSigned(_ data: Data, signature: String, publicKey: String) -> Bool {
        #if canImport(CryptoKit)
            let text = signature.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let key = key(publicKey), let bytes = Data(base64Encoded: text), bytes.count == 64 else {
                return false
            }
            return key.isValidSignature(bytes, for: data)
        #else
            return false
        #endif
    }

    #if canImport(CryptoKit)
        private static func key(_ text: String) -> Curve25519.Signing.PublicKey? {
            guard let raw = Data(base64Encoded: text), raw.count == 32 else { return nil }
            return try? Curve25519.Signing.PublicKey(rawRepresentation: raw)
        }
    #endif
}
