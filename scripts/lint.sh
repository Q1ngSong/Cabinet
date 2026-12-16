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
# Existing errors must be recorded too. Only new findings fail the check.
(cd "$work/project" && swiftlint lint --quiet --no-cache --lenient --write-baseline ../baseline.json . >/dev/null)

mv "$work/project" "$work/base"
mkdir "$work/project"
cp -R Package.swift Sources "$work/project/"
printf 'Checking Package.swift and Sources against %s\n' "$base"
status=0
(cd "$work/project" && swiftlint lint --quiet --no-cache --strict --baseline ../baseline.json .) >"$work/report" || status=$?
# Report paths relative to the repository root.
sed 's|^.*/project/||' "$work/report"
exit "$status"
