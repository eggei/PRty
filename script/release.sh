#!/usr/bin/env bash
# Makes and publishes a release of PRty. For the maintainer.
#
#   script/release.sh --make-key          once: makes the signing key, stores it in the Keychain
#   script/release.sh 0.2.0 --dry-run     builds, zips, signs and checks .build/dist, publishes nothing
#   script/release.sh 0.2.0               the same, then asks, tags v0.2.0, pushes the tag and makes the
#                                         GitHub release with PRty.zip, PRty.zip.sig and PRty.zip.sha256
#
# The private key stays in the login Keychain (service "PRty release signing key", account "prty"):
# script/signing.swift reads it with the Security framework, so it is never in an argument or on screen.
# macOS may ask once whether swift may use it. For tests only, PRTY_SIGNING_KEY_FILE names a key file to use
# instead; with it, --dry-run only warns when UpdateKey.swift has another key or none.
set -euo pipefail

cd "$(dirname "$0")/.."
# Not .build/release: SwiftPM keeps a link to its own build there.
OUT=.build/dist
KEY_FILE=Sources/PRtyCore/UpdateKey.swift

say() { printf '%s\n' "$*"; }
warn() { printf 'Warning: %s\n' "$*" >&2; }
die() { printf 'release: %s\n' "$*" >&2; exit 1; }
signing() { swift script/signing.swift "$@"; }

make_key() {
    local public
    public=$(signing make-key) || exit 1
    local place='your login Keychain as "PRty release signing key"'
    [[ -z "${PRTY_SIGNING_KEY_FILE+set}" ]] || place="$PRTY_SIGNING_KEY_FILE (PRTY_SIGNING_KEY_FILE, for tests)"
    cat <<EOF
Made the release signing key. The private key is in $place.

Back it up now, somewhere safe and offline: open Keychain Access, find "PRty release signing key",
and copy its password into your password manager. If the key is lost, released copies of PRty can't
check new releases any more, and everyone has to install again by hand.

The public key, to put in $KEY_FILE:

    public static let publicKey = "$public"
EOF
}

