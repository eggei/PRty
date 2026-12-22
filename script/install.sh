#!/usr/bin/env bash
# Installs the latest release of PRty, or updates it:
#
#   curl -fsSL https://raw.githubusercontent.com/eggei/PRty/main/script/install.sh | bash
#
# It downloads PRty.zip from the release on GitHub, checks it against PRty.zip.sha256, unpacks it, checks the
# app's bundle ID and signature, quits a running PRty, puts PRty.app in /Applications (or ~/Applications
# when /Applications can't be written to), replacing the old copy only once the new one is in place, and
# opens it. Then it checks that GitHub's gh is installed and logged in, which PRty needs.
#
# Options, after `bash -s --` when piped:
#   --version x.y.z   install that release instead of the latest
#   --no-open         don't open PRty afterwards
#
# For tests only:
#   PRTY_FROM_DIR=<folder>  take PRty.zip and PRty.zip.sha256 from that folder instead of downloading them
#   PRTY_APP_DIR=<folder>   install into that folder
#   PRTY_INSTALL_TEST=1     don't quit a running PRty and don't check gh
#
# Everything is in functions, and the last line calls them: a download that stops half way runs nothing.

PRTY_ID=io.github.eggei.prty
# Builds from source before the bundle ID changed.
PRTY_OLD_ID=local.prty
PRTY_RELEASES=https://github.com/eggei/PRty/releases
PRTY_WORK=
PRTY_STAGE=
PRTY_TARGET=

prty_say() { printf '%s\n' "$*"; }
prty_die() {
    printf 'PRty was not installed: %s\n' "$*" >&2
    exit 1
}

prty_cleanup() {
    # Stopped between moving the old app aside and moving the new one in: the old one goes back.
    if [[ -n "$PRTY_STAGE" && -d "$PRTY_STAGE/old.app" && ! -e "$PRTY_TARGET" ]]; then
        mv "$PRTY_STAGE/old.app" "$PRTY_TARGET" || printf 'The old PRty is in %s\n' "$PRTY_STAGE/old.app" >&2
    fi
    if [[ -n "$PRTY_STAGE" && ! -e "$PRTY_STAGE/old.app" ]]; then rm -rf "$PRTY_STAGE"; fi
    if [[ -n "$PRTY_WORK" ]]; then rm -rf "$PRTY_WORK"; fi
}

# prty_get URL FILE: an https download, also after redirects.
prty_get() {
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL --max-filesize 104857600 -o "$2" "$1" ||
        prty_die "could not download $1"
}

prty_bundle_id() { plutil -extract CFBundleIdentifier raw -o - "$1/Contents/Info.plist" 2>/dev/null; }
prty_version() { plutil -extract CFBundleShortVersionString raw -o - "$1/Contents/Info.plist" 2>/dev/null; }

