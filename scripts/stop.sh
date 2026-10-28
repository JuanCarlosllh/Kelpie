#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

app="${1:-build/DerivedData/Build/Products/Debug/Kelpie.app}"
[[ -d "$app" ]] || exit 0
binary="$(cd "$app" && pwd -P)/Contents/MacOS/Kelpie"
running() { pgrep -f "^$binary" >/dev/null; }

running || exit 0
bin/kelpie invoke app.quit --timeout 3 >/dev/null 2>&1 || true
for _ in $(seq 50); do running || exit 0; sleep 0.2; done
pkill -TERM -f "^$binary" || true
for _ in $(seq 25); do running || exit 0; sleep 0.2; done
pkill -KILL -f "^$binary" || true
jq -cn '{warning: "Kelpie ignored app.quit and TERM, it was killed"}' >&2
