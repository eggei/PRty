#!/usr/bin/env bash
# What has to pass before PRty is built: the security rules, and every test, also those of the app itself.
# script/bundle.sh runs it first, so nothing is built, installed or released without it.
# The tests of the app need macOS, so CI, which runs on Linux, does not have them.
set -euo pipefail

cd "$(dirname "$0")/.."
script/check-rules.sh
swift test --quiet
