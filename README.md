# PRty

A small Mac app that shows how many pull requests wait on you, at the notch of a MacBook or as an icon in the menu bar. When something new arrives, the notch glows.

```sh
script/bundle.sh --install  # build "PRty.app" and copy it to /Applications
```

It needs macOS 14, Xcode 16 to build it, and `gh`, logged in. To chat about a PR you also need the `claude` CLI.

- **Reviews**, the first tab, lists PRs that ask for you by name, with stacks kept together. Re-review requests, comments on PRs you reviewed, and mentions are on top. Commits never notify.
- Opening a comment or a mention goes right to it on GitHub and takes it off the list.
- **Mine**, the second tab, lists your own open PRs and where each stands. New reviews, comments, failed checks and conflicts are on top.
- Both tabs sort PRs by repository. Click a repository to fold it. The number next to a stack opens it on GitHub.
- Right-click a row, or press `⌘.`, to see what you can do with it. **Chat** opens your terminal in your checkout of the repository, where `claude` gets the link of the PR and the number of its stack and waits for your question. Later it goes on with the same chat. **Snooze** puts a review away for 24 hours, and **Clear** takes in the news of a row without opening it.
- Drag the list by its header to move it. The pin, or `⌘P`, keeps it open and in its place, also after a restart, until you click the x at the top right.
- `⌃⌥⌘P` opens the list from any app, or goes to a pinned one. `⌘1` and `⌘2` switch tabs, the arrow keys or `J` and `K` move, `↵` opens, `⌘↵` chats, `⌘C` copies the link, `⌘⌫` snoozes, `⌫` clears, `esc` or `⌘W` closes. `⇧↑` `⇧↓`, `⌘→` `⌘←` or `⌘`-click select several PRs of one repository, to open, copy, snooze or clear them together, or chat about them in one chat. `?` shows all keys.
- It opens at login. Its settings turn that off, move the count from the notch to the menu bar, and change the shortcut, the chat command, the terminal, the checkouts chats start in, and how long a snooze lasts. The red **Quit** button closes the app.

It asks GitHub every 30 seconds, or up to every 5 minutes as set in Settings, through REST, so it doesn't use the GraphQL points `gh pr` and other tools need. The last list is kept in `~/Library/Application Support/PRty`. [docs/rules.md](docs/rules.md) has every rule.

## Development

```sh
swift test               # the rules in Sources/PRtyCore
script/check-rules.sh    # what the security rules never allow
script/bundle.sh         # build .build/PRty.app
```

CI (`.github/workflows/ci.yml`) runs the tests and the rules check on Linux. The app itself needs macOS.

Set `PRTY_HOME` to an empty folder to try the app without touching your saved list. `prty --pictures folder` draws every state with made-up PRs into PNG files.

## License

PRty is licensed under the [Apache License, Version 2.0](LICENSE). See [NOTICE](NOTICE).

To report a security problem, or to read the rules PRty keeps to protect you, see [SECURITY.md](SECURITY.md).
