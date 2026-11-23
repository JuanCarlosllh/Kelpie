#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/app-paths.sh

[[ $# -eq 1 ]] || kelpie_fail usage "usage: scripts/embed-cli.sh <Contents/Helpers folder of the app>" 64
# Not Contents/MacOS: on a case-insensitive volume kelpie and the app's own Kelpie would be one file.
mkdir -p "$1"
target="$1/kelpie"

# Xcode names the configuration, and a Release app must not carry a debug helper, which talks to the debug socket.
configuration="$(tr '[:upper:]' '[:lower:]' <<<"${CONFIGURATION:-debug}")"
# Xcode's build environment steers the Swift driver, so SwiftPM runs with a clean one.
env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" TMPDIR="${TMPDIR:-/tmp}" \
    swift build -c "$configuration" --package-path Packages/KelpieKit --product kelpie --quiet \
    || kelpie_fail embed "swift build of kelpie failed"
built="$(cd Packages/KelpieKit && swift build -c "$configuration" --package-path . --product kelpie --show-bin-path 2>/dev/null)/kelpie"
[[ -x "$built" ]] || kelpie_fail embed "kelpie was not built at $built"

cp -f "$built" "$target"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --identifier dev.kelpie.kelpie "$target" >/dev/null 2>&1 \
    || kelpie_fail embed "codesign of $target failed"
