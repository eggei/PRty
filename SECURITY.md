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
7. **The app is signed with the hardened runtime, so other programs can't load their code into it.
   Its one entitlement lets Chat control your terminal (rule 9).** `script/bundle.sh` signs it, and
   `script/check-rules.sh` fails if it is signed without the hardened runtime, or with any
   entitlement but `com.apple.security.automation.apple-events`. To check: the first shows `runtime`
   in its flags, such as `flags=0x10002(adhoc,runtime)`, and the second lists only
   `com.apple.security.automation.apple-events`:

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
9. **Chat uses AppleScript to control your terminal, for two things only.** If you use Terminal,
   iTerm or Ghostty, macOS asks you once, the first time PRty needs it, whether PRty may control it.
   - To bring back a chat that is still open, PRty asks the terminal to select the tab whose terminal
     device (tty) is the chat's. Other terminals are sent nothing: they are only brought to the front.
   - When Ghostty is your terminal in Settings, PRty opens a new chat by asking Ghostty to run the
     chat's script in a new tab. Opened the usual way, Ghostty asks "Allow Ghostty to execute…?"
     before every chat. Asked by AppleScript, it doesn't ask. PRty skips that question on purpose:
     the script is one PRty has just written to its own folder, `~/Library/Caches/prty/chats`, which
     PRty creates so that only you can read it, and you can read the script there.

   **Why:** without it, Resume can't find the right tab, and Ghostty asks before every chat.

   **The risk:** this permission lets PRty do anything in that terminal that you could, including
   running commands. PRty's code uses it only for the two things above. `TerminalScript.swift` writes
   the AppleScript, and its tests check that it only selects a tab or opens the chat's script, with the
   tty and the path quoted. `Terminal.swift` runs it. `script/check-rules.sh` fails if other code runs
   `osascript` or sends Apple events, if other code writes `tell application`, and on AppleScript that
   types into a terminal or runs something. Rule 7 stops other programs from loading their code into
   PRty to borrow the permission. The realistic risk is a tampered copy of PRty: it could run commands
   in your terminal, with whatever access you gave the terminal, such as Full Disk Access. A tampered
   copy could already run commands as you without this permission, so what it adds is the terminal's
   extra access. The same is true of another program running as you: it could change the chat's script
   before Ghostty runs it. Build PRty from this repository, and check that it is signed as rule 7 says.

   **To turn it off:** System Settings → Privacy & Security → Automation → PRty, one switch for each
   terminal. Chats then open the usual way, so Ghostty asks again, and Resume only brings the
   terminal to the front.
