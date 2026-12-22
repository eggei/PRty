#!/usr/bin/env bash
# Fails when PRty's code has something its security rules in SECURITY.md never allow. The
# tests in Tests check what the code does; this is only a list of what must never appear.
# Plain grep, so it runs on macOS and Linux with nothing installed: script/check-rules.sh
cd "$(dirname "$0")/.." || exit 1
root=$PWD
code="Sources Package.swift" failed=0

# The formatter puts the parts of a long call on lines of their own. Search a copy where each call is
# on its first line again, with empty lines after it so that the line numbers stay right.
# A list, and a closure that ended, are no part of the call that comes next.
[ ! -e Package.resolved ] || resolved=Package.resolved
copy=$(mktemp -d) || exit 1
trap 'rm -rf "$copy"' EXIT
# shellcheck disable=SC2086 # $code is a list, so it must be split.
find $code -name '*.swift' >"$copy/files" || exit 1
while IFS= read -r file; do
  mkdir -p "$copy/$(dirname "$file")" && awk '
    function flush() { if (open) { print text; while (gaps-- > 0) print "" } open = 0 }
    { line = $0
      if (open) { sub(/^[ \t]+/, "", line); text = text " " line; gaps++ } else { text = line; gaps = 0; open = 1 }
      if ($0 ~ /^[ \t]*\/\// || $0 !~ /[(\[,][ \t]*$/ || $0 ~ /(= \[|},)[ \t]*$/) flush() }
    END { flush() }' "$file" >"$copy/$file" || exit 1
done <"$copy/files"
cd "$copy" || exit 1

# report RULE REASON FOUND: prints the rule that is broken and where.
# shellcheck disable=SC2001 # sed indents every line, which ${variable//} cannot.
report() { printf 'Rule %s is broken: %s\n%s\n' "$1" "$2" "$(sed 's/^/  /' <<<"$3")"; failed=1; }
# never RULE REASON PATTERN [FILES]: the rule is broken where PATTERN (grep -E) is in the Swift code.
# shellcheck disable=SC2086 # FILES and $code are lists, so they must be split.
never() { local found; found=$(grep -rnHE --include='*.swift' -e "$3" ${4:-$code}); [ $? = 1 ] || report "$1" "$2" "$found"; }

# Rule 1: Chat never checks out a branch or runs anything from a PR.
changes='checkout|switch|fetch|pull|reset|restore|clone|worktree|merge|rebase|stash|clean|apply|am|cherry-pick|submodule'
never 1 "git is asked to change a checkout" "(^|[^[:alnum:]])git([^[:alnum:]].*\"|( [^\"]*)? )($changes)([^[:alnum:]-]|$)"
never 1 "the code of a PR is fetched" 'pr"?,? +"?checkout|refs/pull|pull/[^ ]*/head'

# Rule 2: the GitHub token stays in memory and goes only to api.github.com.
never 2 "a secret in the keychain, or a token for other programs" 'SecItem|SecKeychain|kSecClass|GH_TOKEN|GITHUB_TOKEN'
never 2 "the code that holds the token logs or saves something" 'print\(|NSLog|os_log|Logger|UserDefaults|\.write\(|createFile|forWriting' \
  "Sources/PRty/GitHub.swift Sources/PRtyCore/Requests.swift"

# Rule 3: it only reads from GitHub, never writes.
never 3 "a request that is not a plain GET" 'httpMethod|httpBody|[uU]pload|webSocket|"(POST|PUT|PATCH|DELETE)"'
never 3 "gh is asked for more than the token" '(^|[^[:alnum:]])gh[^[:alnum:]]+(api|pr|issue|repo|release|gist|workflow|label|secret)([^[:alnum:]]|$)'

# Rule 4: it contacts only GitHub, and has no analytics.
never 4 "another way to reach the network" \
  'NWConnection|NWListener|NWBrowser|NSURLConnection|CFSocket|CFStream|CFHTTP|getaddrinfo|[^[:alnum:]_.]socket\(|WebView|AsyncImage|SFSafari'
never 4 "a session that keeps answers on disk, or follows a redirect anywhere" \
  'URLSession\.shared|URLSessionConfiguration\.(default|background)|URLCache\.shared|URLSession\(configuration:[^,]*\)'
never 4 "analytics or crash reports" 'Analytics|Telemetry|Crashlytics|Sentry|Mixpanel|Amplitude|PostHog|Firebase'
found=$(grep -rnoHE --include='*.swift' '[a-z]+://[^/"\\ ]+' Sources | grep -vE '://(api\.)?github\.com$')
[ -z "$found" ] || report 4 "an address that is not GitHub's" "$found"

# Rule 5: no third-party packages.
never 5 "Package.swift takes in a package, a binary or flags of its own" '\.package\(|binaryTarget|unsafeFlags'
[ -z "${resolved:-}" ] || report 5 "there is a list of downloaded packages" "$resolved"

# Rule 6: it never watches your typing in other apps, and never asks for Accessibility, Input
# Monitoring, Screen Recording or Full Disk Access.
never 6 "keys typed in other apps are read" \
  'addGlobalMonitorForEvents.*(key|flagsChanged|\.any)|EventTap|tapCreate|IOHID|ListenEventAccess|keyState\(|GetKeys\('
never 6 "other apps are controlled, which needs Accessibility" 'AXIsProcessTrusted|AXUIElement|AXObserver|kAXTrusted|PostEventAccess|System Events'
never 6 "the screen is captured, which needs Screen Recording" \
  'ScreenCaptureKit|SCStream|SCShareable|SCScreenshot|CGWindowListCreateImage|CGDisplayCreateImage|CGDisplayStream|ScreenCaptureAccess'
never 6 "a privacy setting is opened or read" 'Privacy_|com\.apple\.TCC|TCC\.db|x-apple\.systempreferences'

# Rule 7: the app is signed with the hardened runtime, and its one entitlement lets Chat control your terminal.
# These are scripts, not in the copy.
signs=$(grep -nE '(^|[^[:alnum:]])codesign .*(--sign|-s) ' "$root/script/bundle.sh")
[ -n "$signs" ] || report 7 "script/bundle.sh does not sign the app" script/bundle.sh
found=$(grep -vE -- '--options[ =]runtime' <<<"$signs")
[ -z "$found" ] || report 7 "the app is signed without the hardened runtime" "$found"
found=$(cd "$root" && grep -rnHE --exclude=check-rules.sh -- '--entitlements' script | grep -vE -- '--entitlements script/PRty\.entitlements( |$)')
[ -z "$found" ] || report 7 "the app is signed with entitlements from another file" "$found"
# Not in hidden folders, such as .build, or other checkouts in .claude/worktrees.
entitlements=$(cd "$root" && find . -name '.?*' -prune -o -name '*.entitlements' -print)
found=$(grep -vxF ./script/PRty.entitlements <<<"$entitlements")
[ -z "$found" ] || report 7 "there is another file of entitlements" "$found"
if [ -e "$root/script/PRty.entitlements" ]; then
  found=$(cd "$root" && grep -nHE 'com\.apple\.security\.(cs\.|get-task-allow)' script/PRty.entitlements)
  [ -z "$found" ] || report 7 "an entitlement lets other programs in" "$found"
  found=$(cd "$root" && grep -noHE '<key>[^<]*</key>' script/PRty.entitlements |
    grep -vF '<key>com.apple.security.automation.apple-events</key>')
  [ -z "$found" ] || report 7 "an entitlement other than the one for Apple events" "$found"
fi

# Rule 8: GitHub text is never run as a command, and only https://github.com links open.
# Browser.swift checks each link before it opens it. Terminal.swift opens the chat's own script.
found=$(grep -rnHE --include='*.swift' \
  'NSWorkspace\.shared\.open([^[:alnum:]]|$)|NSWorkspace(\.shared)?([^.[:alnum:]]|$)|openURL|OpenURLAction|(^|[^[:alnum:]])Link\(|LSOpen|/usr/bin/open' Sources |
  grep -v '^Sources/PRty/Browser\.swift:' | grep -vF 'NSWorkspace.shared.open([script], withApplicationAt: app,')
[ -z "$found" ] || report 8 "a link can open without the check in Browser.swift" "$found"

# Rule 9: Chat controls your terminal with AppleScript only to select a chat's tab, or to open a chat in Ghostty.
# Terminal.swift runs the AppleScript, and TerminalScript.swift writes it: no other code does either. AppleScript
# does not mind capitals.
# shellcheck disable=SC2086 # $code is a list, so it must be split.
only() { local found; found=$(grep -rnHiE --include='*.swift' -e "$3" $code | grep -v "^${4//./\\.}:"); [ -z "$found" ] || report "$1" "$2" "$found"; }
only 9 "another app is scripted or sent Apple events outside Terminal.swift" \
  'osascript|NSAppleScript|OSAScript|NSAppleEventDescriptor|AESend|ScriptingBridge|SBApplication' Sources/PRty/Terminal.swift
only 9 "AppleScript is written outside TerminalScript.swift" 'tell +application' Sources/PRtyCore/TerminalScript.swift
only 9 "a terminal is told to type or run something" \
  'do +script|write +text|input +text|keystroke|key +code|do +shell +script|System +Events' -
[ "$failed" = 0 ] || { echo "See the rules of PRty in SECURITY.md."; exit 1; }
echo "The code keeps the security rules."
