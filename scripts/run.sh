#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

app="$(cd "$1" && pwd -P)"
socket="${KELPIE_SOCKET:-$(scripts/socket-path.sh)}"

scripts/stop.sh "$app"
# open passes its environment on, and Claude Code saves no transcript in a session that inherits these markers.
if [[ -n "${CLAUDECODE:-}" ]]; then
    unset CLAUDECODE AI_AGENT CLAUDE_PID CLAUDE_EFFORT GIT_EDITOR $(compgen -e | grep '^CLAUDE_CODE_')
fi
launched="$(date +%s)"
flags=(-n)
# A person at a terminal wants the window; an agent or a script must not take the focus.
[[ -t 1 ]] || flags+=(-g)
open "${flags[@]}" --env "KELPIE_SOCKET=$socket" --env "KELPIE_PROJECTS=${KELPIE_PROJECTS:-${socket%.sock}-projects.json}" \
    --env "KELPIE_SESSIONS=${KELPIE_SESSIONS:-${socket%.sock}}" --env "KELPIE_LAYOUT=${KELPIE_LAYOUT:-${socket%.sock}-layout.json}" \
    --env "KELPIE_SETTINGS=${KELPIE_SETTINGS:-${socket%.sock}-settings.json}" --env "KELPIE_THEMES=${KELPIE_THEMES:-${socket%.sock}-themes}" \
    --env "KELPIE_EXTENSIONS=${KELPIE_EXTENSIONS:-${socket%.sock}-extensions}" --env "KELPIE_BROWSER_STORE=${KELPIE_BROWSER_STORE:-}" \
    --env "KELPIE_ORCHESTRATOR=${KELPIE_ORCHESTRATOR:-${socket%.sock}-orchestrator}" --env "KELPIE_CLAUDE=${KELPIE_CLAUDE:-}" \
    --env "KELPIE_CLAUDE_CONFIG=${KELPIE_CLAUDE_CONFIG:-}" \
    --env "KELPIE_WORKERS=${KELPIE_WORKERS:-${socket%.sock}-workers.json}" \
    --env "KELPIE_CONVERSATION_IMAGES=${KELPIE_CONVERSATION_IMAGES:-${socket%.sock}-conversation-images}" --env "KELPIE_WORKFLOWS=${KELPIE_WORKFLOWS:-}" \
    --env "KELPIE_WORKSPACES=${KELPIE_WORKSPACES:-}" --env "KELPIE_GHOSTTY_USER_CONFIG=${KELPIE_GHOSTTY_USER_CONFIG:-on}" "$app"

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

jq -cn '{error: {kind: "launch", message: "Kelpie did not answer within 20 s. Recent logs and any crash report follow."}}' >&2
scripts/logs.sh --last 1m >&2 || true
scripts/crash.sh --since "$launched" --wait 10 >&2 || true
exit 1