# newer A B: whether version A (x.y.z) is newer than B.
newer() {
    local a b i
    IFS=. read -ra a <<<"$1"
    IFS=. read -ra b <<<"$2"
    for i in 0 1 2; do
        ((10#${a[i]} > 10#${b[i]})) && return 0
        ((10#${a[i]} < 10#${b[i]})) && return 1
    done
    return 1
}

release() {
    local version=$1 dry=$2 tag="v$1"
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "the version must look like 1.2.3, not $version"
    local test_key=
    [[ -n "${PRTY_SIGNING_KEY_FILE+set}" ]] && test_key=1
    [[ -z "$test_key" || "$dry" == 1 ]] || die "PRTY_SIGNING_KEY_FILE is for tests: use it only with --dry-run"

    # The tags on GitHub decide which version is the latest.
    if ! git fetch --quiet --tags origin; then
        [[ "$dry" == 1 ]] || die "could not fetch the tags from origin"
        warn "could not fetch the tags from origin, comparing with the tags here"
    fi
    local latest
    latest=$(git tag -l 'v*' | sed 's/^v//' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1 || true)
    if [[ -n "$latest" ]] && ! newer "$version" "$latest"; then
        die "$version is not newer than the latest release, $latest"
    fi
    [[ -z "$(git status --porcelain)" ]] || die "commit or remove your changes first: the release is built from what is committed"
    if [[ "$(git rev-parse --abbrev-ref HEAD)" != main || "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]]; then
        [[ "$dry" == 1 ]] || die "release from main, as it is on origin"
        warn "this is not main as it is on origin; a release would refuse"
    fi

    # The key in the app must be the half of the private key that signs, or no copy could update.
    local public stored
    public=$(sed -nE 's/^ *public static let publicKey = "([^"]*)".*/\1/p' "$KEY_FILE")
    stored=$(signing public-key) || exit 1
    if [[ -z "$public" || "$public" != "$stored" ]]; then
        local problem="$KEY_FILE has no public key"
        [[ -z "$public" ]] || problem="the public key in $KEY_FILE is not the one of the signing key"
        [[ -n "$test_key" ]] || die "$problem. Put in the line script/release.sh --make-key printed."
        warn "$problem; going on because PRTY_SIGNING_KEY_FILE is set. The app built now can't check updates."
        public=$stored
    fi

    # bundle.sh runs script/check.sh first: the security rules and every test, also the app's own. Its
    # "All N tests passed." has to be in the output, so nothing is signed or published without it.
    say "Checking and building PRty $version"
    local log tests
    log=$(mktemp)
    VERSION="$version" RELEASE=1 script/bundle.sh 2>&1 | tee "$log"
    tests=$(sed -nE 's/^All ([0-9]+) tests passed\.$/\1/p' "$log")
    rm -f "$log"
    [[ "$tests" =~ ^[1-9][0-9]*$ ]] || die "script/check.sh didn't say that the tests passed, so this is no release"
    local app=.build/PRty.app plist=.build/PRty.app/Contents/Info.plist
    [[ "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" == io.github.eggei.prty ]] || die "the bundle ID is wrong"
    [[ "$(plutil -extract CFBundleShortVersionString raw -o - "$plist")" == "$version" ]] || die "the version is wrong"
    [[ "$(plutil -extract PRtyUpdates raw -o - "$plist")" == true ]] || die "PRtyUpdates is not true"
    codesign --verify --deep --strict "$app"

    rm -rf "$OUT"
    mkdir -p "$OUT"
    ditto -c -k --keepParent "$app" "$OUT/PRty.zip"
    signing sign "$OUT/PRty.zip" >"$OUT/PRty.zip.sig"
    signing verify "$OUT/PRty.zip" "$OUT/PRty.zip.sig" "$public"
    (cd "$OUT" && shasum -a 256 PRty.zip >PRty.zip.sha256)
    say "Ready in $OUT: PRty.zip, PRty.zip.sig, PRty.zip.sha256"
    if [[ "$dry" == 1 ]]; then
        say "Dry run: nothing was tagged or published."
        return
    fi

    gh auth status >/dev/null 2>&1 || die "log in to GitHub with gh auth login first"
    local answer
    read -r -p "Publish $tag? [y/N] " answer
    [[ "$answer" == [yY] ]] || { say "Not published."; return; }
    git tag -a "$tag" -m "PRty $version"
    if ! git push origin "$tag"; then
        git tag -d "$tag" >/dev/null
        die "could not push the tag $tag, so nothing was published. Run this again."
    fi
    local notes="$OUT/notes.md"
    cat >"$notes" <<EOF
Install or update:

    curl -fsSL https://raw.githubusercontent.com/eggei/PRty/main/script/install.sh | bash

Or click Restart & Install in PRty.

Checked before it was built, from $(git rev-parse --short HEAD) on main: the security rules and all $tests tests,
also the app's own on macOS (script/check.sh). PRty.zip is signed with PRty's release key.
EOF
    # With files, gh makes a draft, uploads them and only then publishes. A published release can't be
    # changed (immutable releases), so all three files are in it from the start. If anything fails, gh
    # deletes the draft and only the tag is left.
    local files=("$OUT/PRty.zip" "$OUT/PRty.zip.sig" "$OUT/PRty.zip.sha256")
    if ! gh release create "$tag" --verify-tag --title "PRty $version" --notes-file "$notes" "${files[@]}"; then
        printf 'release: the tag %s is pushed, but the release was not published. If it is not on\n' "$tag" >&2
        printf 'https://github.com/eggei/PRty/releases, publish it with the same files:\n' >&2
        printf '  gh release create %s --verify-tag --title "PRty %s" --notes-file %s %s\n' "$tag" "$version" "$notes" "${files[*]}" >&2
        exit 1
    fi
    say "Published $tag"
}

case "${1:-}" in
    --make-key)
        [[ $# == 1 ]] || die "--make-key takes nothing else"
        make_key
        ;;
    [0-9]*)
        dry=0
        if [[ $# == 2 && "$2" == --dry-run ]]; then dry=1; elif [[ $# != 1 ]]; then die "usage: script/release.sh x.y.z [--dry-run]"; fi
        release "$1" "$dry"
        ;;
    *)
        die "usage: script/release.sh --make-key | x.y.z [--dry-run]"
        ;;
esac
