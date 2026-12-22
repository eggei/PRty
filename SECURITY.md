# Security

## Reporting a vulnerability

Please don't open a public issue for a security problem. Report it privately from this
repository's **Security** tab, under **Report a vulnerability**.
You'll get a reply as soon as possible, and a fix or a plan within a few weeks.

## Security rules

No change to PRty may break these rules, and only the maintainer changes a rule. They are checked
in two ways. Tests in [`Tests`](Tests) check what the code does, such as where a request may go.
[`script/check-rules.sh`](script/check-rules.sh) fails when the code uses something on its list of
what must never appear. Both have to pass on a Mac before PRty is built or released. CI runs them on
every change too, but without the tests of the app itself, which need a Mac. The tests only see the
code they call, and the list only finds what it names, so together they catch common breaks but
prove nothing.

1. **Chat never checks out a branch or runs anything from a PR.** It opens your checkout as it is and
   gives your chat command the link.
2. **The GitHub token stays in memory and goes only to `api.github.com`.** Its requests follow a
   redirect only to `api.github.com`.
3. **It only reads from GitHub, never writes.** Your `gh` login can write to GitHub; PRty only
   uses it to read. To check that in the code: `GitHub.swift` makes every request to the API in one
   function, `send`, as a plain `GET`, and the only `gh` command PRty runs is `gh auth token`.
   The first of these finds nothing, the second every place that names `gh`:

   ```sh
   grep -rnE 'httpMethod|httpBody|upload' Sources
   grep -rnw gh Sources
   ```
4. **It contacts only GitHub, and has no analytics.** The API is `api.github.com`, and profile
   pictures come from `*.githubusercontent.com`. A redirect for a picture is followed only to there,
   and pictures stay in memory. Your browser and your chat command make their own connections.
5. **No third-party packages.**
6. **It never watches your typing in other apps,** and never asks for Accessibility, Input Monitoring,
   Screen Recording or Full Disk Access.
7. **The app is signed with the hardened runtime and asks for no special permissions (no
   entitlements).** `script/bundle.sh` signs it so other programs can't load their code into it, and
   `script/check-rules.sh` fails if it is signed with entitlements or a file of them is added. To check:
   the first shows `runtime` in its flags, such as `flags=0x10002(adhoc,runtime)`, and the second shows
   only the `Executable=` line, with no entitlements after it:

   ```sh
   codesign -dv /Applications/PRty.app
   codesign -d --entitlements - /Applications/PRty.app
   ```
8. **GitHub text is never run as a command, and only `https://github.com` links open.** A title or a
   comment never goes into a command. Chat gives your chat command its first message, the links and a
   stack number only as variables, `"$PRTY_PROMPT"` and `"$PRTY_URL"`, which PRty quotes itself. The
   tests try text such as `$(touch ran)` in `sh`, `bash`, `zsh` and, if it is installed, `fish`.
   Every link PRty opens goes through one check, `isGitHubPage`, in one place, `Browser.swift`:
   `https`, the host `github.com` and nothing else, no name or password before it, and no other port.
   A link that fails it does not open, and the list says so.
9. **It never scripts or controls other apps.** Your terminal opens the chat the normal way, with its
   own questions. PRty hands it the chat's script as Finder would, and only brings it to the front.
   `script/check-rules.sh` fails on `osascript`, AppleScript and Apple events in the code, and without
   the entitlement for Apple events (rule 7) macOS would refuse them anyway.
