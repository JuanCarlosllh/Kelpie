#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

app="$(cd "$1" && pwd -P)"
socket="$(scripts/socket-path.sh)"

scripts/stop.sh "$app"
open -n --env "KELPIE_SOCKET=$socket" "$app"

for _ in $(seq 100); do
    if reply="$(bin/kelpie ping --timeout 1 2>/dev/null)"; then
        owner="$(jq -r .bundlePath <<<"$reply")"
        if [[ "$owner" != "$app" ]]; then
            jq -cn --arg owner "$owner" --arg socket "$socket" \
                '{error: {kind: "launch", message: "\($socket) is served by \($owner), not this checkout"}}' >&2
            exit 1
        fi
        echo "$reply"
        exit 0
    fi
    sleep 0.2
done

jq -cn '{error: {kind: "launch", message: "Kelpie did not answer within 20 s. Recent logs follow."}}' >&2
/usr/bin/log show --last 1m --info --debug --style compact --predicate 'subsystem == "dev.kelpie"' >&2 || true
exit 1
