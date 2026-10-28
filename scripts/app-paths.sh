#!/bin/bash
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
KELPIE_APP="$root/build/DerivedData/Build/Products/Debug/Kelpie.app"
KELPIE_BINARY="$KELPIE_APP/Contents/MacOS/Kelpie"

kelpie_pid() {
    pgrep -n -f "^$KELPIE_BINARY"
}

kelpie_fail() {
    jq -cn --arg kind "$1" --arg message "$2" '{error: {kind: $kind, message: $message}}' >&2
    exit "${3:-1}"
}
