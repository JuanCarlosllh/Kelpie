#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/app-paths.sh"

predicate="subsystem == \"dev.kelpie\" AND processImagePath == \"$KELPIE_BINARY\""
usage="usage: scripts/logs.sh [--last 5m | --follow]"

case "${1:---last}" in
    --last) /usr/bin/log show --last "${2:-5m}" --info --debug --style compact --predicate "$predicate" ;;
    --follow) exec /usr/bin/log stream --level debug --style compact --predicate "$predicate" ;;
    *) kelpie_fail usage "$usage" 64 ;;
esac
