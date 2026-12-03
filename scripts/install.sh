#!/bin/bash
set -euo pipefail

repo=JuanCarlosllh/Kelpie
folder="${1:-/Applications}"
app="$folder/Kelpie.app"

fail() {
    echo "Kelpie was not installed: $1" >&2
    exit 1
}
running() { pgrep -qf "^$app/Contents/MacOS/Kelpie"; }

[[ "$(uname -m)" == arm64 ]] || fail "it runs only on a Mac with Apple silicon"
[[ -d "$folder" && -w "$folder" ]] || fail "$folder is not a folder you can write to"

latest="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest")"
tag="${latest##*/}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "https://github.com/$repo/releases has no release"
version="${tag#v}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
echo "Downloading Kelpie $version"
curl -fL --progress-bar "https://github.com/$repo/releases/download/$tag/Kelpie-$version-arm64.zip" -o "$work/Kelpie.zip"
ditto -x -k "$work/Kelpie.zip" "$work"
codesign --verify --deep --strict "$work/Kelpie.app" 2>/dev/null || fail "the downloaded app's signature does not verify"
# Kelpie is signed ad hoc and not notarized, so Gatekeeper refuses to open it while it carries the quarantine flag.
xattr -dr com.apple.quarantine "$work/Kelpie.app"

reopen=false
if running; then
    reopen=true
    "$app/Contents/Helpers/kelpie" invoke app.quit >/dev/null 2>&1 || true
    for _ in $(seq 50); do
        running || break
        sleep 0.2
    done
    ! running || fail "Kelpie did not quit, so quit it and run the command again"
fi
if [[ -e "$app" ]]; then mv "$app" "$work/previous-Kelpie.app"; fi
mv "$work/Kelpie.app" "$app"
echo "Installed Kelpie $version in $folder"
if $reopen; then open "$app"; fi
