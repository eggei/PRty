/// The key that signs PRty's releases: base64 of the raw 32-byte Ed25519 public key. Only a download signed
/// with its private key, which never leaves the maintainer's Keychain, is installed.
///
/// Empty means PRty never looks for updates. The maintainer fills it in once with what
/// `script/release.sh --make-key` prints (that script comes with the release scripts).
public enum UpdateKey {
    public static let publicKey = ""
}
