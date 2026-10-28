#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/app-paths.sh"

[[ $# -ge 1 ]] || kelpie_fail usage "usage: scripts/screenshot.sh <path.png> [window number]" 64
path="$1"
window="${2:-$("$(dirname "$0")/../bin/kelpie" state | jq '.windows[0].number // empty')}"
[[ -n "$window" ]] || kelpie_fail noWindow "Kelpie has no visible window."

screencapture -x -o -l "$window" "$path" 2>/dev/null \
    || kelpie_fail permission "screencapture failed. Grant Screen Recording to the terminal app, or use bin/kelpie screenshot for an in-process render."
jq -cn --arg path "$path" --argjson window "$window" '{path: $path, window: $window}'
