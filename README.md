# PRty

### $\color{orange}\textit{Your PRs, all in one place. Let's PRty.}$

I built PRty because I got bored of managing PRs in my browser, where I can't keep a fluid list of them. Now they live at the notch of my Mac: a number, a glow when something new comes in, and a list I can sort, fold, snooze and chat about. Let's PRty.

## Run

```sh
script/bundle.sh --install  # build PRty.app and copy it to /Applications
```

You need macOS 14, Xcode 16 to build it, and `gh`, logged in. To chat about a PR you also need the `claude` CLI.

## What it does

- **Reviews** lists the PRs that ask for you. Re-review requests, comments and mentions go on top. Commits never bother you.
- **Mine** lists your own open PRs, with new reviews, comments, failed checks and conflicts on top.
- **Chat** opens your terminal in the PR's checkout, with `claude` ready to talk about it.
- Snooze a review, clear the news, pin the list, select a few PRs at once. `⌃⌥⌘P` opens it from any app, and `?` shows every key.

It checks GitHub every 30 seconds through REST, so it leaves the GraphQL points `gh pr` needs alone. Every rule is in [docs/rules.md](docs/rules.md).

## Development

```sh
swift test               # the rules in Sources/PRtyCore
script/check-rules.sh    # what the security rules never allow
```

Set `PRTY_HOME` to an empty folder to try the app without touching your saved list.

## License

[Apache License 2.0](LICENSE). See [NOTICE](NOTICE). To report a security problem, or to read the rules PRty keeps, see [SECURITY.md](SECURITY.md).
