#!/bin/zsh
# Builds dist/Toplight.app. Set SIGN_ID to a signing identity to keep
# the Automation permission across rebuilds; the default is ad hoc signing.
set -euo pipefail
cd "${0:A:h}"
swift build -c release
app="dist/Toplight.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
cp "$(swift build -c release --show-bin-path)/Toplight" "$app/Contents/MacOS/Toplight"
ditto Resources "$app/Contents/Resources"
codesign --force --sign "${SIGN_ID:--}" "$app"
echo "$PWD/$app"
