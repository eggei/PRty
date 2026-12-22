import Foundation
import Testing

@testable import PRtyCore

#if canImport(CryptoKit)
    import CryptoKit
#endif

@Suite struct Versions {
    @Test func parses() {
        #expect(Version("1.2.3")?.description == "1.2.3")
        #expect(Version("0.0.0")?.description == "0.0.0")
        #expect(Version(tag: "v10.20.30")?.description == "10.20.30")
    }

    @Test(arguments: [
        "", "1", "1.2", "1.2.3.4", "1..3", ".1.2", "1.2.", "v1.2.3", "1.2.3-beta", "1.2.3 ", " 1.2.3",
        "+1.2.3", "-1.2.3", "1.x.3", "１.2.3", "1234567890.0.0",
    ])
    func refuses(_ text: String) { #expect(Version(text) == nil) }

    @Test(arguments: ["1.2.3", "V1.2.3", "vv1.2.3", "v1.2", "release-1.2.3", "v1.2.3-rc1", ""])
    func refusesTag(_ tag: String) { #expect(Version(tag: tag) == nil) }

    @Test func orders() throws {
        let order = ["0.0.1", "0.1.0", "0.9.9", "0.10.0", "1.0.0", "1.0.10", "1.2.0", "2.0.0", "10.0.0"]
        let versions = try order.map { try #require(Version($0)) }
        #expect(versions == versions.sorted())
        #expect(Set(versions).count == versions.count)
        #expect(Version("1.02.3") == Version("1.2.3"))
    }
}

@Suite struct Releases {
    static func json(tag: String = "v1.3.0", draft: Bool = false, prerelease: Bool = false, assets: String? = nil)
        -> Data
    {
        let base = "https://github.com/acme/tool/releases/download/\(tag)"
        let list =
            assets ?? """
                [{"name":"PRty.zip","browser_download_url":"\(base)/PRty.zip","size":4200000,"state":"uploaded"},
                 {"name":"PRty.zip.sig","browser_download_url":"\(base)/PRty.zip.sig","size":89},
                 {"name":"PRty.zip.sha256","browser_download_url":"\(base)/PRty.zip.sha256","size":75}]
                """
        let text = """
            {"tag_name":"\(tag)","name":"PRty \(tag)","draft":\(draft),"prerelease":\(prerelease),
             "html_url":"https://github.com/acme/tool/releases/tag/\(tag)","assets":\(list),"body":"Notes"}
            """
        return Data(text.utf8)
    }

    private let current = Version("1.2.0")!

    @Test func decodes() throws {
        let release = try Update.release(Releases.json())
        #expect(release.tag == "v1.3.0")
        #expect(!release.isDraft && !release.isPrerelease)
        #expect(release.assets.map(\.name) == ["PRty.zip", "PRty.zip.sig", "PRty.zip.sha256"])
        #expect(release.assets[0].size == 4_200_000)
    }

    @Test func offersNewer() throws {
        let offer = try #require(Update.offer(try Update.release(Releases.json()), over: current))
        #expect(offer.version == Version("1.3.0"))
        #expect(offer.zip.absoluteString == "https://github.com/acme/tool/releases/download/v1.3.0/PRty.zip")
        #expect(offer.signature.lastPathComponent == "PRty.zip.sig")
        #expect(offer.size == 4_200_000)
    }

    @Test(arguments: ["v1.2.0", "v1.1.9", "v0.9.0", "1.3.0", "v1.3", "latest", "v1.3.0-beta"])
    func neverTheSameOlderOrOdd(_ tag: String) throws {
        #expect(Update.offer(try Update.release(Releases.json(tag: tag)), over: current) == nil)
    }

    @Test func neverDraftOrPrerelease() throws {
        #expect(Update.offer(try Update.release(Releases.json(draft: true)), over: current) == nil)
        #expect(Update.offer(try Update.release(Releases.json(prerelease: true)), over: current) == nil)
    }

    @Test func needsBothFiles() throws {
        let base = "https://github.com/acme/tool/releases/download/v1.3.0"
        let onlyZip = #"[{"name":"PRty.zip","browser_download_url":"\#(base)/PRty.zip","size":10}]"#
        let onlySig = #"[{"name":"PRty.zip.sig","browser_download_url":"\#(base)/PRty.zip.sig","size":10}]"#
        let twoZips = """
            [{"name":"PRty.zip","browser_download_url":"\(base)/PRty.zip","size":10},
             {"name":"PRty.zip","browser_download_url":"\(base)/PRty.zip","size":10},
             {"name":"PRty.zip.sig","browser_download_url":"\(base)/PRty.zip.sig","size":10}]
            """
        for assets in ["[]", onlyZip, onlySig, twoZips] {
            #expect(Update.offer(try Update.release(Releases.json(assets: assets)), over: current) == nil)
        }
    }

    @Test(arguments: ["http://github.com/acme/tool/PRty.zip", "https://acme.example/PRty.zip", "not a url", ""])
    func refusesOtherAddresses(_ address: String) throws {
        let good = "https://github.com/acme/tool/releases/download/v1.3.0/PRty.zip.sig"
        let assets = """
            [{"name":"PRty.zip","browser_download_url":"\(address)","size":10},
             {"name":"PRty.zip.sig","browser_download_url":"\(good)","size":10}]
            """
        #expect(Update.offer(try Update.release(Releases.json(assets: assets)), over: current) == nil)
    }

    @Test(arguments: [0, -1, 100 * 1024 * 1024 + 1])
    func refusesOddSizes(_ size: Int) throws {
        let base = "https://github.com/acme/tool/releases/download/v1.3.0"
        let assets = """
            [{"name":"PRty.zip","browser_download_url":"\(base)/PRty.zip","size":\(size)},
             {"name":"PRty.zip.sig","browser_download_url":"\(base)/PRty.zip.sig","size":10}]
            """
        #expect(Update.offer(try Update.release(Releases.json(assets: assets)), over: current) == nil)
    }

    @Test func refusesBrokenAnswers() {
        for text in ["", "{}", "[]", #"{"tag_name":"v1.3.0"}"#, "<html>Not Found</html>"] {
            #expect(throws: (any Error).self) { try Update.release(Data(text.utf8)) }
        }
    }
}

@Suite struct DownloadHosts {
    @Test(arguments: [
        "https://github.com/acme/tool/releases/download/v1.3.0/PRty.zip",
        "https://objects.githubusercontent.com/github-production-release-asset/1/2?sig=x",
        "https://release-assets.githubusercontent.com/a/b",
    ])
    func allows(_ address: String) { #expect(Update.isDownload(URL(string: address)!)) }

    @Test(arguments: [
        "http://github.com/acme/tool/PRty.zip",
        "ftp://github.com/PRty.zip",
        "https://github.com.evil.com/PRty.zip",
        "https://evilgithub.com/PRty.zip",
        "https://evilgithubusercontent.com/PRty.zip",
        "https://githubusercontent.com/PRty.zip",
        "https://objects.githubusercontent.com.evil.com/PRty.zip",
        "https://api.github.com/repos/acme/tool/releases/assets/1",
        "https://gist.github.com/PRty.zip",
        "https://github.com:8443/PRty.zip",
        "https://github.com:443/PRty.zip",
        "https://evil.com@github.com/PRty.zip",
        "https://user:pass@github.com/PRty.zip",
        "https://github.com@evil.com/PRty.zip",
        "https://github.com%2eevil.com/PRty.zip",
        "https://GitHub.com/PRty.zip",
        "https://github.com./PRty.zip",
        "https://140.82.112.3/PRty.zip",
        "https://[::1]/PRty.zip",
        "file:///tmp/PRty.zip",
        "/tmp/PRty.zip",
    ])
    func refuses(_ address: String) {
        guard let url = URL(string: address) else { return }
        #expect(!Update.isDownload(url))
    }

    @Test func api() {
        #expect(Update.isAPI(Update.latest))
        #expect(!Update.isAPI(URL(string: "http://api.github.com/repos")!))
        #expect(!Update.isAPI(URL(string: "https://api.github.com.evil.com/repos")!))
        #expect(!Update.isAPI(URL(string: "https://github.com/acme/tool")!))
        #expect(!Update.isDownload(Update.latest))
    }
}

@Suite struct Signatures {
    @Test func emptyOrBrokenKeyTurnsUpdatesOff() {
        #expect(!Update.isKey(""))
        #expect(!Update.isKey("not base64!"))
        #expect(!Update.isKey(Data(repeating: 7, count: 31).base64EncodedString()))
        #expect(!Update.isKey(Data(repeating: 7, count: 33).base64EncodedString()))
        #expect(!Update.isSigned(Data("zip".utf8), signature: "", publicKey: ""))
    }

    #if canImport(CryptoKit)
        private let key = Curve25519.Signing.PrivateKey()
        private let zip = Data((0..<5000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        private var publicKey: String { key.publicKey.rawRepresentation.base64EncodedString() }

        private func sign(_ data: Data, with key: Curve25519.Signing.PrivateKey) throws -> String {
            try key.signature(for: data).base64EncodedString()
        }

        @Test func good() throws {
            #expect(Update.isKey(publicKey))
            let signature = try sign(zip, with: key)
            #expect(Update.isSigned(zip, signature: signature, publicKey: publicKey))
            // PRty.zip.sig is one line, so it may end with a newline.
            #expect(Update.isSigned(zip, signature: signature + "\n", publicKey: publicKey))
        }

        @Test func tampered() throws {
            let signature = try sign(zip, with: key)
            var changed = zip
            changed[100] ^= 1
            #expect(!Update.isSigned(changed, signature: signature, publicKey: publicKey))
            #expect(!Update.isSigned(zip + Data([0]), signature: signature, publicKey: publicKey))
            #expect(!Update.isSigned(zip.dropLast(), signature: signature, publicKey: publicKey))
        }

        @Test func badSignature() throws {
            var bytes = try key.signature(for: zip)
            bytes[0] ^= 1
            for signature in [
                bytes.base64EncodedString(), "", "!!!", Data(count: 64).base64EncodedString(),
                Data(bytes.prefix(63)).base64EncodedString(),
            ] {
                #expect(!Update.isSigned(zip, signature: signature, publicKey: publicKey))
            }
        }

        @Test func wrongKey() throws {
            let other = Curve25519.Signing.PrivateKey()
            #expect(!Update.isSigned(zip, signature: try sign(zip, with: other), publicKey: publicKey))
            #expect(!Update.isSigned(zip, signature: try sign(zip, with: key), publicKey: ""))
            #expect(!Update.isSigned(zip, signature: try sign(zip, with: key), publicKey: "AAAA"))
        }
    #endif
}
