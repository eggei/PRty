// The release signing key of PRty, for script/release.sh: run as `swift script/signing.swift COMMAND`.
//
//   make-key                     makes a new Ed25519 key, stores the private key, prints the public key
//   public-key                   prints the public key of the stored private key
//   sign FILE                    prints the signature over FILE's bytes, base64, as in PRty.zip.sig
//   verify FILE SIGNATURE KEY    checks the signature in the file SIGNATURE against FILE and the public KEY
//
// The private key lives in the login Keychain as a generic password, service "PRty release signing key",
// account "prty", its value base64 of the raw 32-byte key. It is read and written here with the Security
// framework, so it never appears in a process argument, a pipe or on screen, and nothing prints it.
// For tests only, PRTY_SIGNING_KEY_FILE names a file to use instead of the Keychain.

import CryptoKit
import Foundation
import Security

let service = "PRty release signing key"
let account = "prty"
let testFile = ProcessInfo.processInfo.environment["PRTY_SIGNING_KEY_FILE"]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("signing: \(message)\n".utf8))
    exit(1)
}

func keychainQuery() -> [String: Any] {
    [
        kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
        kSecAttrAccount as String: account,
    ]
}

/// Whether a private key is stored, without reading it.
func hasKey() -> Bool {
    if let testFile { return FileManager.default.fileExists(atPath: testFile) }
    var query = keychainQuery()
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    let status = SecItemCopyMatching(query as CFDictionary, nil)
    if status == errSecItemNotFound { return false }
    guard status == errSecSuccess else { fail("could not look in the Keychain (\(status))") }
    return true
}

func store(_ key: Curve25519.Signing.PrivateKey) {
    let value = Data(key.rawRepresentation.base64EncodedString().utf8)
    if let testFile {
        let attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
        guard FileManager.default.createFile(atPath: testFile, contents: value, attributes: attributes) else {
            fail("could not write \(testFile)")
        }
        return
    }
    var item = keychainQuery()
    item[kSecValueData as String] = value
    item[kSecAttrLabel as String] = service
    item[kSecAttrDescription as String] = "Signs PRty releases. Back it up: losing it means everyone reinstalls."
    let status = SecItemAdd(item as CFDictionary, nil)
    guard status == errSecSuccess else { fail("could not store the key in the Keychain (\(status))") }
}

func storedKey() -> Curve25519.Signing.PrivateKey {
    let value: Data
    if let testFile {
        guard let data = FileManager.default.contents(atPath: testFile) else { fail("could not read \(testFile)") }
        value = data
    } else {
        var query = keychainQuery()
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { fail("there is no release signing key. Make one with --make-key.") }
        guard status == errSecSuccess, let data = result as? Data else {
            fail("could not read the key from the Keychain (\(status))")
        }
        value = data
    }
    let text = String(decoding: value, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let raw = Data(base64Encoded: text), raw.count == 32,
        let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw)
    else { fail("the stored key is not base64 of a 32-byte Ed25519 key") }
    return key
}

func contents(_ path: String) -> Data {
    guard let data = FileManager.default.contents(atPath: path) else { fail("could not read \(path)") }
    return data
}

// Set but empty is a mistake, not a reason to use the Keychain.
if testFile?.isEmpty == true { fail("PRTY_SIGNING_KEY_FILE is empty") }
let arguments = Array(CommandLine.arguments.dropFirst())
switch (arguments.first, arguments.count) {
case ("make-key", 1):
    guard !hasKey() else { fail("a release signing key already exists. It is never replaced here.") }
    let key = Curve25519.Signing.PrivateKey()
    store(key)
    print(key.publicKey.rawRepresentation.base64EncodedString())
case ("public-key", 1):
    print(storedKey().publicKey.rawRepresentation.base64EncodedString())
case ("sign", 2):
    let key = storedKey()
    guard let signature = try? key.signature(for: contents(arguments[1])) else { fail("could not sign") }
    print(signature.base64EncodedString())
case ("verify", 4):
    let text = String(decoding: contents(arguments[2]), as: UTF8.self)
    guard let raw = Data(base64Encoded: arguments[3]), raw.count == 32,
        let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw)
    else { fail("the public key is not base64 of a 32-byte Ed25519 key") }
    guard let signature = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
        key.isValidSignature(signature, for: contents(arguments[1]))
    else { fail("the signature does not match \(arguments[1]) and the public key") }
    print("The signature checks out.")
default:
    fail("usage: swift script/signing.swift make-key | public-key | sign FILE | verify FILE SIGNATURE KEY")
}
