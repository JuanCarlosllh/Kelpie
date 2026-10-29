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
KELPIE_PROJECTS="$(mktemp -d)/projects.json"
export KELPIE_PROJECTS
make -s run >/dev/null
state() { bin/kelpie state | jq -r "$1"; }
windows() { state '.windows | length'; }

[[ "$(windows)" == 1 ]] || fail "expected 1 window after launch, got $(windows)"
[[ "$(state '.projects | length')" == 0 && "$(state '.selectedProject')" == null ]] || fail "a fresh launch must show the Scratchpad and no projects"
[[ "$(state '.windows[0].title')" == Scratchpad ]] || fail "the window title is not Scratchpad"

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
        bin/kelpie text ${1:+--terminal "$1"} | jq -r .text | tr -d '\n' | grep -qF -- "$2" && return 0
        sleep 0.2
    done
    fail "terminal ${1:-focused} never showed $2"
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
check_terminal "$(cd ~ && pwd -P)" command='pwd -P'
check_terminal x7 env.KELPIE_PROBE=x7 command='printf %s "$KELPIE_PROBE"'
check_terminal "$(cd "$folder" && pwd -P)" cwd="$folder" command='pwd -P'
check_terminal 'a b' command="sh -c 'echo \"a b\"'"
check_terminal "$login_path" command='/usr/bin/printenv PATH'
check_terminal '[]' command='printf [%s] "$KELPIE_SOCKET"'
exited="$(open_terminal command="sh -c 'exit 3'")"
wait_exit "$exited" 3
if bin/kelpie text --terminal 99 >/dev/null 2>&1; then fail "reading terminal 99 did not fail"; fi

terminal() { state ".terminals[] | select(.id == $1) | $2"; }
has_terminal() { [[ -n "$(terminal "$1" .id)" ]]; }
project="$(mktemp -d)"
bin/kelpie invoke project.add "path=$project" >/dev/null || fail "project.add failed"
[[ "$(state '.selectedProject')" == 1 ]] || fail "the new project is not selected"
[[ "$(state '.windows[0].title')" == "$(basename "$project")" ]] || fail "the window title is not the project name"
check_terminal "$(cd "$project" && pwd -P)" command='pwd -P'
bin/kelpie invoke project.add "path=$project/" >/dev/null || fail "adding a known project failed"
[[ "$(state '.projects | length')" == 1 ]] || fail "adding a known folder made a second project"

agent="$(open_terminal command='sleep 300')"
bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select failed"
open_terminal command='printf scratch-marker; exec sleep 300' >/dev/null
wait_text "" scratch-marker
[[ "$(terminal "$agent" .project)" == 1 && "$(terminal "$agent" .exitCode)" == null ]] || fail "the project terminal did not keep running in its hidden space"
bin/kelpie invoke terminal.select "terminal=$agent" >/dev/null || fail "terminal.select failed"
[[ "$(state '.selectedProject')" == 1 && "$(terminal "$agent" .isFocused)" == true ]] || fail "terminal.select did not focus the terminal and its project"

missing="$(mktemp -d)"
bin/kelpie invoke project.add "path=$missing" >/dev/null || fail "project.add of a second folder failed"
rmdir "$missing"
if bin/kelpie invoke terminal.new >/dev/null 2>&1; then fail "terminal.new started in a missing project folder"; fi
bin/kelpie invoke project.remove >/dev/null || fail "project.remove of the selected project failed"
[[ "$(state '.selectedProject')" == null ]] || fail "removing the selected project did not select the Scratchpad"
bin/kelpie invoke project.remove project=1 >/dev/null || fail "project.remove project=1 failed"
! has_terminal "$agent" || fail "project.remove left terminal $agent running"

kept="$(open_terminal command='sleep 300')"
bin/kelpie invoke window.close >/dev/null || fail "window.close failed"
[[ "$(windows)" == 0 ]] || fail "window.close did not hide the window"
has_terminal "$kept" || fail "window.close ended terminal $kept"
open_terminal command='sleep 300' >/dev/null
[[ "$(windows)" == 1 ]] || fail "terminal.new did not show the hidden window"

bin/kelpie invoke project.add "path=$project" >/dev/null || fail "project.add before the relaunch failed"
make -s run >/dev/null
[[ "$(state '.projects[0].id')" == 3 && "$(state '.selectedProject')" == 3 ]] || fail "the projects and the selection did not survive a relaunch"
make -s stop >/dev/null
printf 'not json' >"$KELPIE_PROJECTS"
make -s run >/dev/null
[[ "$(state '.projects | length')" == 0 ]] || fail "a corrupt project list did not load empty"
compgen -G "$KELPIE_PROJECTS.corrupt-*" >/dev/null || fail "the corrupt project list was not kept aside"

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
