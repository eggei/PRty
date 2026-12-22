#!/usr/bin/env bash
# Removes PRty and everything it keeps on this Mac:
#
#   curl -fsSL https://raw.githubusercontent.com/eggei/PRty/main/script/uninstall.sh | bash
#
# It quits PRty, turns off its login item, deletes PRty.app from /Applications and ~/Applications (only an
# app with PRty's bundle ID), its saved list, caches and settings, and resets its permission to control your
# terminal. It lists what it removes and asks nothing. It never touches gh, claude, your checkouts or any
# other app. Running it again is harmless.
#
# Options, after `bash -s --` when piped:
#   --keep-data   keep the saved list (~/Library/Application Support/PRty) and the settings
#   --dry-run     only list what would be removed
#
# For tests only:
#   PRTY_APP_DIR=<folder>   look for PRty.app only in that folder
#   PRTY_UNINSTALL_TEST=1   don't quit PRty, don't touch its login item, settings or permissions (none of
#                           those follow HOME), only delete files
#
# Everything is in functions, and the last line calls them: a download that stops half way runs nothing.

PRTY_ID=io.github.eggei.prty
# Builds from source before the bundle ID changed.
PRTY_OLD_ID=local.prty
PRTY_DRY=0
PRTY_TEST=0
PRTY_KNOWN=()
PRTY_REMOVED=0

prty_say() { printf '%s\n' "$*"; }
prty_die() {
    printf 'uninstall: %s\n' "$*" >&2
    exit 1
}

prty_bundle_id() { plutil -extract CFBundleIdentifier raw -o - "$1/Contents/Info.plist" 2>/dev/null; }
prty_running() { [[ "$(osascript -e "application id \"$1\" is running" 2>/dev/null)" == true ]]; }

prty_quit() {
    prty_running "$1" || return 0
    if ((PRTY_DRY)); then
        prty_say "Would quit PRty"
        return
    fi
    prty_say "Quitting PRty"
    osascript -e "if application id \"$1\" is running then tell application id \"$1\" to quit" >/dev/null 2>&1
    local waited=0
    while prty_running "$1"; do
        ((waited < 30)) || prty_die "PRty didn't quit. Quit it, then run this again."
        sleep 0.5
        waited=$((waited + 1))
    done
}

# prty_remove PATH: deletes PATH, which must be exactly one of the known paths.
prty_remove() {
    local path=$1 known found=0
    for known in "${PRTY_KNOWN[@]}"; do
        [[ "$path" == "$known" ]] && found=1
    done
    ((found)) || prty_die "refusing to delete $path, which is not one of PRty's"
    [[ -e "$path" || -L "$path" ]] || return 0
    if ((PRTY_DRY)); then
        prty_say "Would remove $path"
    else
        rm -rf -- "$path" || prty_die "could not remove $path"
        prty_say "Removed $path"
    fi
    PRTY_REMOVED=1
}

prty_uninstall() {
    set -euo pipefail
    local keep=0
    while (($#)); do
        case $1 in
            --keep-data) keep=1 ;;
            --dry-run) PRTY_DRY=1 ;;
            *) prty_die "unknown option $1 (there are --keep-data and --dry-run)" ;;
        esac
        shift
    done
    [[ "${PRTY_UNINSTALL_TEST:-}" == 1 ]] && PRTY_TEST=1
    [[ "$(uname -s)" == Darwin ]] || prty_die "PRty runs only on macOS"
    [[ -n "${HOME:-}" && "$HOME" == /* && "$HOME" != / && "$HOME/" != *//* && "$HOME/" != */../* &&
        "$HOME/" != */./* && -d "$HOME" ]] || prty_die "HOME is not a plain absolute path to a folder: ${HOME:-}"

    local folders=(/Applications "$HOME/Applications")
    if [[ -n "${PRTY_APP_DIR:-}" ]]; then
        [[ "$PRTY_APP_DIR" == /* && "$PRTY_APP_DIR" != / ]] || prty_die "PRTY_APP_DIR is not an absolute path"
        folders=("$PRTY_APP_DIR")
    fi
    local library="$HOME/Library"
    local data=("$library/Caches/prty" "$library/Caches/$PRTY_ID" "$library/HTTPStorages/$PRTY_ID"
        "$library/HTTPStorages/$PRTY_ID.binarycookies")
    ((keep)) || data=("$library/Application Support/PRty" "${data[@]}")

    # PRty's apps: a PRty.app in those folders with PRty's bundle ID, now or from before it changed.
    local apps=() folder app id
    for folder in "${folders[@]}"; do
        app="$folder/PRty.app"
        [[ -d "$app" && ! -L "$app" ]] || continue
        id=$(prty_bundle_id "$app" || true)
        if [[ "$id" == "$PRTY_ID" || "$id" == "$PRTY_OLD_ID" ]]; then
            apps+=("$app")
        else
            prty_say "Leaving $app alone: it is another app (${id:-no bundle ID})"
        fi
    done
    PRTY_KNOWN=(${apps[@]+"${apps[@]}"} "${data[@]}")

    if ((PRTY_TEST)); then
        prty_say "Test: not quitting PRty, not touching its login item, settings or permissions"
    else
        prty_quit "$PRTY_ID"
        prty_quit "$PRTY_OLD_ID"
    fi

    # Only the app can turn off its own login item. Older builds don't know --forget-login and would just
    # start, so it runs only where Info.plist says the app knows it.
    local forgot=0 binary
    for app in ${apps[@]+"${apps[@]}"}; do
        binary="$app/Contents/MacOS/prty"
        [[ "$(prty_bundle_id "$app")" == "$PRTY_ID" && -x "$binary" && ! -L "$binary" ]] || continue
        [[ "$(plutil -extract PRtyForgetLogin raw -o - "$app/Contents/Info.plist" 2>/dev/null)" == true ]] || continue
        if ((PRTY_TEST)); then
            prty_say "Test: $app knows --forget-login, not running it"
            forgot=1
        elif ((PRTY_DRY)); then
            prty_say "Would turn off PRty's login item"
            forgot=1
        elif "$binary" --forget-login; then
            prty_say "Turned off PRty's login item"
            forgot=1
        fi
        break
    done

    for app in ${apps[@]+"${apps[@]}"} "${data[@]}"; do
        prty_remove "$app"
    done

    if ((!PRTY_TEST)); then
        if ((!keep)) && defaults read "$PRTY_ID" >/dev/null 2>&1; then
            if ((PRTY_DRY)); then
                prty_say "Would remove PRty's settings (defaults delete $PRTY_ID)"
            else
                defaults delete "$PRTY_ID" >/dev/null 2>&1 && prty_say "Removed PRty's settings"
            fi
            PRTY_REMOVED=1
        fi
        if ((PRTY_DRY)); then
            prty_say "Would reset PRty's permission to control your terminal"
        elif tccutil reset AppleEvents "$PRTY_ID" >/dev/null 2>&1; then
            prty_say "Reset PRty's permission to control your terminal"
        fi
    fi

    ((PRTY_REMOVED)) || prty_say "Nothing of PRty was left to remove."
    if ((!forgot)); then
        prty_say "If PRty is still in System Settings → General → Login Items, remove it there."
    fi
    ((!keep)) || prty_say "Kept your saved list and settings (--keep-data)."
}

prty_uninstall "$@"
