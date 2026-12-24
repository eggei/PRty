<div align="center">
  
### All the PRs you should care about, in one place. 
### $\color{orange}{\textsf{Let's PRty.}}$

![A raccoon in orange and teal](docs/prty.gif)\
<sub>$\color{gray}\textsf{GIF by enayatperak, GIPHY}$</sub>

</div>

# What is PRty?
[![CI](https://github.com/eggei/PRty/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/eggei/PRty/actions/workflows/ci.yml?query=branch%3Amain)
[![Security rules](https://github.com/eggei/PRty/actions/workflows/security.yml/badge.svg?branch=main)](SECURITY.md)
[![License: MIT](https://img.shields.io/github/license/eggei/PRty)](LICENSE)

I couldn't keep up with my PRs in the browser anymore. Every one was a separate tab, with a separate AI chat somewhere else. So I built a single place to see them, talk them through, and start reviewing.

To be clear: this is NOT another AI PR reviewer that serves you delicious slop. You do the reviewing.

---

No new accounts or tokens. Uses `gh` and the LLM agent CLI you already have.

```sh
script/bundle.sh --install  # tests and builds PRty.app, and copies it to /Applications
```

Opens from anywhere with a shortcut.\
Your hands never leave the keyboard.


It needs macOS 14 and Xcode 16 to build. Every rule of what it shows and why is in [docs/rules.md](docs/rules.md).

## Development

```sh
swift test          # the tests: the rules and, on a Mac, the app
script/check.sh     # those, and what the security rules never allow
script/bundle.sh    # builds the app, after script/check.sh has passed

swift format -i -r Sources Tests Package.swift  # formats the code, which CI checks

git config core.hooksPath script/hooks  # optional: all checks before every push
```

Set `PRTY_HOME` to an empty folder to try the app without touching your saved list.

The bundle ID is now `io.github.eggei.prty` (it was `local.prty`). If you built PRty before, quit it before you install this one: its settings start fresh once and Open at login has to be turned on again. Your saved list stays.

## License

[MIT License](LICENSE). To report a security problem, or to read the rules PRty keeps, see [SECURITY.md](SECURITY.md).
