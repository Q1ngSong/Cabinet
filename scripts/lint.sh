#!/bin/sh
# Compare both snapshots with the same SwiftLint version and relative paths.
set -eu
cd "$(dirname "$0")/.."
base=$(git merge-base HEAD -- "${1:-develop}")
if [ -d /Library/Developer/CommandLineTools ] && [ "$(xcode-select -p)" = /Library/Developer/CommandLineTools ]; then
    export XCODE_DEFAULT_TOOLCHAIN_OVERRIDE="${XCODE_DEFAULT_TOOLCHAIN_OVERRIDE:-/Library/Developer/CommandLineTools}"
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git archive --format=tar -o "$work/base.tar" "$base" -- Package.swift Sources
mkdir "$work/project"
tar -xf "$work/base.tar" -C "$work/project"
# Capture both snapshots at the same path, including existing errors.
snapshot() {
    (cd "$work/project" && swiftlint lint --quiet --no-cache "$1" --write-baseline "$2" . >/dev/null)
}
snapshot --lenient ../previous.json

mv "$work/project" "$work/base"
mkdir "$work/project"
cp -R Package.swift Sources "$work/project/"
printf 'Checking Package.swift and Sources against %s\n' "$base"
status=0
snapshot --strict ../current.json || status=$?
# SwiftLint returns 2 for violations. Propagate tool failures unchanged.
if [ "$status" -ne 2 ]; then exit "$status"; fi
python3 scripts/lint_baseline.py "$work/previous.json" "$work/current.json"
