#!/bin/sh
set -eu

# actool emits both the layered catalog and an ICNS for earlier macOS releases.
output=$1
xcrun actool Resources/BetterStats.icon \
    --compile "$output" --platform macosx --target-device mac \
    --minimum-deployment-target 12.0 --app-icon BetterStats \
    --output-partial-info-plist ".build/icon-info.plist"
test -s "$output/Assets.car"
test -s "$output/BetterStats.icns"
