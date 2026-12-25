#!/bin/zsh
# Builds Toplight from source and installs it.
#   ./install.sh               install into ~/Applications (or replace the installed copy), then open it
#   ./install.sh --update      fetch the latest version from GitHub, then install it
#   ./install.sh --uninstall   move the app to the Trash
# INSTALL_DIR picks another folder; NO_LAUNCH=1 installs without opening.
set -euo pipefail
cd "${0:A:h}"

name="Toplight.app"
dest="${INSTALL_DIR:-$HOME/Applications}"
app="$dest/$name"

fail() { print -u2 "Error: $1"; exit 1; }

quit_app() {
    pkill -x Toplight || return 0
    for _ in {1..20}; do pgrep -x Toplight >/dev/null || return 0; sleep 0.1; done
    fail "Toplight is still running. Quit it and try again."
}

trash() {
    [[ -d "$1" ]] || return 0
    mkdir -p "$HOME/.Trash"
    mv "$1" "$HOME/.Trash/Toplight $(date +%Y%m%d-%H%M%S)-$$.app"
}

case "${1:-}" in
    "") ;;
    --update)
        git rev-parse --git-dir >/dev/null 2>&1 || fail "This folder is not a git clone, so it cannot be updated."
        # Fast-forward only: local changes are never overwritten.
        git pull --ff-only || fail "Could not update. Check your connection and any local changes."
        exec ./install.sh ;;
    --uninstall)
        [[ -d "$app" ]] || fail "$app not found."
        quit_app
        trash "$app"
        print "Uninstalled. The app is in the Trash; your settings are kept."
        exit 0 ;;
    *) fail "Unknown option: $1" ;;
esac

[[ "$(uname)" == Darwin ]] || fail "Toplight only runs on macOS."
major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 15 )) || fail "macOS 15 or later is required."
xcode-select -p >/dev/null 2>&1 || fail "Install Apple's developer tools first: xcode-select --install"
swift_major="$(xcrun swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9]+).*/\1/p' | head -1)"
(( ${swift_major:-0} >= 6 )) || fail "Swift 6 is required. Update Xcode or the Command Line Tools."

print "Building. The first build can take a few minutes."
./build.sh
codesign --verify --strict "dist/$name" || fail "The signature of the built app could not be verified."

# The old version is only touched once the new one is ready.
mkdir -p "$dest"
quit_app
trash "$app"
ditto "dist/$name" "$app"
print "Installed: $app"
[[ -n "${NO_LAUNCH:-}" ]] || open "$app"
