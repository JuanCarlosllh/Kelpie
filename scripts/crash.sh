#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/app-paths.sh"

since=0
wait=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --since) since="$2"; shift 2 ;;
        --wait) wait="$2"; shift 2 ;;
        *) kelpie_fail usage "usage: scripts/crash.sh [--since EPOCH] [--wait SECONDS]" 64 ;;
    esac
done

newest_report() {
    local report
    report="$(ls -t "$HOME"/Library/Logs/DiagnosticReports/Kelpie-*.ips 2>/dev/null | sed -n 1p)"
    [[ -n "$report" && "$(stat -f %m "$report")" -ge "$since" ]] && echo "$report"
}

deadline=$((SECONDS + wait))
until report="$(newest_report)"; do
    if ((SECONDS >= deadline)); then
        jq -cn '{crash: null}'
        exit 0
    fi
    sleep 1
done

tail -n +2 "$report" | jq -c --arg report "$report" '
    .usedImages as $images
    | {
        report: $report,
        exception: .exception,
        termination: .termination,
        messages: .asi,
        crashedThread: (.threads[.faultingThread] | {
            queue,
            frames: [.frames[:20][] | {image: ($images[.imageIndex].name // "?"), symbol: (.symbol // "?"), file: .sourceFile, line: .sourceLine}]
        })
    }'
