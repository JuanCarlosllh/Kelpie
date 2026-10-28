#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/app-paths.sh"

usage="usage: scripts/debug.sh bt | sample [seconds]"
[[ $# -ge 1 ]] || kelpie_fail usage "$usage" 64
pid="$(kelpie_pid)" || kelpie_fail unreachable "Kelpie from this checkout is not running. Start it with make run." 2
DevToolsSecurity -status | grep -q enabled || kelpie_fail permission "Debugger access is off. Run: sudo DevToolsSecurity -enable"

case "$1" in
    bt) lldb --batch -p "$pid" -o "thread backtrace all" -o "process detach" ;;
    sample) /usr/bin/sample "$pid" "${2:-3}" ;;
    *) kelpie_fail usage "$usage" 64 ;;
esac
