# PRty

`docs/rules.md` says what PRty does and why. Keep it right with every change.

## Accessibility

Every change to PRty has to keep its accessibility at the level it has now. That is part of the change, not something for later.

- Before you start, read "Accessibility" in `docs/rules.md`.
- Before you are done, go through its list "Before a change is done", and make what the change needs: names and spoken lines for VoiceOver, keys, contrast, Reduce Motion, Increase Contrast, and all four text sizes with nothing cut off.
- If a change cannot keep that level, stop and ask before you go on.
- Tests cannot hear VoiceOver. Say in the PR what has to be tried with it, step by step.

## Security

No change may break a rule in `SECURITY.md`. Only the maintainer changes a rule.

## Checks

```sh
swift format -i -r Sources Tests Package.swift
script/check.sh
```

Never open windows or menus on the screen to test. `swift run prty --pictures folder` draws every state into files, with made-up PRs.
