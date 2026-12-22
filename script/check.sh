#!/usr/bin/env bash
# What has to pass before PRty is built: the security rules, and every test, also those of the app itself.
# script/bundle.sh runs it first, so nothing is built, installed or released without it.
# The tests of the app need macOS, so CI, which runs on Linux, does not have them.
set -euo pipefail

cd "$(dirname "$0")/.."
script/check-rules.sh

log=$(mktemp)
trap 'rm -f "$log"' EXIT

# Swift's own output is long, also when all is well, so it is shown only after a failure.
echo "Building the tests..."
if ! swift build --build-tests >"$log" 2>&1; then
  # Without the progress and the compiler's own command, which is pages long.
  grep -vE '^\[[^]]*[0-9]\]|^\[Planning|swift-frontend -frontend|^Failed frontend command' "$log" >&2 || true
  echo "The tests or the app do not compile, see above." >&2
  exit 1
fi
echo "Running the tests..."
if ! swift test --skip-build --quiet >"$log" 2>&1; then
  # PRty has no tests of the older XCTest, which reports its zero tests as passed.
  grep -vE "^(◇|↳)|^Test Suite '|Executed 0 tests" "$log" >&2 || true
  echo "The tests failed, see above." >&2
  exit 1
fi
# The app and PRtyCore report their tests apart.
passed=$(sed -nE 's/.*Test run with ([0-9]+) tests? .*passed.*/\1/p' "$log" | awk '{ sum += $1 } END { print sum + 0 }')
echo "All $passed tests passed."