prty_running() { [[ "$(osascript -e "application id \"$1\" is running" 2>/dev/null)" == true ]]; }

# prty_quit ID: quits the app with that bundle ID if it runs, the way the Quit menu would, so it saves.
prty_quit() {
    prty_running "$1" || return 0
    prty_say "Quitting PRty"
    osascript -e "if application id \"$1\" is running then tell application id \"$1\" to quit" >/dev/null 2>&1
    local waited=0
    while prty_running "$1"; do
        ((waited < 30)) || prty_die "PRty didn't quit. Quit it, then run this again."
        sleep 0.5
        waited=$((waited + 1))
    done
}

# The folder to install into: where PRty already is, else /Applications if it can be written to.
prty_folder() {
    if [[ -n "${PRTY_APP_DIR:-}" ]]; then
        [[ "$PRTY_APP_DIR" == /* && -d "$PRTY_APP_DIR" ]] || prty_die "PRTY_APP_DIR is not an absolute path to a folder"
        printf '%s\n' "$PRTY_APP_DIR"
    elif [[ ! -e /Applications/PRty.app && "$(prty_bundle_id "$HOME/Applications/PRty.app")" == "$PRTY_ID" ]]; then
        printf '%s\n' "$HOME/Applications"
    elif [[ -w /Applications ]]; then
        printf '%s\n' /Applications
    else
        printf '%s\n' "$HOME/Applications"
    fi
}

prty_check_gh() {
    if ! command -v gh >/dev/null 2>&1; then
        prty_say ""
        prty_say "PRty reads your PRs with GitHub's gh, which isn't installed. Install it with"
        prty_say "  brew install gh"
        prty_say "or from https://cli.github.com, then log in with: gh auth login"
    elif ! gh auth status >/dev/null 2>&1; then
        prty_say ""
        prty_say "PRty reads your PRs with gh, which isn't logged in. Log in with: gh auth login"
    fi
}

prty_install() {
    set -euo pipefail
    local version="" opens=1
    while (($#)); do
        case $1 in
            --version)
                [[ $# -ge 2 ]] || prty_die "--version needs a version, such as 0.2.0"
                version=$2
                shift 2
                ;;
            --no-open)
                opens=0
                shift
                ;;
            -h | --help)
                sed -n '2,20p' "${BASH_SOURCE[0]}" 2>/dev/null || prty_say "See script/install.sh in eggei/PRty."
                return
                ;;
            *) prty_die "unknown option $1" ;;
        esac
    done
    [[ -z "$version" || "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || prty_die "the version must look like 1.2.3"
    [[ "$(uname -s)" == Darwin ]] || prty_die "PRty runs only on macOS"
    local macos
    macos=$(sw_vers -productVersion)
    ((${macos%%.*} >= 14)) || prty_die "PRty needs macOS 14 or newer, this is $macos"
    [[ "$HOME" == /* ]] || prty_die "HOME is not an absolute path"

    trap prty_cleanup EXIT
    PRTY_WORK=$(mktemp -d)
    local zip="$PRTY_WORK/PRty.zip" sum="$PRTY_WORK/PRty.zip.sha256"
    if [[ -n "${PRTY_FROM_DIR:-}" ]]; then
        prty_say "Taking PRty.zip from $PRTY_FROM_DIR (PRTY_FROM_DIR, for tests)"
        cp "$PRTY_FROM_DIR/PRty.zip" "$zip" || prty_die "no PRty.zip in $PRTY_FROM_DIR"
        cp "$PRTY_FROM_DIR/PRty.zip.sha256" "$sum" || prty_die "no PRty.zip.sha256 in $PRTY_FROM_DIR"
    else
        local base="$PRTY_RELEASES/latest/download"
        [[ -z "$version" ]] || base="$PRTY_RELEASES/download/v$version"
        prty_say "Downloading PRty${version:+ $version}"
        prty_get "$base/PRty.zip" "$zip"
        prty_get "$base/PRty.zip.sha256" "$sum"
    fi

    # The checksum comes from the same release: it catches a broken or cut-off download.
    local expected actual
    expected=$(sed -nE 's/^([0-9a-f]{64})  PRty\.zip$/\1/p' "$sum")
    [[ -n "$expected" ]] || prty_die "PRty.zip.sha256 doesn't look like a checksum of PRty.zip"
    actual=$(shasum -a 256 "$zip" | cut -d' ' -f1)
    [[ "$actual" == "$expected" ]] || prty_die "PRty.zip doesn't match its checksum"

    mkdir "$PRTY_WORK/unpacked"
    ditto -x -k "$zip" "$PRTY_WORK/unpacked" || prty_die "could not unpack PRty.zip"
    local app="$PRTY_WORK/unpacked/PRty.app"
    [[ "$(ls -A "$PRTY_WORK/unpacked")" == PRty.app && -d "$app" && ! -L "$app" ]] ||
        prty_die "PRty.zip should hold just PRty.app"
    [[ "$(prty_bundle_id "$app")" == "$PRTY_ID" ]] || prty_die "the app in PRty.zip is not PRty ($PRTY_ID)"
    local new
    new=$(prty_version "$app")
    [[ -z "$version" || "$new" == "$version" ]] || prty_die "PRty.zip holds version $new, not $version"
    codesign --verify --deep --strict "$app" 2>/dev/null || prty_die "the app's signature doesn't check out"

    local folder
    folder=$(prty_folder)
    mkdir -p "$folder" || prty_die "could not make $folder"
    PRTY_TARGET="$folder/PRty.app"
    if [[ -e "$PRTY_TARGET" || -L "$PRTY_TARGET" ]]; then
        local old
        old=$(prty_bundle_id "$PRTY_TARGET" || true)
        [[ "$old" == "$PRTY_ID" || "$old" == "$PRTY_OLD_ID" ]] && [[ ! -L "$PRTY_TARGET" ]] ||
            prty_die "$PRTY_TARGET is another app, which is left alone"
    fi

    # The new copy goes next to the target first, so the swap is two renames in one folder.
    PRTY_STAGE=$(mktemp -d "$folder/.prty-install.XXXXXX") || prty_die "can't write to $folder"
    ditto "$app" "$PRTY_STAGE/PRty.app" || prty_die "could not copy PRty.app to $folder"
    codesign --verify --deep --strict "$PRTY_STAGE/PRty.app" 2>/dev/null || prty_die "the copy's signature doesn't check out"

    if [[ "${PRTY_INSTALL_TEST:-}" != 1 ]]; then
        prty_quit "$PRTY_ID"
        prty_quit "$PRTY_OLD_ID"
    fi
    if [[ -e "$PRTY_TARGET" ]]; then
        mv "$PRTY_TARGET" "$PRTY_STAGE/old.app" || prty_die "could not move the old PRty aside"
    fi
    if ! mv "$PRTY_STAGE/PRty.app" "$PRTY_TARGET"; then
        prty_die "could not move PRty.app into $folder"
    fi
    rm -rf "$PRTY_STAGE"
    PRTY_STAGE=
    prty_say "Installed PRty $new in $folder"
    if [[ "$folder" != /Applications && -e /Applications/PRty.app && -z "${PRTY_APP_DIR:-}" ]]; then
        prty_say "An older PRty is still in /Applications. Move it to the Trash (it may ask for an admin)."
    fi

    if ((opens)); then
        open "$PRTY_TARGET" || prty_say "Could not open $PRTY_TARGET. Open it from your Applications folder."
    fi
    [[ "${PRTY_INSTALL_TEST:-}" == 1 ]] || prty_check_gh
}

prty_install "$@"
