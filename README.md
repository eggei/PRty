# PRty

<div align="center">

[![CI](https://github.com/eggei/PRty/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/eggei/PRty/actions/workflows/ci.yml?query=branch%3Amain)
[![Security rules](https://github.com/eggei/PRty/actions/workflows/security.yml/badge.svg?branch=main)](SECURITY.md)
[![License: MIT](https://img.shields.io/github/license/eggei/PRty)](LICENSE)
[![Tested release](https://img.shields.io/github/v/release/eggei/PRty?label=tested%20release)](https://github.com/eggei/PRty/releases/latest)

### All the PRs you should care about, in one place. $\color{orange}\pmb{\textsf{Let's PRty.}}$

![A raccoon in orange and teal](docs/prty.gif)\
<sub>$\color{gray}\textsf{GIF by enayatperak, GIPHY}$</sub>

</div>

No new accounts or tokens. Uses `gh` and the LLM agent CLI you already have.

```sh
curl -fsSL https://raw.githubusercontent.com/eggei/PRty/main/script/install.sh | bash
```

Opens from anywhere with a shortcut.\
Your hands never leave the keyboard.

I couldn't keep up with my PRs in the browser anymore. Every one was a separate tab, with a separate AI chat somewhere else. So I built a single place to see them, talk them through, and start reviewing.

To be clear: this is NOT another AI PR reviewer that serves you delicious slop. You do the reviewing.

It needs macOS 14 or newer. Every rule of what it shows and why is in [docs/rules.md](docs/rules.md).

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/eggei/PRty/main/script/install.sh | bash
```

This downloads the latest release from GitHub and checks its checksum, that the app is PRty, and that its signature holds. Then it quits PRty if it's running, puts PRty.app in `/Applications`, and opens it. If you can't write to `/Applications` (a standard user, say), it uses `~/Applications` instead. The old copy is only replaced once the new one is in place. Add `bash -s -- --version 0.2.0` to install a given release, or `--no-open` to not open it.

The app is signed ad hoc, not with an Apple Developer ID, so Apple doesn't vouch for it: you trust this repository and GitHub. Building from source (below) is the cautious option.

PRty needs GitHub's `gh`, logged in. The script tells you if it's missing (`brew install gh`) or logged out (`gh auth login`). PRty runs one `gh` command, `gh auth token`, keeps the token in memory, and uses it only to read from `api.github.com`. It never writes to GitHub. See [SECURITY.md](SECURITY.md).

If you built PRty before, the bundle ID is now `io.github.eggei.prty` (it was `local.prty`): its settings start fresh once and Open at login has to be turned on again. Your saved list stays.

## Update

A release of PRty looks for a new version once a day, downloads it and checks that it's signed with PRty's own key. Then the list and Settings show **Restart & Install**; nothing is installed before you click it. **Update automatically** in Settings turns the daily check off, and **Check for updates** looks right away. If PRty can't replace itself (a standard user and `/Applications`), Settings says to run the install command again. Builds from source never update themselves. The details are in [docs/rules.md](docs/rules.md#updates).

## Uninstall

```sh
curl -fsSL https://raw.githubusercontent.com/eggei/PRty/main/script/uninstall.sh | bash
```

This quits PRty, turns off its login item, and deletes PRty.app, its saved list, caches and settings, and its permission to control your terminal. It lists what it removes and leaves `gh`, `claude` and your checkouts alone. Add `bash -s -- --keep-data` to keep your saved list and settings, or `--dry-run` to only list what it would remove.

## Build from source

The cautious way to install: read the code and build it yourself. It needs Xcode 16.

```sh
git clone https://github.com/eggei/PRty.git && cd PRty
script/bundle.sh --install  # tests and builds PRty.app, and copies it to /Applications
```

A build from source never updates itself. Pull and build again to update.

## Development

```sh
swift test          # the tests: the rules and, on a Mac, the app
script/check.sh     # those, and what the security rules never allow
script/bundle.sh    # builds the app, after script/check.sh has passed

swift format -i -r Sources Tests Package.swift  # formats the code, which CI checks

git config core.hooksPath script/hooks  # optional: all checks before every push
```

Set `PRTY_HOME` to an empty folder to try the app without touching your saved list.

## Releasing

For the maintainer.

1. Once: `script/release.sh --make-key`. It makes the signing key, keeps the private key in your login Keychain ("PRty release signing key") and prints the line with the public key for `Sources/PRtyCore/UpdateKey.swift`. Commit that line.
2. Back up the key right away: in Keychain Access, copy the password of "PRty release signing key" into your password manager. If the key is lost, no copy of PRty can update any more and everyone has to install again by hand.
3. `script/release.sh 0.2.0 --dry-run` builds through `script/bundle.sh`, which runs `script/check.sh` first, then signs and verifies a release in `.build/dist`. Nothing is signed unless every check and test passed. Without `--dry-run` it then asks, tags `v0.2.0`, and publishes the GitHub release with `PRty.zip`, `PRty.zip.sig` and `PRty.zip.sha256`, all attached before it's published, since a published release can't be changed. Release from `main` as it is on GitHub, with nothing uncommitted. The "tested release" badge at the top shows the newest release.

## License

[MIT License](LICENSE). To report a security problem, or to read the rules PRty keeps, see [SECURITY.md](SECURITY.md).
