#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/app-paths.sh

[[ $# -eq 0 ]] || kelpie_fail usage "usage: scripts/end-sessions.sh (KELPIE_SESSIONS overrides the folder)" 64
socket="$(scripts/socket-path.sh)"
folder="${KELPIE_SESSIONS:-${socket%.sock}}"
[[ -d "$folder" ]] || { jq -cn --arg folder "$folder" '{ended: 0, folder: $folder}'; exit 0; }

pids=()
for record in "$folder"/*.json; do
    [[ -f "$record" ]] || continue
    pid="$(jq -r '.hostPID // empty' "$record" 2>/dev/null || true)"
    [[ -n "$pid" ]] && kill -TERM "$pid" 2>/dev/null && pids+=("$pid")
done
for _ in $(seq 50); do
    alive=0
    for pid in "${pids[@]:-}"; do [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null && alive=1; done
    [[ "$alive" == 0 ]] && break
    sleep 0.2
done
for pid in "${pids[@]:-}"; do [[ -n "$pid" ]] && kill -KILL "$pid" 2>/dev/null || true; done
jq -cn --argjson ended "${#pids[@]}" --arg folder "$folder" '{ended: $ended, folder: $folder}'
