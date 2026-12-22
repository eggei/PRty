# Security

## Reporting a vulnerability

Please don't open a public issue for a security problem. Report it privately from this
repository's **Security** tab, under **Report a vulnerability**.
You'll get a reply as soon as possible, and a fix or a plan within a few weeks.

## Security rules

No change to PRty may break these rules, and only the maintainer changes a rule. CI checks
them in two ways. Tests in [`Tests`](Tests) check what the code does, such as where a
request may go. [`script/check-rules.sh`](script/check-rules.sh) fails when the code uses
something on its list of what must never appear. The tests only see the code they call, and the
list only finds what it names, so together they catch common breaks but prove nothing.

1. **Chat never checks out a branch or runs anything from a PR.** It opens your checkout as it is and
   gives Claude the link.
2. **The GitHub token stays in memory and goes only to `api.github.com`.**
3. **It only reads from GitHub, never writes.** Your `gh` login can write to GitHub; PRty only
   uses it to read. To check that in the code: `GitHub.swift` makes every request to the API in one
   function, `send`, as a plain `GET`. The updater in a release makes its requests in one function too,
   `get` in `Updater.swift`, as a plain `GET` without the token. The only `gh` command PRty runs is
   `gh auth token`.
   The first of these finds nothing, the second every place that names `gh`:

   ```sh
   grep -rnE 'httpMethod|httpBody|upload' Sources
   grep -rnw gh Sources
   ```
4. **It contacts only GitHub, and has no analytics.** The API is `api.github.com`, and profile
   pictures come from `*.githubusercontent.com`. A release of PRty also downloads newer releases of
   itself from `github.com` and `*.githubusercontent.com`, without the token, and keeps only what
   is signed with PRty's own key. Your browser and `claude` make their own connections.
5. **No third-party packages.**
6. **It never watches your typing in other apps,** and never asks for Accessibility, Input Monitoring,
   Screen Recording or Full Disk Access.
