#!/bin/sh
# Installs an update of PRty: swaps the installed app for the new one once PRty has quit, opens it,
# and puts the old one back if the new one does not start. PRty runs it from inside its own bundle,
# Contents/Resources/install-update.sh, as
#
#   /bin/sh install-update.sh PID INSTALLED NEW
#
#   PID        the running PRty, which quits right after starting this
#   INSTALLED  the app to replace, such as /Applications/PRty.app
#   NEW        the checked update: <staging>/<x.y.z>/unpacked/PRty.app, where <staging> is the folder
#              PRty downloads updates to, which it deletes every time it starts
#
# The old app waits in <staging>/previous until the new one starts: the new one deletes <staging>,
# and with it the old app. If that has not happened after 30 seconds, the new one did not start,
# so the old one goes back. What happened is written to install-update.log next to <staging>, and its
# last line is one PRty reads at launch, before an app is opened:
#   result: installed|rolled back|refused|failed <x.y.z>
# Nothing of the new app is run but the app itself, opened the way Finder opens it.
#
# --no-open as the first argument skips opening an app, for tests only.
#
# All of it is in functions, so sh has read the whole file before it moves this bundle.

set -u
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
# PRty quitting does not stop it.
trap '' HUP

opens=1
log=
release=

say() {
    [ -n "$log" ] && printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$log" 2>/dev/null
    printf '%s\n' "$*" >&2
}

# finish RESULT: the log's last line, for PRty. Nothing more goes to the log after it.
finish() {
    [ -n "$log" ] && [ -n "$release" ] && printf 'result: %s %s\n' "$1" "$release" >>"$log" 2>/dev/null
    log=
}

refuse() {
    say "Refused, nothing changed: $*"
    finish refused
    exit 2
}

# An absolute path with no empty, . or .. parts, that is not a symbolic link.
plain() {
    case $1 in
        /*) ;;
        *) return 1 ;;
    esac
    case $1/ in
        *//* | */./* | */../*) return 1 ;;
    esac
    [ ! -L "$1" ]
}

# The device a path is on.
device() { stat -f %d "$1"; }

# relocate FROM TO: moves FROM to TO, which must not exist yet. On the same volume it is one rename.
# Otherwise it copies with ditto next to TO, renames the copy into place, and only then removes FROM.
# When it fails, FROM is where it was and TO does not exist.
relocate() {
    from=$1 to=$2 gone=
    if [ -e "$to" ] || [ -L "$to" ]; then
        say "$to is in the way"
        return 1
    fi
    if [ "$(device "$from")" = "$(device "$(dirname "$to")")" ]; then
        # mv into an existing folder would put FROM inside it, so TO was checked above.
        mv "$from" "$to"
        return
    fi
    part=$(mktemp -d "$(dirname "$to")/.prty-update.XXXXXX") || return 1
    if ! ditto "$from" "$part/copy" || ! mv "$part/copy" "$to"; then
        rm -rf "$part"
        return 1
    fi
    rmdir "$part"
    # FROM leaves its place in one rename, so a removal that stops half way leaves nothing at FROM.
    if ! gone=$(mktemp -d "$(dirname "$from")/.prty-update.XXXXXX"); then
        rm -rf "$to"
        return 1
    fi
    if ! mv "$from" "$gone/old"; then
        rm -rf "$to" "$gone"
        return 1
    fi
    rm -rf "$gone" || say "Could not remove $gone"
}

launch() {
    if [ "$opens" = 1 ]; then
        open "$1" || say "open $1 failed"
    else
        say "Not opening $1 (--no-open)"
    fi
}

main() {
    if [ "${1:-}" = --no-open ]; then
        opens=0
        shift
    fi
    [ $# = 3 ] || refuse "expected PID INSTALLED NEW"
    pid=$1 installed=$2 new=$3

    case $pid in
        '' | *[!0-9]*) refuse "the pid is not a number: $pid" ;;
    esac
    [ "$pid" -gt 1 ] || refuse "the pid is not a process of PRty: $pid"
    for app in "$installed" "$new"; do
        case $app in
            *.app) ;;
            *) refuse "not an app: $app" ;;
        esac
        plain "$app" || refuse "not a plain absolute path: $app"
        [ -d "$app" ] || refuse "not a folder: $app"
    done

    # NEW must be <staging>/<x.y.z>/unpacked/PRty.app, and no part of that a symbolic link.
    unpacked=$(dirname "$new")
    version=$(dirname "$unpacked")
    staging=$(dirname "$version")
    [ "$(basename "$new")" = PRty.app ] && [ "$(basename "$unpacked")" = unpacked ] ||
        refuse "the new app is not where updates are unpacked: $new"
    basename "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' ||
        refuse "the new app is not in a version's folder: $new"
    [ "$(basename "$staging")" = updates ] || refuse "the new app is not in the updates folder: $new"
    release=$(basename "$version")
    for dir in "$unpacked" "$version" "$staging"; do
        plain "$dir" && [ -d "$dir" ] || refuse "not a plain folder: $dir"
    done
    case $installed/ in
        "$staging"/*) refuse "the installed app is in the updates folder: $installed" ;;
    esac
    folder=$(dirname "$installed")
    [ -w "$folder" ] && [ -w "$installed" ] || refuse "PRty can't replace itself in $folder"

    log=$(dirname "$staging")/install-update.log
    if [ -L "$log" ]; then log=; fi
    [ -z "$log" ] || : >"$log" 2>/dev/null || log=
    say "Installing $new over $installed"

    previous=$staging/previous
    backup=$previous/$(basename "$installed")
    if [ -e "$previous" ] || [ -L "$previous" ]; then refuse "$previous is in the way"; fi

    # PRty saves its state as it quits.
    waited=0
    while kill -0 "$pid" 2>/dev/null; do
        [ "$waited" -lt 300 ] || refuse "PRty ($pid) did not quit in 30 seconds"
        sleep 0.1
        waited=$((waited + 1))
    done

    mkdir -m 700 "$previous" || refuse "could not make $previous"
    if ! relocate "$installed" "$backup"; then
        rmdir "$previous"
        refuse "could not move $installed aside"
    fi
    if ! relocate "$new" "$installed"; then
        say "Could not move the new app in, putting the old one back"
        if relocate "$backup" "$installed"; then
            finish "rolled back"
        else
            say "Could not put the old app back. It is in $backup"
            finish failed
        fi
        launch "$installed"
        exit 1
    fi
    say "Opening the new app"
    launch "$installed"

    # The new PRty deletes the staging folder as it starts, and the old app with it.
    waited=0
    while [ -e "$backup" ]; do
        if [ "$waited" -ge 300 ]; then
            say "The new app did not start in 30 seconds, putting the old one back"
            failed=$staging/failed
            if [ -e "$failed" ] || [ -L "$failed" ] || ! mkdir -m 700 "$failed" ||
                ! relocate "$installed" "$failed/$(basename "$installed")"; then
                say "Could not move the new app aside. The old one is in $backup"
                finish failed
                exit 1
            fi
            if ! relocate "$backup" "$installed"; then
                say "Could not put the old app back, opening the new one again"
                relocate "$failed/$(basename "$installed")" "$installed" ||
                    say "Could not put the new app back either. It is in $failed"
                finish failed
                launch "$installed"
                exit 1
            fi
            say "Back to the old app"
            finish "rolled back"
            launch "$installed"
            exit 1
        fi
        sleep 0.1
        waited=$((waited + 1))
    done
    say "Installed"
    finish installed
}

main "$@"
exit
