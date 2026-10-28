#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
    jq -cn --arg message "$1" '{error: {kind: "smoke", message: $message}}' >&2
    exit 1
}

[[ "$(launchctl managername)" == "Aqua" ]] || { jq -cn '{error: {kind: "smoke", message: "smoke needs a logged-in GUI session"}}' >&2; exit 2; }
trap 'scripts/stop.sh >/dev/null 2>&1 || true' EXIT

make -s run >/dev/null
windows() { bin/kelpie state | jq '.windows | length'; }

[[ "$(windows)" == 1 ]] || fail "expected 1 window after launch, got $(windows)"
bin/kelpie invoke window.new >/dev/null
[[ "$(windows)" == 2 ]] || fail "expected 2 windows after window.new, got $(windows)"

shot="$(mktemp -d)/smoke.png"
bin/kelpie screenshot "$shot" >/dev/null
width="$(sips -g pixelWidth "$shot" | awk '/pixelWidth/ {print $2}')"
[[ "${width:-0}" -gt 0 ]] || fail "screenshot at $shot has no pixels"

pid="$(bin/kelpie ping | jq -r .pid)"
bin/kelpie invoke app.quit >/dev/null || fail "app.quit did not reply before the app exited"
for _ in $(seq 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.2; done
! kill -0 "$pid" 2>/dev/null || fail "app still running 10 s after app.quit"
[[ ! -e "$(scripts/socket-path.sh)" ]] || fail "socket file left behind after quit"

jq -cn --arg screenshot "$shot" '{smoke: "passed", screenshot: $screenshot}'
