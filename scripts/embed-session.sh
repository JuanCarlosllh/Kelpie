#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/app-paths.sh

[[ $# -eq 1 && -d "$1" ]] || kelpie_fail usage "usage: scripts/embed-session.sh <Contents/MacOS folder of the app>" 64
target="$1/kelpie-session"

# Xcode names the configuration, and a Release app must not carry a debug helper, which talks to the debug socket.
configuration="$(tr '[:upper:]' '[:lower:]' <<<"${CONFIGURATION:-debug}")"
# Xcode's build environment steers the Swift driver, so SwiftPM runs with a clean one.
env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" TMPDIR="${TMPDIR:-/tmp}" \
    swift build -c "$configuration" --package-path Packages/KelpieKit --product kelpie-session --quiet \
    || kelpie_fail embed "swift build of kelpie-session failed"
built="$(cd Packages/KelpieKit && swift build -c "$configuration" --package-path . --product kelpie-session --show-bin-path 2>/dev/null)/kelpie-session"
[[ -x "$built" ]] || kelpie_fail embed "kelpie-session was not built at $built"

cp -f "$built" "$target"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --identifier dev.kelpie.kelpie-session "$target" >/dev/null 2>&1 \
    || kelpie_fail embed "codesign of $target failed"
