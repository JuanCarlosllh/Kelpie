#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/app-paths.sh
source ghostty.pin

root="$(pwd -P)"
kit="Packages/KelpieKit/Frameworks/GhosttyKit.xcframework"
stamp="build/ghostty/$GHOSTTY_COMMIT.stamp"
built() { [[ -f "$stamp" && -d "$kit" ]]; }

case "${1:-}" in
    --check) built || kelpie_fail ghostty "GhosttyKit for $GHOSTTY_COMMIT is missing, run make ghostty"; exit 0 ;;
    "") ;;
    *) kelpie_fail usage "usage: scripts/ghostty.sh [--check]" 64 ;;
esac
if built; then exit 0; fi

/usr/bin/xcrun -sdk macosx metal --version >/dev/null 2>&1 \
    || kelpie_fail ghostty "The Metal Toolchain is missing, run: xcodebuild -downloadComponent MetalToolchain"

zig_home="build/tools/zig-$ZIG_VERSION"
if [[ ! -x "$zig_home/zig" ]]; then
    mkdir -p build/tools
    tarball="build/tools/zig-$ZIG_VERSION.tar.xz"
    curl -fsSL "https://ziglang.org/download/$ZIG_VERSION/zig-aarch64-macos-$ZIG_VERSION.tar.xz" -o "$tarball" \
        || kelpie_fail ghostty "Could not download Zig $ZIG_VERSION"
    if ! echo "$ZIG_SHA256  $tarball" | shasum -a 256 -c - >/dev/null 2>&1; then
        rm -f "$tarball"
        kelpie_fail ghostty "Zig $ZIG_VERSION checksum mismatch, the download was deleted"
    fi
    rm -rf "$zig_home" && mkdir -p "$zig_home"
    tar -xJf "$tarball" -C "$zig_home" --strip-components 1
    rm -f "$tarball"
fi

src="build/ghostty/src"
if [[ "$(git -C "$src" rev-parse HEAD 2>/dev/null || true)" != "$GHOSTTY_COMMIT" ]]; then
    rm -rf "$src" && mkdir -p "$src"
    git -C "$src" init --quiet
    git -C "$src" fetch --quiet --depth 1 https://github.com/ghostty-org/ghostty.git "$GHOSTTY_COMMIT" \
        || kelpie_fail ghostty "Could not fetch Ghostty $GHOSTTY_COMMIT"
    git -C "$src" checkout --quiet --detach FETCH_HEAD
fi

started="$(date +%s)"
(cd "$src" && ZIG_GLOBAL_CACHE_DIR="$root/build/zig-cache" "$root/$zig_home/zig" build \
    -Doptimize=ReleaseFast -Demit-xcframework=true -Dxcframework-target=native -Demit-macos-app=false) \
    || kelpie_fail ghostty "zig build failed for Ghostty $GHOSTTY_COMMIT"

rm -rf "$kit" build/ghostty/resources build/ghostty/*.stamp
mkdir -p "$(dirname "$kit")" build/ghostty/resources/ghostty
cp -R "$src/macos/GhosttyKit.xcframework" "$kit"
cp -R "$src/zig-out/share/terminfo" build/ghostty/resources/terminfo
cp -R "$src/zig-out/share/ghostty/themes" build/ghostty/resources/ghostty/themes
touch "$stamp"
jq -cn --arg commit "$GHOSTTY_COMMIT" --argjson seconds "$(($(date +%s) - started))" --arg size "$(du -sh "$kit" | cut -f1)" \
    '{ghostty: $commit, buildSeconds: $seconds, size: $size}'
