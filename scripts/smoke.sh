#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
    jq -cn --arg message "$1" '{error: {kind: "smoke", message: $message}}' >&2
    exit 1
}

[[ "$(launchctl managername)" == "Aqua" ]] || { jq -cn '{error: {kind: "smoke", message: "smoke needs a logged-in GUI session"}}' >&2; exit 2; }
trap 'scripts/stop.sh >/dev/null 2>&1 || true' EXIT

export KELPIE_GHOSTTY_USER_CONFIG=off
make -s run >/dev/null
windows() { bin/kelpie state | jq '.windows | length'; }

[[ "$(windows)" == 1 ]] || fail "expected 1 window after launch, got $(windows)"
bin/kelpie invoke window.new >/dev/null
[[ "$(windows)" == 2 ]] || fail "expected 2 windows after window.new, got $(windows)"

shot="$(mktemp -d)/smoke.png"
bin/kelpie screenshot "$shot" >/dev/null
width="$(sips -g pixelWidth "$shot" | awk '/pixelWidth/ {print $2}')"
[[ "${width:-0}" -gt 0 ]] || fail "screenshot at $shot has no pixels"

open_terminal() {
    bin/kelpie invoke terminal.new "$@" >/dev/null || fail "terminal.new failed"
    bin/kelpie state | jq '.terminals | max_by(.id) | .id'
}
wait_text() {
    for _ in $(seq 50); do
        bin/kelpie text --terminal "$1" | jq -r .text | tr -d '\n' | grep -qF -- "$2" && return 0
        sleep 0.2
    done
    fail "terminal $1 never showed $2"
}
wait_exit() {
    for _ in $(seq 50); do
        [[ "$(bin/kelpie state | jq --argjson id "$1" '.terminals[] | select(.id == $id) | .exitCode')" == "$2" ]] && return 0
        sleep 0.2
    done
    fail "terminal $1 did not exit with $2"
}
check_terminal() {
    local expected="$1"
    shift
    local id
    id="$(open_terminal "$@")"
    wait_text "$id" "$expected"
    bin/kelpie invoke terminal.close "terminal=$id" >/dev/null || fail "terminal.close failed for $id"
}

folder="$(mktemp -d)"
user_shell="$(dscl . -read "/Users/$(id -un)" UserShell | awk '{print $2}')"
login_path="$("$user_shell" -l -i -c '/usr/bin/printenv PATH' </dev/null 2>/dev/null)"
check_terminal kelpie-ok command='printf %s%s kel pie-ok'
check_terminal x7 env.KELPIE_PROBE=x7 command='printf %s "$KELPIE_PROBE"'
check_terminal "$(cd "$folder" && pwd -P)" cwd="$folder" command='pwd -P'
check_terminal 'a b' command="sh -c 'echo \"a b\"'"
check_terminal "$login_path" command='/usr/bin/printenv PATH'
check_terminal '[]' command='printf [%s] "$KELPIE_SOCKET"'
exited="$(open_terminal command="sh -c 'exit 3'")"
wait_exit "$exited" 3
if bin/kelpie text --terminal 99 >/dev/null 2>&1; then fail "reading terminal 99 did not fail"; fi

terminal_window() { bin/kelpie state | jq --argjson id "$1" '.terminals[] | select(.id == $id) | .window'; }
has_terminal() { [[ -n "$(terminal_window "$1")" ]]; }
first="$(open_terminal command='sleep 300')"
second="$(open_terminal command='sleep 300')"
[[ "$(terminal_window "$first")" != "$(terminal_window "$second")" ]] || fail "two terminals share one window"
before="$(windows)"
bin/kelpie invoke terminal.close "terminal=$first" >/dev/null
! has_terminal "$first" || fail "terminal.close left terminal $first in state"
[[ "$(windows)" == "$before" ]] || fail "terminal.close closed its window"
bin/kelpie invoke window.close "window=$(terminal_window "$second")" >/dev/null
! has_terminal "$second" || fail "window.close left terminal $second in state"

child_terminal="$(open_terminal command="sh -c 'echo child-\$\$; exec sleep 300'")"
wait_text "$child_terminal" child-
child="$(bin/kelpie text --terminal "$child_terminal" | jq -r .text | grep -Eo 'child-[0-9]+' | head -n 1 | cut -d- -f2)"
open_terminal command='sleep 300' >/dev/null
open_terminal command='sleep 300' >/dev/null

pid="$(bin/kelpie ping | jq -r .pid)"
quit_started="$(date +%s)"
bin/kelpie invoke app.quit >/dev/null || fail "app.quit did not reply before the app exited"
for _ in $(seq 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.2; done
! kill -0 "$pid" 2>/dev/null || fail "app still running 10 s after app.quit"
quit_seconds="$(($(date +%s) - quit_started))"
[[ ! -e "$(scripts/socket-path.sh)" ]] || fail "socket file left behind after quit"
for _ in $(seq 50); do kill -0 "$child" 2>/dev/null || break; sleep 0.2; done
! kill -0 "$child" 2>/dev/null || fail "terminal child $child still running 10 s after quit"

jq -cn --arg screenshot "$shot" --argjson quit "$quit_seconds" '{smoke: "passed", screenshot: $screenshot, quitSeconds: $quit}'
