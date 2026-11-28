#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
output=Resources/CompiledIcon
stage=$(mktemp -d "${TMPDIR:-/tmp}/better-stats-icon.XXXXXX")
trap 'rm -rf "$stage"' EXIT

# actool emits both the layered catalog and an ICNS for earlier macOS releases.
xcrun actool Resources/BetterStats.icon \
    --compile "$stage" --platform macosx --target-device mac \
    --minimum-deployment-target 12.0 --app-icon BetterStats \
    --output-partial-info-plist "$stage/icon-info.plist"
test -s "$stage/Assets.car"
test -s "$stage/BetterStats.icns"
mkdir -p "$output"
cp "$stage/Assets.car" "$stage/BetterStats.icns" "$output/"
