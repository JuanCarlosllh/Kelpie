#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
    jq -cn --arg message "$1" '{error: {kind: "smoke", message: $message}}' >&2
    exit 1
}

[[ "$(launchctl managername)" == "Aqua" ]] || { jq -cn '{error: {kind: "smoke", message: "smoke needs a logged-in GUI session"}}' >&2; exit 2; }

export KELPIE_GHOSTTY_USER_CONFIG=off
KELPIE_PROJECTS="$(mktemp -d)/projects.json"
export KELPIE_PROJECTS
KELPIE_WORKSPACES="$(mktemp -d)/workspaces"
export KELPIE_WORKSPACES
# A socket path is limited to 103 bytes, so the sessions folder lives under /tmp.
KELPIE_SESSIONS="$(mktemp -d /tmp/kelpie-smoke-XXXXXX)/sessions"
export KELPIE_SESSIONS
KELPIE_LAYOUT="$(dirname "$KELPIE_SESSIONS")/layout.json"
export KELPIE_LAYOUT
KELPIE_SETTINGS="$(dirname "$KELPIE_SESSIONS")/settings.json"
export KELPIE_SETTINGS
KELPIE_THEMES="$(dirname "$KELPIE_SESSIONS")/themes"
export KELPIE_THEMES
KELPIE_EXTENSIONS="$(dirname "$KELPIE_SESSIONS")/extensions"
export KELPIE_EXTENSIONS
KELPIE_ORCHESTRATOR="$(dirname "$KELPIE_SESSIONS")/orchestrator"
export KELPIE_ORCHESTRATOR
# A script stands in for Claude Code wherever Kelpie starts it, so the smoke needs no Claude login.
KELPIE_CLAUDE="$(dirname "$KELPIE_SESSIONS")/orchestrator-claude.sh"
export KELPIE_CLAUDE
KELPIE_WORKERS="$(dirname "$KELPIE_SESSIONS")/workers.json"
export KELPIE_WORKERS
KELPIE_CONVERSATION_IMAGES="$(dirname "$KELPIE_SESSIONS")/conversation-images"
export KELPIE_CONVERSATION_IMAGES
# Kelpie reads transcripts here, where the stand-in writes them, never in the user's own Claude Code folder.
KELPIE_CLAUDE_CONFIG="$(dirname "$KELPIE_SESSIONS")/claude"
export KELPIE_CLAUDE_CONFIG
KELPIE_WORKFLOWS="$(dirname "$KELPIE_SESSIONS")/workflows"
export KELPIE_WORKFLOWS
# One fixed store for every run, so smoke never touches the user's cookies and leaves one store behind.
export KELPIE_BROWSER_STORE=6B656C70-6965-4000-8000-736D6F6B6501
# A copy on its own socket keeps the smoke away from a Kelpie that runs from this checkout.
KELPIE_SOCKET="$(dirname "$KELPIE_SESSIONS")/control.sock"
export KELPIE_SOCKET
app="$(dirname "$KELPIE_SESSIONS")/Kelpie.app"
web=""
trap 'scripts/stop.sh "$app" >/dev/null 2>&1 || true; scripts/end-sessions.sh >/dev/null 2>&1 || true; [[ -z "$web" ]] || kill "$web" 2>/dev/null || true' EXIT
launch() { scripts/run.sh "$app" >/dev/null; }
make -s build cli >/dev/null
cp -R build/DerivedData/Build/Products/Debug/Kelpie.app "$app"
launch
helper="$app/Contents/MacOS/kelpie-session"
[[ -x "$helper" ]] || fail "$helper is missing or not executable"
codesign -v "$helper" 2>/dev/null || fail "$helper is not signed"
state() { bin/kelpie state | jq -r "$1"; }
windows() { state '.windows | length'; }

[[ "$(windows)" == 1 ]] || fail "expected 1 window after launch, got $(windows)"
[[ "$(state '.projects | length')" == 0 && "$(state '.selectedProject')" == null ]] || fail "a fresh launch must show the Scratchpad and no projects"
[[ "$(state '.windows[0].title')" == Scratchpad ]] || fail "the window title is not Scratchpad"
[[ "$(state '.windows[0].subtitle')" == "" ]] || fail "the Scratchpad shows a branch line"

shot="$(mktemp -d)/smoke.png"
bin/kelpie screenshot "$shot" >/dev/null
width="$(sips -g pixelWidth "$shot" | awk '/pixelWidth/ {print $2}')"
[[ "${width:-0}" -gt 0 ]] || fail "screenshot at $shot has no pixels"
bin/kelpie invoke sidebar.toggle >/dev/null || fail "sidebar.toggle failed"
[[ "$(state '.windows[0].isSidebarVisible')" == false ]] || fail "sidebar.toggle did not hide the sidebar"
bin/kelpie invoke sidebar.toggle >/dev/null || fail "sidebar.toggle failed the second time"
[[ "$(state '.windows[0].isSidebarVisible')" == true ]] || fail "sidebar.toggle did not show the sidebar again"
[[ "$(state '.windows[0].isInspectorVisible')" == false ]] || fail "a fresh launch shows the inspector"
bin/kelpie invoke inspector.toggle >/dev/null || fail "inspector.toggle failed"
# A toggle while the inspector still animates is lost, and the end of the animation writes the old state back.
sleep 1
[[ "$(state '.windows[0].isInspectorVisible')" == true && "$(state '.windows[0].inspectorSection')" == files ]] || fail "inspector.toggle did not show Files"
bin/kelpie invoke inspector.select section=pullRequest >/dev/null || fail "inspector.select failed"
[[ "$(state '.windows[0].inspectorSection')" == pullRequest ]] || fail "inspector.select did not switch to Pull Request"
bin/kelpie invoke inspector.toggle >/dev/null || fail "inspector.toggle failed the second time"
sleep 1
[[ "$(state '.windows[0].isInspectorVisible')" == false ]] || fail "inspector.toggle did not hide the inspector"
bin/kelpie invoke inspector.select section=sourceControl >/dev/null || fail "inspector.select failed on a hidden inspector"
sleep 1
[[ "$(state '.windows[0].isInspectorVisible')" == true && "$(state '.windows[0].inspectorSection')" == sourceControl ]] || fail "inspector.select did not show the hidden inspector"
if bin/kelpie invoke inspector.select section=git 2>/dev/null; then fail "inspector.select took an unknown section"; fi
bin/kelpie invoke inspector.toggle >/dev/null || fail "inspector.toggle failed the third time"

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

wait_state() {
    for _ in $(seq 25); do
        [[ "$(state "$1")" == "$2" ]] && return 0
        sleep 0.2
    done
    fail "$3"
}
first="$(open_terminal)"
wait_state '.windows[0].isSidebarFocused' false "the first terminal did not take focus"
bin/kelpie invoke sidebar.focus >/dev/null || fail "sidebar.focus failed"
wait_state '.windows[0].isSidebarFocused' true "sidebar.focus did not focus the sidebar"
second="$(open_terminal)"
wait_state '.windows[0].isSidebarFocused' false "a new terminal did not take focus from the sidebar"
bin/kelpie invoke sidebar.toggle >/dev/null || fail "sidebar.toggle failed before sidebar.focus"
# A focus request while the hide still animates lands, then the collapse takes it away.
sleep 1
bin/kelpie invoke sidebar.focus >/dev/null || fail "sidebar.focus failed on a hidden sidebar"
wait_state '.windows[0].isSidebarVisible' true "sidebar.focus did not show the sidebar"
wait_state '.windows[0].isSidebarFocused' true "sidebar.focus did not focus the hidden sidebar"
for id in "$first" "$second"; do
    bin/kelpie invoke terminal.close "terminal=$id" >/dev/null || fail "terminal.close failed for $id"
done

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
busy="$(open_terminal command='exec sleep 300')"
idle="$(open_terminal)"
wait_state ".terminals[] | select(.id == $busy) | .foreground" sleep "terminal $busy did not report sleep as its foreground program"
[[ "$(terminal "$idle" .foreground)" == null ]] || fail "a login shell at its prompt reported $(terminal "$idle" .foreground)"
if bin/kelpie invoke terminal.close "terminal=$busy" >/dev/null 2>&1; then fail "terminal.close stopped sleep without force"; fi
if bin/kelpie invoke terminal.closeOthers "terminal=$idle" >/dev/null 2>&1; then fail "terminal.closeOthers stopped sleep without force"; fi
has_terminal "$busy" && has_terminal "$exited" || fail "a refused close ended a tab"
bin/kelpie invoke terminal.close "terminal=$busy" force=true >/dev/null || fail "terminal.close force=true failed"
! has_terminal "$busy" || fail "terminal.close force=true kept the tab"
bin/kelpie invoke terminal.close "terminal=$idle" >/dev/null || fail "terminal.close of a login shell at its prompt failed"
project="$(mktemp -d)"
bin/kelpie invoke project.add "path=$project" >/dev/null || fail "project.add failed"
[[ "$(state '.selectedProject')" == 1 ]] || fail "the new project is not selected"
[[ "$(state '.windows[0].title')" == "$(basename "$project")" ]] || fail "the window title is not the project name"
check_terminal "$(cd "$project" && pwd -P)" command='pwd -P'
bin/kelpie invoke project.add "path=$project/" >/dev/null || fail "adding a known project failed"
[[ "$(state '.projects | length')" == 1 ]] || fail "adding a known folder made a second project"

agent="$(open_terminal command='sleep 300')"
wait_state ".terminals[] | select(.id == $agent) | .foreground" sleep "terminal $agent did not report sleep as its foreground program"
bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select failed"
scratch="$(open_terminal command='printf scratch-marker; exec sleep 300')"
wait_text "" scratch-marker
[[ "$(terminal "$agent" .project)" == 1 && "$(terminal "$agent" .exitCode)" == null ]] || fail "the project terminal did not keep running in its hidden space"
bin/kelpie invoke terminal.select "terminal=$agent" >/dev/null || fail "terminal.select failed"
[[ "$(state '.selectedProject')" == 1 && "$(terminal "$agent" .isFocused)" == true ]] || fail "terminal.select did not focus the terminal and its project"
bin/kelpie invoke history.back >/dev/null || fail "history.back failed"
[[ "$(state '.selectedProject')" == null && "$(terminal "$scratch" .isFocused)" == true ]] || fail "history.back did not return to the Scratchpad tab"
[[ "$(state '.windows[0].canGoForward')" == true ]] || fail "history.back left nothing to go forward to"
bin/kelpie invoke history.forward >/dev/null || fail "history.forward failed"
[[ "$(state '.selectedProject')" == 1 && "$(terminal "$agent" .isFocused)" == true ]] || fail "history.forward did not return to the project tab"
[[ "$(state '.windows[0].canGoForward')" == false ]] || fail "history.forward did not reach the newest tab"

missing="$(mktemp -d)"
bin/kelpie invoke project.add "path=$missing" >/dev/null || fail "project.add of a second folder failed"
rmdir "$missing"
if bin/kelpie invoke terminal.new >/dev/null 2>&1; then fail "terminal.new started in a missing project folder"; fi
bin/kelpie invoke project.remove >/dev/null || fail "project.remove of the selected project failed"
[[ "$(state '.selectedProject')" == null ]] || fail "removing the selected project did not select the Scratchpad"
if bin/kelpie invoke project.remove project=1 >/dev/null 2>&1; then fail "project.remove stopped sleep without force"; fi
[[ "$(state '.projects | length')" == 1 ]] && has_terminal "$agent" || fail "a refused project.remove changed something"
bin/kelpie invoke project.remove project=1 force=true >/dev/null || fail "project.remove project=1 failed"
! has_terminal "$agent" || fail "project.remove left terminal $agent running"

kept="$(open_terminal command='sleep 300')"
bin/kelpie invoke window.close >/dev/null || fail "window.close failed"
[[ "$(windows)" == 0 ]] || fail "window.close did not hide the window"
has_terminal "$kept" || fail "window.close ended terminal $kept"
open_terminal command='sleep 300' >/dev/null
[[ "$(windows)" == 1 ]] || fail "terminal.new did not show the hidden window"

cols() { bin/kelpie text --terminal "$1" | jq -r .text | awk '/^ *[0-9]+ [0-9]+ *$/ { cols = $2 } END { print cols }'; }
wait_cols() {
    for _ in $(seq 50); do
        local now
        now="$(cols "$1")"
        [[ -n "$now" ]] && { [[ -z "${2:-}" ]] || (( now < $2 )); } && { echo "$now"; return 0; }
        sleep 0.2
    done
    fail "$3"
}
sizes="$(open_terminal command='while :; do stty size; sleep 0.3; done')"
before="$(wait_cols "$sizes" "" "stty size printed nothing")"
bin/kelpie invoke settings.set key=terminal.font-size value=26 >/dev/null || fail "settings.set failed"
[[ "$(state '.settings.values["terminal.font-size"]')" == 26 ]] || fail "state does not report the font size"
wait_cols "$sizes" "$before" "a running terminal kept its font size" >/dev/null
wait_cols "$(open_terminal command='stty size; exec sleep 300')" "$before" "a new terminal ignored the font size" >/dev/null
if bin/kelpie invoke settings.set key=terminal.font-size value=500 2>/dev/null; then fail "a font size of 500 was accepted"; fi
[[ "$(state '.settings.values["terminal.font-size"]')" == 26 ]] || fail "a rejected font size changed the value"
background_script="$(dirname "$KELPIE_SESSIONS")/background.sh"
cat >"$background_script" <<'EOF'
stty raw -echo
while :; do
    printf '\033]11;?\007'
    IFS= read -r -t 1 -d $'\a' reply
    printf 'bg=%s\r\n' "${reply#*;}"
    sleep 0.3
done
EOF
kiwi='bg=rgb:1919/1a1a/1b1b'
painted="$(open_terminal "command=bash $background_script")"
for slot in light dark; do
    bin/kelpie invoke settings.set "key=terminal.theme-$slot" value=minimal-kiwi >/dev/null || fail "settings.set theme-$slot failed"
done
wait_text "$painted" "$kiwi"
wait_text "$(open_terminal "command=bash $background_script")" "$kiwi"
if bin/kelpie invoke settings.set key=terminal.theme-dark value=no-such-theme 2>/dev/null; then fail "an unknown theme was accepted"; fi
bin/kelpie invoke settings.open key=terminal.cursor-style >/dev/null || fail "settings.open failed"
[[ "$(state '.settings.section')" == terminal ]] || fail "settings.open did not select the Terminal section"
[[ "$(state '.windows | length')" == 1 ]] || fail "the settings window must not be listed in windows"
bin/kelpie screenshot --window "$(state '.settings.window')" "$shot" >/dev/null || fail "no screenshot of the settings window"

bin/kelpie invoke project.add "path=$project" >/dev/null || fail "project.add before the relaunch failed"
second="$(mktemp -d)"
bin/kelpie invoke project.add "path=$second" >/dev/null || fail "project.add of a second folder before the relaunch failed"
bin/kelpie invoke project.move project=4 index=0 >/dev/null || fail "project.move failed"
if bin/kelpie invoke project.move project=4 index=-1 2>/dev/null; then fail "project.move took a negative index"; fi
bin/kelpie invoke space.select space=3 >/dev/null || fail "space.select before the relaunch failed"
bin/kelpie invoke sidebar.sort mode=activity >/dev/null || fail "sidebar.sort failed"
[[ "$(state '[.windows[0].sidebarGroups[].id] | tostring')" == '["project-3"]' ]] || fail "the activity order showed a project without agents or hid the selection"
if bin/kelpie invoke sidebar.sort mode=size 2>/dev/null; then fail "sidebar.sort took an unknown mode"; fi
if bin/kelpie invoke project.move project=3 index=0 2>/dev/null; then fail "project.move worked outside Manual"; fi
bin/kelpie invoke sidebar.sort mode=added >/dev/null || fail "sidebar.sort mode=added failed"
bin/kelpie invoke sidebar.group mode=status >/dev/null || fail "sidebar.group failed"
[[ "$(state '.windows[0].sidebarGroups | tostring')" == '[{"id":"agents-none","spaces":["4","3"]}]' ]] || fail "Status did not group the agentless spaces"
if bin/kelpie invoke sidebar.group mode=repo 2>/dev/null; then fail "sidebar.group took an unknown mode"; fi
launch
[[ "$(state '[.projects[].id] | tostring')" == "[4,3]" && "$(state '.selectedProject')" == 3 ]] || fail "the project order and the selection did not survive a relaunch"
[[ "$(state '.windows[0].projectOrder')" == added && "$(state '.windows[0].groupBy')" == status ]] || fail "the sort and the grouping did not survive a relaunch"
bin/kelpie invoke sidebar.sort mode=manual >/dev/null || fail "sidebar.sort mode=manual failed"
if bin/kelpie invoke project.move project=3 index=0 2>/dev/null; then fail "project.move worked outside Project grouping"; fi
bin/kelpie invoke sidebar.group mode=project >/dev/null || fail "sidebar.group mode=project failed"
[[ "$(state '[.windows[0].sidebarGroups[].id] | tostring')" == '["project-4","project-3"]' ]] || fail "Project grouping did not list the projects in the user order"
[[ "$(state '.settings.values["terminal.font-size"]')" == 26 ]] || fail "the font size did not survive a relaunch"
[[ "$(state '.settings.values["terminal.theme-dark"]')" == minimal-kiwi ]] || fail "the theme did not survive a relaunch"
wait_text "$(open_terminal "command=bash $background_script")" "$kiwi"
for slot in light dark; do
    bin/kelpie invoke settings.reset "key=terminal.theme-$slot" >/dev/null || fail "settings.reset theme-$slot failed"
done
bin/kelpie invoke settings.reset key=terminal.font-size >/dev/null || fail "settings.reset failed"
[[ "$(state '.settings.values | length')" == 0 ]] || fail "settings.reset left the font size set"
scripts/stop.sh "$app" >/dev/null
printf 'not json' >"$KELPIE_PROJECTS"
launch
[[ "$(state '.projects | length')" == 0 ]] || fail "a corrupt project list did not load empty"
compgen -G "$KELPIE_PROJECTS.corrupt-*" >/dev/null || fail "the corrupt project list was not kept aside"

bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select before the pane checks failed"
open_terminal command='exec sleep 300' >/dev/null
scratch_pane="$(state '[.terminals[] | select(.project == null)][0].pane')"
panes_folder="$(mktemp -d)"
bin/kelpie invoke project.add "path=$panes_folder" >/dev/null || fail "project.add for the pane checks failed"
panes_project="$(state '.selectedProject')"
space_layout() { state ".layouts[] | select(.project == $panes_project) | $1"; }
pane_of() { terminal "$1" .pane; }
newest() { state '.terminals | max_by(.id) | .id'; }
must_fail() { if bin/kelpie invoke "$@" >/dev/null 2>&1; then fail "invoke $* did not fail"; fi; }
fails_with() {
    local expected="$1" error
    shift
    if error="$(bin/kelpie invoke "$@" 2>&1 >/dev/null)"; then fail "invoke $* did not fail"; fi
    [[ "$error" == *"$expected"* ]] || fail "invoke $* failed without saying $expected: $error"
}
wait_state() {
    for _ in $(seq 50); do
        [[ "$(state "$1")" == "$2" ]] && return 0
        sleep 0.2
    done
    fail "$3"
}

left="$(open_terminal command='printf pane-left; exec sleep 300')"
bin/kelpie invoke pane.split direction=right command='printf pane-right; pwd -P; exec sleep 300' >/dev/null || fail "pane.split failed"
right="$(newest)"
[[ "$(space_layout .root.split)" == right && "$(pane_of "$left")" != "$(pane_of "$right")" ]] || fail "pane.split did not split right"
[[ "$(terminal "$right" .isFocused)" == true ]] || fail "the new pane did not get focus"
wait_text "$left" pane-left
wait_text "$right" "pane-right$(cd "$panes_folder" && pwd -P)"

bin/kelpie invoke pane.split direction=down command='exec sleep 300' >/dev/null || fail "pane.split direction=down failed"
lower="$(newest)"
lower_pane="$(pane_of "$lower")"
[[ "$(space_layout .root.second.split)" == down ]] || fail "pane.split direction=down did not nest under the right pane"
bin/kelpie invoke pane.split direction=left "pane=$lower_pane" "terminal=$left" >/dev/null || fail "pane.split terminal= failed"
[[ "$(space_layout .root.split)" == down && "$(space_layout '.root.second.first.tabs[0]')" == "$left" ]] || fail "a split with an existing terminal did not collapse its old pane"

bin/kelpie invoke terminal.new "pane=$lower_pane" command='exec sleep 300' >/dev/null || fail "terminal.new pane= failed"
extra="$(newest)"
bin/kelpie invoke terminal.move "terminal=$extra" "pane=$lower_pane" index=0 >/dev/null || fail "terminal.move index=0 failed"
[[ "$(space_layout '.root.second.second.tabs | tojson')" == "[$extra,$lower]" ]] || fail "terminal.move index=0 did not reorder"
bin/kelpie invoke terminal.move "terminal=$right" "pane=$lower_pane" >/dev/null || fail "terminal.move into a pane failed"
[[ "$(space_layout .root.split)" == right && "$(space_layout '.root.second.tabs | tojson')" == "[$extra,$lower,$right]" ]] || fail "terminal.move did not collapse the emptied pane"

bin/kelpie invoke terminal.select "terminal=$left" >/dev/null || fail "terminal.select before the close failed"
bin/kelpie invoke terminal.close "terminal=$left" force=true >/dev/null || fail "terminal.close of a pane's last tab failed"
[[ "$(space_layout .root.pane)" == "$lower_pane" && "$(space_layout .focusedPane)" == "$lower_pane" ]] || fail "closing the last tab of a pane did not hand its place and focus to the sibling"

bin/kelpie invoke pane.split direction=right command='exec sleep 300' >/dev/null || fail "pane.split for the key checks failed"
far="$(newest)"
bin/kelpie invoke pane.focus direction=left >/dev/null || fail "pane.focus failed"
[[ "$(space_layout .focusedPane)" == "$lower_pane" ]] || fail "pane.focus direction=left did not focus the left pane"
bin/kelpie invoke terminal.select direction=next >/dev/null || fail "terminal.select direction=next failed"
[[ "$(terminal "$extra" .isFocused)" == true ]] || fail "terminal.select direction=next did not wrap to the first tab"
bin/kelpie invoke pane.resize direction=right amount=50 >/dev/null || fail "pane.resize amount= failed"
[[ "$(space_layout '.root.ratio > 0.5')" == true ]] || fail "pane.resize did not move the divider right"
bin/kelpie invoke pane.resize direction=right ratio=0.3 >/dev/null || fail "pane.resize ratio= failed"
[[ "$(space_layout .root.ratio)" == 0.3 ]] || fail "pane.resize ratio=0.3 did not set the ratio"
bin/kelpie invoke pane.equalize >/dev/null || fail "pane.equalize failed"
[[ "$(space_layout .root.ratio)" == 0.5 ]] || fail "pane.equalize did not reset the ratio"
bin/kelpie invoke pane.zoom >/dev/null || fail "pane.zoom failed"
[[ "$(space_layout .zoomedPane)" == "$lower_pane" ]] || fail "pane.zoom did not zoom the focused pane"
bin/kelpie invoke pane.focus direction=right >/dev/null || fail "pane.focus direction=right failed"
[[ "$(space_layout .zoomedPane)" == null && "$(terminal "$far" .isFocused)" == true ]] || fail "moving focus to another pane did not end the zoom"

must_fail pane.split direction=north
must_fail pane.split direction=down "pane=$(pane_of "$far")" "terminal=$far"
must_fail terminal.move "terminal=$far" "pane=$scratch_pane"

noisy="$(open_terminal "pane=$lower_pane" command="sleep 1; printf '\033]133;D;0\007'; exec sleep 300")"
bin/kelpie invoke terminal.select "terminal=$extra" >/dev/null || fail "terminal.select before the activity check failed"
wait_state ".terminals[] | select(.id == $noisy) | .hasActivity" true "a finished command in a hidden tab did not set hasActivity"
bin/kelpie invoke terminal.select "terminal=$noisy" >/dev/null || fail "terminal.select of the active tab failed"
[[ "$(terminal "$noisy" .hasActivity)" == false ]] || fail "showing a tab did not clear its activity"
bin/kelpie invoke terminal.closeOthers "terminal=$noisy" force=true >/dev/null || fail "terminal.closeOthers failed"
[[ "$(space_layout '.root.first.tabs | tojson')" == "[$noisy]" ]] || fail "terminal.closeOthers did not close the other tabs of the pane"
has_terminal "$far" || fail "terminal.closeOthers closed a tab of another pane"

repo_git() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -c user.name=Kelpie -c user.email=kelpie@example.invalid -C "$repo" "$@"; }
repo="$(mktemp -d)/app"
mkdir "$repo"
repo_git init -q -b main
repo_git commit -q --allow-empty -m first
bin/kelpie invoke project.add "path=$repo" >/dev/null || fail "project.add of a git repository failed"
repo_project="$(state '.selectedProject')"
[[ "$(state "[.worktrees[] | select(.project == $repo_project)] | map([.isBase, .branch]) | tojson")" == '[[true,"main"]]' ]] || fail "a git project does not report its base on main"
[[ "$(state '.windows[0].subtitle')" == main ]] || fail "the title bar does not show the branch of the git project"
bin/kelpie invoke --timeout 60 worktree.create name=ACME-1/Try-It >/dev/null || fail "worktree.create failed"
created="$(cd "$KELPIE_WORKSPACES/app/acme-1-try-it" && pwd -P)" || fail "worktree.create made no acme-1-try-it folder"
[[ "$(git -C "$created" rev-parse HEAD)" == "$(repo_git rev-parse main)" ]] || fail "the new worktree is not at the commit of main"
[[ "$(git -C "$created" symbolic-ref HEAD)" == refs/heads/ACME-1/Try-It ]] || fail "the new worktree is not on its own branch"
[[ "$(state .selectedWorktree)" == "$created" && "$(state '.windows[0].title')" == app/acme-1-try-it ]] || fail "worktree.create did not select the new worktree"
[[ "$(state '.windows[0].subtitle')" == ACME-1/Try-It ]] || fail "the title bar does not show the branch of the new worktree"
[[ "$(state "[.worktrees[] | select(.path == \"$created\")][0].branch")" == ACME-1/Try-It ]] || fail "state does not report the branch of the new worktree"
[[ "$(state "[.terminals[] | select(.worktree == \"$created\")] | length")" == 1 ]] || fail "worktree.create did not open one terminal in the worktree"
check_terminal "$created" command='pwd -P'

must_fail --timeout 60 worktree.create name=ACME-1/Try-It
must_fail worktree.create name=///
must_fail --timeout 60 worktree.create "project=$panes_project" name=outside-git
must_fail --timeout 60 worktree.create name=main
must_fail --timeout 60 worktree.create name=a..b
[[ ! -e "$KELPIE_WORKSPACES/app/main" && ! -e "$KELPIE_WORKSPACES/app/a..b" ]] || fail "a worktree.create with a bad branch name left a folder"
# Jira stays offline here: smoke never sets an email or a token, so no Keychain item is read or written.
must_fail settings.set key=jira.token value=x
[[ "$(state '.settings.values["jira.token"]')" == null ]] && ! grep -qs jira.token "$KELPIE_SETTINGS" || fail "settings.set stored the Jira token"
bin/kelpie invoke settings.set key=jira.site value=https://ACME.atlassian.net/jira >/dev/null || fail "settings.set of jira.site failed"
[[ "$(state '.settings.values["jira.site"]')" == acme.atlassian.net ]] || fail "jira.site did not keep only the lowercased host of the link"
must_fail settings.set key=jira.site value="not a host"
[[ "$(state '.settings.values["jira.site"]')" == acme.atlassian.net ]] || fail "a rejected jira.site changed the value"
[[ "$(state '.settings.jira.hasToken')" == false ]] || fail "state reports a Jira token that was never saved"
workspace_folders="$(ls -A "$KELPIE_WORKSPACES/app")"
fails_with "add the site, email and token" --timeout 60 worktree.create issue=https://acme.atlassian.net/browse/ACME-7
[[ "$(ls -A "$KELPIE_WORKSPACES/app")" == "$workspace_folders" ]] || fail "a worktree.create from a link without a token left a folder"
bin/kelpie invoke --timeout 60 worktree.create issue=ACME-2 >/dev/null || fail "worktree.create from a bare key without a token failed"
keyed="$(cd "$KELPIE_WORKSPACES/app/acme-2" && pwd -P)" || fail "worktree.create from a bare key made no acme-2 folder"
[[ "$(state "[.worktrees[] | select(.path == \"$keyed\")][0].branch")" == ACME-2 ]] || fail "a bare key without a token did not name the branch by its key"
must_fail worktree.create name=x issue=ACME-3
must_fail worktree.create
[[ "$(state '[.worktrees[] | select(.jiraIssue != null)] | length')" == 0 ]] || fail "a worktree reports a Jira issue without credentials"
fails_with "the Scratchpad has no Jira issue" jiraIssue.open space=scratchpad
fails_with "this space has no Jira issue" jiraIssue.open "space=$keyed"
fails_with "this space has no Jira issue" jiraIssue.open "space=$repo_project"
fails_with bogus jiraIssue.open space=scratchpad bogus=1
[[ -z "$(state '.windows[0].issuePanel // empty')" ]] || fail "state reports the Issue section while the inspector hides it"
bin/kelpie invoke inspector.select section=issue >/dev/null || fail "inspector.select of the Issue section failed"
bin/kelpie invoke --timeout 60 space.select "space=$keyed" >/dev/null || fail "space.select of the keyed worktree failed"
wait_state '.windows[0].issuePanel.absence' notConfigured "the Issue section of a keyed branch without Jira credentials did not ask for Settings"
bin/kelpie invoke --timeout 60 space.select "space=$repo_project" >/dev/null || fail "space.select of the repository project failed"
wait_state '.windows[0].issuePanel.absence' noIssue "the Issue section of a branch without a key did not say it names no issue"
bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select of the Scratchpad failed"
wait_state '.windows[0].issuePanel.absence' scratchpad "the Issue section did not say the Scratchpad has no issue"
fails_with "the Scratchpad has no issue" issue.open space=scratchpad
fails_with "this space has no issue" issue.open "space=$keyed" issue=ACME-1
fails_with bogus issue.open space=scratchpad bogus=1
bin/kelpie invoke inspector.toggle >/dev/null || fail "inspector.toggle failed after the Issue section"
sleep 1
bin/kelpie invoke --timeout 60 worktree.delete "worktree=$keyed" force=true >/dev/null || fail "worktree.delete of the keyed worktree failed"
[[ ! -e "$keyed" && -z "$(repo_git branch --list ACME-2)" ]] || fail "worktree.delete kept the keyed worktree or its branch"
bin/kelpie invoke settings.reset key=jira.site >/dev/null || fail "settings.reset of jira.site failed"
[[ "$(state '.settings.values | length')" == 0 ]] || fail "settings.reset left the Jira site set"
bin/kelpie invoke --timeout 60 space.select "space=$created" >/dev/null || fail "space.select of the new worktree after the Jira checks failed"
must_fail pullRequest.preview space=scratchpad
must_fail pullRequest.preview "space=$created"
[[ -z "$(state '.windows[0].pullRequestCard // empty')" ]] || fail "a space without a pull request showed the pull request card"
[[ -z "$(state '.windows[0].pullRequestPanel // empty')" ]] || fail "state reports the Pull Request section while the inspector hides it"
bin/kelpie invoke inspector.select section=pullRequest >/dev/null || fail "inspector.select of the Pull Request section failed"
sleep 1
# The repository has no GitHub origin, so the sidebar's answer for the new branch is no pull request.
wait_state '.windows[0].pullRequestPanel.absence' noPullRequest "the Pull Request section of a worktree without a GitHub origin did not say it has none"
must_fail pullRequest.open "space=$created" check=x
must_fail pullRequest.open "space=$created" comment=x
must_fail pullRequest.open "space=$created" link=https://example.com
bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select of the Scratchpad failed"
wait_state '.windows[0].pullRequestPanel.absence' scratchpad "the Pull Request section did not say the Scratchpad has no pull request"
bin/kelpie invoke --timeout 60 space.select "space=$created" >/dev/null || fail "space.select of the new worktree failed"
bin/kelpie invoke inspector.toggle >/dev/null || fail "inspector.toggle failed after the Pull Request section"
sleep 1
[[ "$(state '.windows[0].isInspectorVisible')" == false ]] || fail "inspector.toggle did not hide the Pull Request section"
# The Source Control section lists the worktree's work, and a diff opens beside the terminal without taking its keys.
created_git() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -c user.name=Kelpie -c user.email=kelpie@example.invalid -C "$created" "$@"; }
[[ -z "$(state '.windows[0].sourceControlPanel // empty')" ]] || fail "state reports the Source Control section while the inspector hides it"
printf 'one\ntwo\n' >"$created/notes.txt"
printf 'a\n' >"$created/other.txt"
created_git add notes.txt other.txt && created_git commit -q -m "add notes" || fail "the commit in the new worktree failed"
commit="$(created_git rev-parse HEAD)"
{ printf 'one\nTWO\n'; seq 1 60; } >"$created/notes.txt"
seq 1 80 | sed 's/^/b /' >"$created/other.txt"
keys="$(state '[.terminals[] | select(.isFocused)][0].id')"
bin/kelpie invoke inspector.select section=sourceControl >/dev/null || fail "inspector.select of the Source Control section failed"
sleep 1
wait_state '.windows[0].sourceControlPanel.uncommitted.files | map(.path) | join(" ")' "notes.txt other.txt" "the Source Control section did not list the uncommitted files"
wait_state '.windows[0].sourceControlPanel.commits[0].subject' "add notes" "the Source Control section did not list the commit of the branch"
# A review holds every file of its scope. A file of the same scope only scrolls it, and Previous and Next scroll file to file.
bin/kelpie invoke diff.open "path=$created/notes.txt" scope=uncommitted >/dev/null || fail "diff.open failed"
diff_tab="$(state '[.documents[] | select(.kind == "diff")][0].id')"
wait_text "$diff_tab" "+TWO"
wait_state ".documents[] | select(.id == $diff_tab) | .files | join(\" \")" "notes.txt other.txt" "the review did not hold every uncommitted file"
[[ "$(state ".documents[] | select(.id == $diff_tab) | .isPreview")" == true ]] || fail "diff.open did not open a preview tab"
[[ "$(state '[.terminals[] | select(.isFocused)][0].id')" == "$keys" ]] || fail "diff.open took the keys from the terminal"
bin/kelpie invoke diff.open "path=$created/other.txt" scope=uncommitted >/dev/null || fail "a second diff.open failed"
wait_state ".documents[] | select(.id == $diff_tab) | .topFile" other.txt "diff.open of a file in the same review did not scroll to it"
[[ "$(state '[.documents[] | select(.kind == "diff")] | length')" == 1 ]] || fail "a second diff.open did not reuse the review"
bin/kelpie invoke diff.previous "terminal=$diff_tab" >/dev/null || fail "diff.previous failed"
wait_state ".documents[] | select(.id == $diff_tab) | .topFile" notes.txt "diff.previous did not scroll to the previous file"
printf 'THREE\n' >>"$created/notes.txt"
wait_text "$diff_tab" "+THREE"
bin/kelpie invoke diff.next "terminal=$diff_tab" >/dev/null || fail "diff.next failed"
wait_state ".documents[] | select(.id == $diff_tab) | .topFile" other.txt "diff.next did not scroll to the next file"
must_fail diff.open "path=$created/notes.txt" scope=commit
must_fail diff.open path=notes.txt scope=branch
must_fail diff.open path=/elsewhere/notes.txt scope=branch
bin/kelpie invoke diff.keep "terminal=$diff_tab" >/dev/null || fail "diff.keep failed"
[[ "$(state ".documents[] | select(.id == $diff_tab) | .isPreview // false")" == false ]] || fail "diff.keep did not keep the tab"
# Side by side shows the same review at the same file, keeps its patch, and steps file to file. Every review follows the setting.
[[ "$(state ".documents[] | select(.id == $diff_tab) | .layout")" == unified ]] || fail "a review does not start unified"
patch="$(bin/kelpie text --terminal "$diff_tab")"
bin/kelpie invoke settings.set key=diff.layout value=split >/dev/null || fail "settings.set of diff.layout failed"
wait_state ".documents[] | select(.id == $diff_tab) | .layout" split "the review did not switch to side by side"
[[ "$(state ".documents[] | select(.id == $diff_tab) | .topFile")" == other.txt ]] || fail "side by side lost the file at the top"
[[ "$(bin/kelpie text --terminal "$diff_tab")" == "$patch" ]] || fail "side by side changed the patch of the review"
bin/kelpie invoke diff.previous "terminal=$diff_tab" >/dev/null || fail "diff.previous failed side by side"
wait_state ".documents[] | select(.id == $diff_tab) | .topFile" notes.txt "diff.previous did not scroll side by side"
bin/kelpie invoke settings.reset key=diff.layout >/dev/null || fail "settings.reset of diff.layout failed"
wait_state ".documents[] | select(.id == $diff_tab) | .layout" unified "the review did not return to unified"
# Editor settings restyle the open review in place: its patch stays, and a theme outside the list is refused.
for setting in editor.font-size=20 editor.theme-dark=dracula editor.wrap-lines=false editor.invisibles=all; do
    bin/kelpie invoke settings.set "key=${setting%%=*}" "value=${setting#*=}" >/dev/null || fail "settings.set of ${setting%%=*} failed"
done
must_fail settings.set key=editor.theme-dark value=no-such-theme
# The editor reads the bundled VS Code files, so a Ghostty-only theme stays in the terminal rows, and no import exists yet.
bin/kelpie invoke settings.set key=editor.theme-light value=rose-pine-dawn >/dev/null || fail "settings.set of a bundled VS Code theme failed"
must_fail settings.set key=editor.theme-dark value=nord-light
bin/kelpie invoke settings.set key=terminal.theme-dark value=nord-light >/dev/null || fail "settings.set of a terminal-only theme failed"
[[ "$(state '.settings.themes.extensions | length')" == 0 ]] || fail "state reports an imported theme before any import"
must_fail theme.add url=https://example.com/owner/repo
[[ "$(state '.settings.themes.problem')" == "give the URL of a GitHub repository, such as https://github.com/owner/repo" ]] \
    || fail "theme.add did not say why it refused a URL outside GitHub"
must_fail theme.remove extension=nobody.nothing
for key in editor.theme-light terminal.theme-dark; do
    bin/kelpie invoke settings.reset "key=$key" >/dev/null || fail "settings.reset of $key failed"
done
[[ "$(bin/kelpie text --terminal "$diff_tab")" == "$patch" ]] || fail "the editor settings changed the patch of the review"
# With whitespace ignored, an indent-only change stays in the review text, which git apply still takes.
printf 'x\n' >"$created/space.txt"
created_git add space.txt && created_git commit -q -m "add space" || fail "the commit of space.txt failed"
printf '  x\n' >"$created/space.txt"
bin/kelpie invoke settings.set key=diff.ignore-whitespace value=true >/dev/null || fail "settings.set of diff.ignore-whitespace failed"
sleep 1
wait_text "$diff_tab" "+  x"
wait_state ".documents[] | select(.id == $diff_tab) | .files | join(\" \")" "notes.txt other.txt space.txt" "the review did not list the indent-only file"
whitespace_patch="$(mktemp -d)/whitespace.patch"
bin/kelpie text --terminal "$diff_tab" | jq -r .text >"$whitespace_patch"
created_git apply -R --check "$whitespace_patch" || fail "the review text with whitespace ignored is not a patch git apply takes"
printf 'x\n' >"$created/space.txt"
for key in editor.font-size editor.theme-dark editor.wrap-lines editor.invisibles diff.ignore-whitespace; do
    bin/kelpie invoke settings.reset "key=$key" >/dev/null || fail "settings.reset of $key failed"
done
# The root opens a commit's review at its top, in a new preview beside the kept review, and another scope retargets that preview.
bin/kelpie invoke diff.open "path=$created" scope=commit "commit=$commit" >/dev/null || fail "diff.open of a commit's review failed"
wait_state '[.documents[] | select(.kind == "diff" and .isPreview == true)][0].files | join(" ")' "notes.txt other.txt" "the commit's review did not hold its files"
commit_tab="$(state '[.documents[] | select(.kind == "diff" and .isPreview == true)][0].id')"
[[ "$(state ".documents[] | select(.id == $commit_tab) | .title")" == "${commit:0:7} · 2 files" ]] || fail "the commit's review was not titled by its hash and file count"
bin/kelpie invoke diff.open "path=$created/notes.txt" scope=branch >/dev/null || fail "diff.open of the branch review failed"
wait_state ".documents[] | select(.id == $commit_tab) | .scope" branch "a file of another scope did not retarget the preview"
[[ "$(state '[.documents[] | select(.kind == "diff")] | length')" == 2 ]] || fail "a file of another scope opened a third review"
bin/kelpie invoke inspector.toggle >/dev/null || fail "inspector.toggle failed after the Source Control section"
sleep 1
# A reader scrolls to a heading, follows only the links it shows, and renders its file again when it changes.
# The files live outside the worktree, so its uncommitted review keeps the files it had.
reading="$(cd "$(mktemp -d)" && pwd -P)"
{ printf -- '---\nstatus: draft\n---\n# Guide\n\nSee [usage](other.md#usage).\n\n## Install\n\n'; for i in $(seq 80); do printf 'Step %s.\n\n' "$i"; done; } >"$reading/guide.md"
{ printf '# Other\n\n'; for i in $(seq 60); do printf 'Intro %s.\n\n' "$i"; done; printf '## Usage\n\n'; for i in $(seq 80); do printf 'Use %s.\n\n' "$i"; done; } >"$reading/other.md"
bin/kelpie invoke markdown.open "path=$reading/guide.md" >/dev/null || fail "markdown.open failed"
reader="$(state '[.documents[] | select(.kind == "markdown")][0].id')"
[[ "$(state ".documents[] | select(.id == $reader) | .title")" == guide.md ]] || fail "the reader was not titled by its file"
wait_text "$reader" "## Install"
bin/kelpie invoke markdown.open "path=$reading/guide.md" heading=install >/dev/null || fail "markdown.open of a heading failed"
wait_state ".documents[] | select(.id == $reader) | .topHeading" install "markdown.open did not scroll the reader to its heading"
[[ "$(state '[.documents[] | select(.kind == "markdown")] | length')" == 1 ]] || fail "a second markdown.open did not reuse the reader"
bin/kelpie invoke markdown.follow "terminal=$reader" "link=file://$reading/other.md#usage" >/dev/null || fail "markdown.follow of a link the reader shows failed"
other_reader="$(state '[.documents[] | select(.kind == "markdown" and .title == "other.md")][0].id')"
wait_state ".documents[] | select(.id == $other_reader) | .topHeading" usage "markdown.follow did not open the other file at its heading"
must_fail markdown.follow "terminal=$reader" link=https://example.com/absent
printf '\nAppended line.\n' >>"$reading/guide.md"
wait_text "$reader" "Appended line."

# A browser tab loads a local server, moves through its history, clears its data and refuses other schemes.
# A named host, unlike 127.0.0.1, needs the App Transport Security exception in Info.plist, so the smoke uses one.
site="$(mktemp -d)"
printf '<title>Smoke Home</title><p>Browser smoke page</p>\n' >"$site/index.html"
printf '<title>Smoke Next</title><p>Second page</p>\n' >"$site/next.html"
web_port="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
python3 -m http.server "$web_port" --bind ::1 --directory "$site" >/dev/null 2>&1 &
web=$!
for _ in $(seq 50); do curl -s -g -o /dev/null "http://smoke.localhost:$web_port/" && break; sleep 0.1; done
home_url="http://smoke.localhost:$web_port/"
bin/kelpie invoke browser.open "url=$home_url" >/dev/null || fail "browser.open failed"
browser="$(state '[.documents[] | select(.kind == "browser")][0].id')"
wait_state ".documents[] | select(.id == $browser) | .title" "Smoke Home" "the browser tab did not show the page title"
wait_state ".documents[] | select(.id == $browser) | .isLoading" false "the browser tab kept loading"
wait_text "$browser" "Browser smoke page"
bin/kelpie invoke browser.load "terminal=$browser" "url=smoke.localhost:$web_port/next.html" >/dev/null || fail "browser.load failed"
wait_state ".documents[] | select(.id == $browser) | .title" "Smoke Next" "browser.load did not load the second page"
wait_state ".documents[] | select(.id == $browser) | .canGoBack" true "the browser tab could not go back after a second page"
bin/kelpie invoke browser.back "terminal=$browser" >/dev/null || fail "browser.back failed"
wait_state ".documents[] | select(.id == $browser) | .location" "$home_url" "browser.back did not return to the first page"
bin/kelpie invoke browser.reload "terminal=$browser" >/dev/null || fail "browser.reload failed"
wait_state ".documents[] | select(.id == $browser) | .isLoading" false "browser.reload kept loading"
bin/kelpie invoke browser.clearData "terminal=$browser" >/dev/null || fail "browser.clearData failed"
[[ "$(state ".documents[] | select(.id == $browser) | .problem")" == null ]] || fail "a working page reported a problem"
[[ "$(state ".documents[] | select(.id == $browser) | .inspector")" == hidden ]] || fail "a new browser tab did not report its inspector as hidden"
must_fail browser.open url=file:///etc/hosts
must_fail browser.load "terminal=$browser" "url=javascript:alert(1)"
must_fail browser.reload "terminal=$reader"
# A fixture extension, written here so smoke needs no network. Its content script marks the local pages with the value its worker
# stored at install, its badge counts the tabs that tabs.query sees, and a relaunch must keep its id, grants and storage.
# WebKit can fire onInstalled again when an extension is turned back on, so the worker stores its value only once.
fixture="$(mktemp -d)/probe"
mkdir -p "$fixture"
cat >"$fixture/manifest.json" <<'MANIFEST'
{"manifest_version": 3, "name": "Smoke Probe", "version": "1.0", "permissions": ["storage", "tabs"],
 "host_permissions": ["http://smoke.localhost/*"], "options_page": "options.html",
 "action": {"default_title": "Smoke Probe", "default_popup": "popup.html"},
 "content_scripts": [{"matches": ["http://smoke.localhost/*"], "js": ["content.js"], "run_at": "document_end"}],
 "background": {"service_worker": "background.js"}}
MANIFEST
cat >"$fixture/background.js" <<'WORKER'
browser.runtime.onInstalled.addListener(() => browser.storage.local.get('kept').then((v) => v.kept ?? browser.storage.local.set({ kept: String(Date.now()) })));
browser.tabs.query({}).then((tabs) => browser.action.setBadgeText({ text: String(tabs.length) }));
WORKER
cat >"$fixture/content.js" <<'CONTENT'
const show = (value) => {
    document.getElementById('probe')?.remove();
    const mark = Object.assign(document.createElement('p'), { id: 'probe', textContent: `probe:${browser.runtime.id}:${value}` });
    document.body.append(mark);
    document.title = mark.textContent;
};
browser.storage.local.get('kept').then((stored) => show(stored.kept ?? 'none'));
browser.storage.onChanged.addListener((changes) => { if (changes.kept) show(changes.kept.newValue); });
CONTENT
printf '<title>Probe Options</title><p>Probe options</p>\n' >"$fixture/options.html"
printf '<title>Probe Popup</title><p>Probe popup</p>\n' >"$fixture/popup.html"
must_fail extension.install "path=$fixture"
[[ "$(state '.extensions | length')" == 0 ]] || fail "extension.install without grant=all installed the extension"
bin/kelpie invoke extension.install "path=$fixture" grant=all >/dev/null || fail "extension.install failed"
probe="$(state '.extensions[0].id')"
wait_state '.extensions[0].loaded' true "the fixture extension did not load"
browser_tabs="$(state '[.documents[] | select(.kind == "browser")] | length')"
wait_state '.extensions[0].badge' "$browser_tabs" "the badge did not count the tabs that tabs.query sees"
bin/kelpie invoke browser.reload "terminal=$browser" >/dev/null || fail "browser.reload after the install failed"
for _ in $(seq 50); do [[ "$(state ".documents[] | select(.id == $browser) | .title")" =~ ^probe:$probe:[0-9]+$ ]] && break; sleep 0.2; done
kept="$(state ".documents[] | select(.id == $browser) | .title")"
wait_text "$browser" "$kept"
[[ "$kept" =~ ^probe:$probe:[0-9]+$ ]] || fail "the content script did not show the stored value: $kept"
bin/kelpie invoke extension.action "extension=$probe" "terminal=$browser" >/dev/null || fail "extension.action failed"
wait_state '.extensionPopup.terminal' "$browser" "the popup of the extension's button did not show for its tab"
[[ "$(state '.extensionPopup.extension')" == "$probe" && "$(state '.extensionPopup.window')" != null ]] || fail "state did not report the popup and its window"
bin/kelpie invoke extension.enable "extension=$probe" enabled=false >/dev/null || fail "extension.enable enabled=false failed"
wait_state '.extensions[0].loaded' false "a disabled extension kept running"
wait_state '.extensionPopup' null "the popup stayed after the extension stopped"
bin/kelpie invoke browser.reload "terminal=$browser" >/dev/null || fail "browser.reload after the disable failed"
wait_state ".documents[] | select(.id == $browser) | .title" "Smoke Home" "the content script still ran after a disable"
bin/kelpie invoke extension.enable "extension=$probe" >/dev/null || fail "extension.enable failed"
wait_state '.extensions[0].loaded' true "the extension did not load again"
grants="$(state '.extensions[0] | [.permissions, .sites] | tostring')"
bin/kelpie invoke extension.options "extension=$probe" >/dev/null || fail "extension.options failed"
options_tab="$(state '[.documents[] | select(.kind == "browser" and (.location | startswith("webkit-extension://")))][0].id')"
wait_state ".documents[] | select(.id == $options_tab) | .title" "Probe Options" "the options page did not open"
scripts/stop.sh "$app" >/dev/null
launch
[[ "$(state '.extensions[0].id')" == "$probe" ]] || fail "the extension id changed across a relaunch"
[[ "$(state '.extensions[0] | [.permissions, .sites] | tostring')" == "$grants" ]] || fail "the grants changed across a relaunch"
wait_state '.extensions[0].loaded' true "the extension did not load after a relaunch"
wait_state ".documents[] | select(.id == $options_tab) | .title" "Probe Options" "the options tab did not come back after a relaunch"
bin/kelpie invoke terminal.select "terminal=$browser" >/dev/null || fail "terminal.select of the browser tab after the relaunch failed"
for _ in $(seq 50); do [[ "$(state ".documents[] | select(.id == $browser) | .title")" == "$kept" ]] && break; sleep 0.2; done
shown="$(state ".documents[] | select(.id == $browser) | .title")"
[[ "$shown" == "$kept" ]] || fail "the stored value did not survive a relaunch: $kept before, $shown after"
bin/kelpie invoke extension.remove "extension=$probe" >/dev/null || fail "extension.remove failed"
[[ "$(state '.extensions | length')" == 0 ]] || fail "extension.remove kept the extension"
[[ "$(state "[.documents[] | select(.id == $options_tab)] | length")" == 0 ]] || fail "extension.remove left its options tab"
[[ ! -e "$KELPIE_EXTENSIONS/packages/$probe" ]] || fail "extension.remove kept the package"
bin/kelpie invoke --timeout 60 space.select "space=$created" >/dev/null || fail "space.select of the new worktree after the readers failed"
printf '#!/bin/sh\nsleep 2\n' >"$repo/.git/hooks/post-checkout"
chmod +x "$repo/.git/hooks/post-checkout"
bin/kelpie invoke --timeout 60 worktree.create name=slow >/dev/null &
slow=$!
sleep 1
must_fail --timeout 60 worktree.create name=while-busy
wait "$slow" || fail "the slow worktree.create failed"
rm "$repo/.git/hooks/post-checkout"
[[ "$(repo_git worktree list | wc -l | tr -d ' ')" == 3 && ! -e "$KELPIE_WORKSPACES/app/while-busy" ]] || fail "a failed worktree.create added a worktree"

outside="$(mktemp -d)/outside"
repo_git worktree add -q --detach "$outside" main
outside="$(cd "$outside" && pwd -P)"
bin/kelpie invoke space.select "space=$outside" >/dev/null || fail "space.select of a worktree made outside Kelpie failed"
[[ "$(state .selectedWorktree)" == "$outside" ]] || fail "space.select did not select the outside worktree"
[[ "$(state '.windows[0].subtitle')" == "detached at $(repo_git rev-parse --short=7 main)" ]] || fail "the title bar does not show the commit of a detached worktree"
outside_terminal="$(open_terminal command='exec sleep 300')"
repo_git worktree remove --force "$outside"
bin/kelpie invoke space.select "space=$repo_project" >/dev/null || fail "space.select of the repository failed"
[[ "$(state "[.worktrees[] | select(.path == \"$outside\")][0].isMissing")" == true ]] || fail "a worktree removed outside Kelpie lost its row while its terminal runs"
has_terminal "$outside_terminal" || fail "removing a worktree outside Kelpie ended its terminal"

bin/kelpie invoke --timeout 60 worktree.create name=doomed >/dev/null || fail "worktree.create before the delete checks failed"
doomed="$(cd "$KELPIE_WORKSPACES/app/doomed" && pwd -P)" || fail "worktree.create made no doomed folder"
doomed_terminal="$(newest)"
repo_git -C "$doomed" switch -q -c merged-work
repo_git -C "$doomed" switch -q -c open-work
echo open >"$doomed/open.txt"
repo_git -C "$doomed" add open.txt
repo_git -C "$doomed" commit -q -m open
echo dirt >"$doomed/dirt.txt"
must_fail --timeout 60 worktree.delete "worktree=$doomed"
[[ -d "$doomed" && -n "$(repo_git branch --list open-work)" ]] && has_terminal "$doomed_terminal" || fail "a refused worktree.delete changed something"
[[ "$(state "[.worktrees[] | select(.path == \"$doomed\")][0].isDeleting")" == false ]] || fail "a refused worktree.delete left its row deleting"
must_fail --timeout 60 worktree.delete "worktree=$doomed" branches=main force=true
must_fail worktree.delete "worktree=$repo" force=true
must_fail worktree.delete "worktree=$KELPIE_WORKSPACES/app/never" force=true
bin/kelpie invoke --timeout 60 worktree.delete "worktree=$doomed" force=true >/dev/null || fail "worktree.delete failed"
[[ ! -e "$doomed" ]] || fail "worktree.delete kept the folder"
! has_terminal "$doomed_terminal" || fail "worktree.delete left the terminal of the worktree running"
[[ -z "$(repo_git branch --list doomed merged-work open-work)" ]] || fail "worktree.delete kept the branches of the worktree"
[[ "$(state .selectedWorktree)" == null && "$(state .selectedProject)" == "$repo_project" ]] || fail "worktree.delete did not select the repository"
[[ "$(state "[.worktrees[] | select(.path == \"$doomed\")] | length")" == 0 ]] || fail "worktree.delete kept the row"
bin/kelpie invoke --timeout 60 worktree.create name=lone >/dev/null || fail "worktree.create before the detached delete check failed"
lone="$(cd "$KELPIE_WORKSPACES/app/lone" && pwd -P)" || fail "worktree.create made no lone folder"
repo_git -C "$lone" switch -q --detach
echo lone >"$lone/lone.txt"
repo_git -C "$lone" add lone.txt
repo_git -C "$lone" commit -q -m lone
must_fail --timeout 60 worktree.delete "worktree=$lone"
[[ -d "$lone" ]] || fail "worktree.delete dropped a commit only a detached HEAD held without force"
bin/kelpie invoke --timeout 60 worktree.delete "worktree=$lone" force=true >/dev/null || fail "worktree.delete of a detached worktree with force failed"
[[ ! -e "$lone" && -z "$(repo_git branch --list lone)" ]] || fail "worktree.delete with force kept the detached worktree or its branch"
bin/kelpie invoke --timeout 60 worktree.delete "worktree=$outside" force=true >/dev/null || fail "worktree.delete of a worktree git no longer lists failed"
! has_terminal "$outside_terminal" || fail "worktree.delete left the terminal of an unlisted worktree running"
[[ "$(state "[.worktrees[] | select(.path == \"$outside\")] | length")" == 0 ]] || fail "worktree.delete kept the row of an unlisted worktree"
fading_status="$(mktemp -d)/slow-status.sh"
printf '#!/bin/sh\nsleep 3\nexit 1\n' >"$fading_status" && chmod +x "$fading_status"
bin/kelpie invoke --timeout 60 worktree.create name=fading >/dev/null || fail "worktree.create before the deleting checks failed"
fading="$(cd "$KELPIE_WORKSPACES/app/fading" && pwd -P)" || fail "worktree.create made no fading folder"
fading_terminal="$(newest)"
repo_git config core.fsmonitor "$fading_status"
bin/kelpie invoke --timeout 60 worktree.delete "worktree=$fading" >/dev/null &
deleting=$!
wait_state "[.worktrees[] | select(.path == \"$fading\")][0].isDeleting" true "a worktree being deleted did not report isDeleting"
[[ "$(state .selectedWorktree)" == null && "$(state .selectedProject)" == "$repo_project" ]] || fail "a worktree being deleted stayed selected"
must_fail space.select "space=$fading"
must_fail terminal.select "terminal=$fading_terminal"
[[ "$(state .selectedWorktree)" == null ]] || fail "a worktree being deleted could be selected"
wait "$deleting" || fail "worktree.delete of a fading worktree failed"
repo_git config --unset core.fsmonitor
[[ "$(state "[.worktrees[] | select(.path == \"$fading\")] | length")" == 0 ]] || fail "worktree.delete kept the row of a fading worktree"

bin/kelpie invoke space.select "space=$created" >/dev/null || fail "space.select of the new worktree failed"
bin/kelpie invoke settings.set key=diff.layout value=split >/dev/null || fail "settings.set of diff.layout before the relaunch failed"
launch
wait_state .selectedWorktree "$created" "the selected worktree did not survive a relaunch"
[[ "$(state "[.documents[] | select(.id == $diff_tab and .kind == \"diff\")] | length")" == 1 ]] || fail "the review did not survive a relaunch"
wait_state ".documents[] | select(.id == $diff_tab) | .files | join(\" \")" "notes.txt other.txt" "the restored review did not read its files"
wait_text "$diff_tab" "+b 80"
[[ "$(state "[.documents[] | select(.id == $reader and .kind == \"markdown\")] | length")" == 1 ]] || fail "the reader did not survive a relaunch"
[[ "$(state ".documents[] | select(.id == $browser and .kind == \"browser\") | .location")" == "$home_url" ]] || fail "the browser tab did not survive a relaunch at its page"
wait_text "$reader" "Appended line."
wait_state ".documents[] | select(.id == $diff_tab) | .layout" split "side by side did not survive a relaunch"
bin/kelpie invoke settings.reset key=diff.layout >/dev/null || fail "settings.reset of diff.layout after the relaunch failed"
worktree_terminal="$(open_terminal command='exec sleep 300')"
bin/kelpie invoke project.remove "project=$repo_project" force=true >/dev/null || fail "project.remove of the repository failed"
! has_terminal "$worktree_terminal" || fail "project.remove left a worktree terminal running"
[[ -d "$created" ]] || fail "project.remove deleted a worktree folder"

files_repo="$(mktemp -d)/files"
mkdir -p "$files_repo/src" "$files_repo/build" "$files_repo/.github"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$files_repo" init -q -b main
printf 'build/\n' >"$files_repo/.gitignore"
touch "$files_repo/src/SetAsDefault.tsx" "$files_repo/build/out.o" "$files_repo/.github/ci.yml"
bin/kelpie invoke project.add "path=$files_repo" >/dev/null || fail "project.add for the Files checks failed"
files_project="$(state '.selectedProject')"
bin/kelpie invoke inspector.select section=files >/dev/null || fail "inspector.select of the Files section failed"
rows='.windows[0].filesPanel.rows | join(" ")'
wait_state "$rows" '.github/ src/ .gitignore' "the Files section did not list the folder without its ignored files"
bin/kelpie invoke files.filter query=asd >/dev/null || fail "files.filter failed"
wait_state "$rows" 'src/ src/SetAsDefault.tsx' "files.filter did not show the match under its folder"
[[ "$(state '.windows[0].filesPanel.matchCount')" == 1 ]] || fail "files.filter did not count one match"
bin/kelpie invoke files.filter >/dev/null || fail "files.filter without a query failed"
wait_state "$rows" '.github/ src/ .gitignore' "clearing the filter did not bring back the tree"
bin/kelpie invoke settings.set key=files.show-hidden value=false >/dev/null || fail "settings.set of files.show-hidden failed"
wait_state "$rows" 'src/' "turning off hidden files left dot files in the Files section"
bin/kelpie invoke settings.set key=files.show-ignored value=true >/dev/null || fail "settings.set of files.show-ignored failed"
wait_state "$rows" 'build/ src/' "turning on ignored files did not show the ignored folder"
bin/kelpie invoke settings.reset key=files.show-hidden >/dev/null || fail "settings.reset of files.show-hidden failed"
bin/kelpie invoke settings.reset key=files.show-ignored >/dev/null || fail "settings.reset of files.show-ignored failed"
touch "$files_repo/notes.md"
bin/kelpie invoke files.refresh >/dev/null || fail "files.refresh failed"
wait_state "$rows" '.github/ src/ .gitignore notes.md' "files.refresh did not show a new file"
must_fail files.openWith app=com.apple.Terminal
must_fail files.filter query=x path=/etc
bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select of the Scratchpad for the Files checks failed"
must_fail files.filter query=x
must_fail files.refresh
must_fail files.showInFinder
bin/kelpie invoke project.remove "project=$files_project" >/dev/null || fail "project.remove after the Files checks failed"
bin/kelpie invoke inspector.toggle >/dev/null || fail "inspector.toggle after the Files checks failed"
sleep 1

bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select before the session checks failed"
child_terminal="$(open_terminal command="sh -c 'echo child-\$\$; exec sleep 300'")"
wait_text "$child_terminal" child-
child="$(bin/kelpie text --terminal "$child_terminal" | jq -r .text | grep -Eo 'child-[0-9]+' | head -n 1 | cut -d- -f2)"
bin/kelpie invoke pane.split direction=right command='exec sleep 300' >/dev/null || fail "pane.split before the relaunch failed"
split_terminal="$(newest)"
# A script stands in for Claude Code: it runs the bundled report tool from a real terminal, as the plugin hooks do.
agent_gates="$(dirname "$KELPIE_SESSIONS")/agent"
mkdir -p "$agent_gates"
cat > "$agent_gates/agent.sh" <<'AGENT'
report() { printf '{"session_id":"smoke","hook_event_name":"%s"}' "$1" | "$KELPIE_SESSION_TOOL" report claude $$; }
gate() { until [ -e "$GATES/$1" ]; do sleep 0.1; done; }
printf 'plugins=%s=end\n' "$CLAUDE_CODE_PLUGIN_DIRS"
report UserPromptSubmit
gate stop
report Stop
gate end
report SessionEnd
exec sleep 300
AGENT
agent_terminal="$(open_terminal command="bash '$agent_gates/agent.sh'" "env.GATES=$agent_gates" env.CLAUDE_CODE_PLUGIN_DIRS=/smoke/own)"
wait_text "$agent_terminal" "plugins=/smoke/own:"
wait_text "$agent_terminal" "/Contents/Resources/kelpie-claude-plugin=end"
agent_state() { terminal "$agent_terminal" ".agent.$1"; }
wait_state "[.terminals[] | select(.id == $agent_terminal)][0].agent.state" running "the agent of terminal $agent_terminal never showed running"
[[ "$(agent_state kind)" == claude ]] || fail "the agent of terminal $agent_terminal is not claude"
touch "$agent_gates/stop"
wait_state "[.terminals[] | select(.id == $agent_terminal)][0].agent.state" done "the agent of terminal $agent_terminal never showed done"
agent_since="$(agent_state since)"
bin/kelpie invoke terminal.select "terminal=$child_terminal" >/dev/null || fail "terminal.select before the relaunch failed"
session_of() { terminal "$1" .session; }
record_child() { jq -r .childPID "$KELPIE_SESSIONS/$(session_of "$1").json" 2>/dev/null; }
layout_state() {
    bin/kelpie state | jq -c '{terminals: [.terminals[] | select(.project == null) | {id, pane, session}], layouts: [.layouts[] | select(.project == null)], focused: [.terminals[] | select(.isFocused) | .id]}'
}
before="$(layout_state)"
[[ "$(record_child "$child_terminal")" == "$child" ]] || fail "the session record does not name the child of terminal $child_terminal"
wait_for_app_exit() {
    for _ in $(seq 50); do kill -0 "$1" 2>/dev/null || break; sleep 0.2; done
    ! kill -0 "$1" 2>/dev/null || fail "app still running 10 s after $2"
}
check_relaunch() {
    launch
    [[ "$(layout_state)" == "$before" ]] || fail "$1 changed the terminals, panes, sessions or focus: $(layout_state)"
    wait_text "$child_terminal" "child-$child"
    kill -0 "$child" 2>/dev/null || fail "$1 ended the terminal child $child"
    [[ "$(record_child "$child_terminal")" == "$child" ]] || fail "$1 did not reconnect terminal $child_terminal to its child"
}

pid="$(bin/kelpie ping | jq -r .pid)"
quit_started="$(date +%s)"
bin/kelpie invoke app.quit >/dev/null || fail "app.quit did not reply before the app exited"
wait_for_app_exit "$pid" app.quit
quit_seconds="$(($(date +%s) - quit_started))"
[[ ! -e "$KELPIE_SOCKET" ]] || fail "socket file left behind after quit"
kill -0 "$child" 2>/dev/null || fail "the terminal child $child did not survive app.quit"
check_relaunch "quit and relaunch"
wait_state "[.terminals[] | select(.id == $agent_terminal)][0].agent.state" done "the done agent did not survive quit and relaunch"
[[ "$(agent_state since)" == "$agent_since" ]] || fail "quit and relaunch changed the time of the agent state"
touch "$agent_gates/end"
wait_state "[.terminals[] | select(.id == $agent_terminal)][0].agent" null "the agent of terminal $agent_terminal stayed after its session ended"

pid="$(bin/kelpie ping | jq -r .pid)"
kill -9 "$pid"
wait_for_app_exit "$pid" "kill -9"
check_relaunch "kill -9 and relaunch"

split_child="$(record_child "$split_terminal")"
split_host="$(jq -r .hostPID "$KELPIE_SESSIONS/$(session_of "$split_terminal").json")"
# A crashed host leaves its tab with "session ended" and no exit code, so the next launch gives it a fresh shell.
kill -9 "$split_host"
for _ in $(seq 50); do kill -0 "$split_host" 2>/dev/null || break; sleep 0.2; done
! kill -0 "$split_host" 2>/dev/null || fail "host $split_host did not die"
wait_text "$split_terminal" "session ended"
[[ "$(terminal "$split_terminal" .exitCode)" == null ]] || fail "a lost session was reported as a program exit"
launch
has_terminal "$split_terminal" || fail "the tab of the crashed host did not come back"
new_split_child=""
for _ in $(seq 25); do new_split_child="$(record_child "$split_terminal")" && break; sleep 0.2; done
[[ -n "$new_split_child" && "$new_split_child" != "$split_child" ]] || fail "the tab of the crashed host did not get a fresh shell"
[[ "$(record_child "$child_terminal")" == "$child" ]] || fail "a host crash touched the other tab"
kill -0 "$child" 2>/dev/null || fail "a host crash ended the child of another tab"

child_session="$(session_of "$child_terminal")"
bin/kelpie invoke terminal.close "terminal=$child_terminal" force=true >/dev/null || fail "terminal.close of the session tab failed"
for _ in $(seq 50); do kill -0 "$child" 2>/dev/null || break; sleep 0.2; done
! kill -0 "$child" 2>/dev/null || fail "terminal.close left the child $child running"
for _ in $(seq 25); do [[ -e "$KELPIE_SESSIONS/$child_session.json" ]] || break; sleep 0.2; done
[[ ! -e "$KELPIE_SESSIONS/$child_session.json" && ! -e "$KELPIE_SESSIONS/$child_session.sock" ]] || fail "terminal.close left the session record or socket"

# A restart ends the hosts, here while the app still runs, then the app starts again. The agent tab resumes with the flags
# it started with. --version makes a real claude exit at once, so the login shell takes the tab without a session.
resume_folder="$(dirname "$KELPIE_SESSIONS")/project"
mkdir -p "$resume_folder"
cat > "$agent_gates/resumable.sh" <<'AGENT'
printf '{"session_id":"smoke-2","hook_event_name":"SessionStart","source":"startup"}' | "$KELPIE_SESSION_TOOL" report claude $$
echo resumable=ready
sleep 300
AGENT
resume_terminal="$(open_terminal command="bash '$agent_gates/resumable.sh' --chrome --version 'a prompt'" "env.CLAUDE_PROJECT_DIR=$resume_folder")"
wait_text "$resume_terminal" "resumable=ready"
wait_state "[.terminals[] | select(.id == $resume_terminal)][0] | (.agent.options // []) | join(\" \")" "--chrome --version" \
    "the agent of terminal $resume_terminal did not report its flags"
running_tabs() { bin/kelpie state | jq -c '[.terminals[] | select(.exitCode == null) | {id, pane, session}]'; }
before_restart="$(running_tabs)"
scripts/end-sessions.sh >/dev/null
wait_text "$resume_terminal" "session ended"
[[ "$(terminal "$resume_terminal" .exitCode)" == null ]] || fail "a host ended by TERM was reported as a program exit"
scripts/stop.sh "$app" >/dev/null
launch
[[ "$(running_tabs)" == "$before_restart" ]] || fail "the restart changed the running tabs: $(running_tabs)"
resume_record="$KELPIE_SESSIONS/$(session_of "$resume_terminal").json"
for _ in $(seq 50); do [[ -e "$resume_record" ]] && break; sleep 0.2; done
[[ "$(jq -r .command "$resume_record")" == "'claude' '--chrome' '--version' '--resume' 'smoke-2';"* ]] \
    || fail "the agent tab did not resume its agent: $(jq -r .command "$resume_record")"
[[ "$(jq -r .folder "$resume_record")" == "$(cd "$resume_folder" && pwd -P)" ]] || fail "the agent did not resume in its project folder"
resume_child="$(jq -r .childPID "$resume_record")"
for _ in $(seq 50); do [[ "$(ps -o args= -p "$resume_child")" == -* ]] && break; sleep 0.2; done
[[ "$(ps -o args= -p "$resume_child")" == -* ]] || fail "the login shell did not take the tab after the agent exited"
# The host names the foreground program once a second, so the exited agent can still guard the tab for a moment.
wait_state "[.terminals[] | select(.id == $resume_terminal)][0].foreground" null "the resumed tab still reported a program at its prompt"
bin/kelpie invoke terminal.close "terminal=$resume_terminal" >/dev/null || fail "terminal.close of the resumed tab failed"

# The copy runs in the background, so a waiting worker would ask macOS for notification permission on the user's screen.
bin/kelpie invoke settings.set key=general.notify-waiting value=false >/dev/null || fail "settings.set of the notifications failed"
crew="$(mktemp -d)/crew"
mkdir "$crew"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$crew" init -q -b main
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -c user.name=Kelpie -c user.email=kelpie@example.invalid -C "$crew" commit -q --allow-empty -m first
bin/kelpie invoke project.add "path=$crew" >/dev/null || fail "project.add of the workers' repository failed"
# The stand-in serves the orchestrator, its workers and new conversations. Only the orchestrator finds kelpie and a socket.
# A worker reports like Claude Code's hooks and prints each typed line. A line ending in finish ends its turn.
# A conversation, started with --add-dir, writes each line and a reply to its transcript. Restart ends its session until a file appears.
transcripts="$KELPIE_CLAUDE_CONFIG/projects/smoke"
mkdir -p "$transcripts"
{
printf '#!/bin/sh\ntranscripts=%q\n' "$transcripts"
cat <<'CLAUDE'
printf "orchestrator=%s=end\n" "$*"
printf "socket=[%s]\n" "$KELPIE_SOCKET"
session=smoke-worker
case " $* " in *" --add-dir "*) session=smoke-conversation ;; esac
report() { printf '{"session_id":"%s","hook_event_name":"%s"}' "${2:-$session}" "$1" | "$KELPIE_SESSION_TOOL" report claude $$; }
[ -z "$KELPIE_SOCKET" ] || {
    [ ! -e smoke-agent ] || report SessionStart smoke-orchestrator
    printf "workers=%s=listed\n" "$(kelpie worker list 2>&1)"
    exec sleep 300
}
report SessionStart
ask='{"session_id":"smoke-worker","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_use_id":"ask-1","tool_input":{"questions":[{"question":"Which colour?","options":[{"label":"Red"},{"label":"Blue"}]}]}}'
turn=0
while IFS= read -r line; do
    printf "got[%s]\n" "$line"
    report UserPromptSubmit
    if [ "$session" != smoke-worker ]; then
        turn=$((turn + 1))
        printf '{"type":"user","uuid":"u%s","timestamp":"2026-11-23T10:00:00Z","message":{"role":"user","content":"%s"}}\n' "$turn" "$line" >>"$transcripts/$session.jsonl"
        printf '{"type":"assistant","uuid":"a%s","timestamp":"2026-11-23T10:00:01Z","message":{"id":"m%s","content":[{"type":"text","text":"Heard %s"}]}}\n' \
            "$turn" "$turn" "$line" >>"$transcripts/$session.jsonl"
    fi
    case "$line" in
        *finish) report Stop ;;
        *ask) printf '%s' "$ask" | "$KELPIE_SESSION_TOOL" report claude $$ ;;
        *restart)
            report SessionEnd
            until [ -e "$transcripts/restart" ]; do sleep 0.1; done
            session=smoke-conversation-2
            report SessionStart
            ;;
    esac
done
CLAUDE
} >"$KELPIE_CLAUDE"
chmod +x "$KELPIE_CLAUDE"

# New Claude Code Conversation starts the stand-in with Kelpie's images folder, and the tab shows its conversation.
bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select of the Scratchpad before a conversation failed"
bin/kelpie invoke conversation.new >/dev/null || fail "conversation.new failed"
conversation_tab="$(newest)"
wait_text "$conversation_tab" "orchestrator=--add-dir $KELPIE_CONVERSATION_IMAGES=end"
conversation_field() { terminal "$conversation_tab" "$1"; }
wait_state ".terminals[] | select(.id == $conversation_tab) | .view" conversation "a new conversation did not show its conversation"
wait_state ".terminals[] | select(.id == $conversation_tab) | .conversationItems" 0 "a conversation without a transcript was not empty"
bin/kelpie invoke conversation.send "terminal=$conversation_tab" text=hello >/dev/null || fail "conversation.send failed"
wait_text "$conversation_tab" "got[hello]"
wait_state ".terminals[] | select(.id == $conversation_tab) | .conversationItems" 2 "the conversation did not show the message and its reply"
bin/kelpie invoke terminal.view "terminal=$conversation_tab" view=terminal >/dev/null || fail "terminal.view to the terminal failed"
[[ "$(conversation_field .view)" == terminal && "$(conversation_field .conversationItems)" == null ]] || fail "terminal.view did not show the terminal"
bin/kelpie invoke terminal.view "terminal=$conversation_tab" view=conversation >/dev/null || fail "terminal.view to the conversation failed"
[[ "$(conversation_field .view)" == conversation ]] || fail "terminal.view did not show the conversation again"
plain_shell="$(open_terminal)"
fails_with "Claude Code is not running" terminal.view "terminal=$plain_shell" view=conversation
fails_with "Claude Code is not running" conversation.send "terminal=$plain_shell" text=hello
bin/kelpie invoke terminal.close "terminal=$plain_shell" force=true >/dev/null || fail "terminal.close of the plain shell failed"
bin/kelpie invoke settings.set key=terminal.skip-conversation-permissions value=true >/dev/null || fail "settings.set of the conversation permissions failed"
bin/kelpie invoke conversation.new >/dev/null || fail "conversation.new that skips permissions failed"
skipping="$(newest)"
wait_text "$skipping" "orchestrator=--dangerously-skip-permissions --settings {\"sandbox\":{\"enabled\":false}} --add-dir $KELPIE_CONVERSATION_IMAGES=end"
bin/kelpie invoke terminal.close "terminal=$skipping" force=true >/dev/null || fail "terminal.close of the skipping conversation failed"
bin/kelpie invoke settings.reset key=terminal.skip-conversation-permissions >/dev/null || fail "settings.reset of the conversation permissions failed"
conversation_session="$(session_of "$conversation_tab")"
scripts/stop.sh "$app" >/dev/null
launch
conversation_tab="$(state ".terminals[] | select(.session == \"$conversation_session\") | .id")"
wait_state ".terminals[] | select(.id == $conversation_tab) | .view" conversation "the conversation did not survive a relaunch"
bin/kelpie invoke conversation.send "terminal=$conversation_tab" text=restart >/dev/null || fail "conversation.send of restart failed"
wait_state ".terminals[] | select(.id == $conversation_tab) | .view" terminal "the tab kept its conversation after Claude Code left"
touch "$transcripts/restart"
wait_state ".terminals[] | select(.id == $conversation_tab) | .view" conversation "the conversation did not come back with Claude Code"
bin/kelpie invoke terminal.close "terminal=$conversation_tab" force=true >/dev/null || fail "terminal.close of the conversation failed"
bin/kelpie invoke space.select space=orchestrator >/dev/null || fail "space.select of the orchestrator failed"
wait_state '.orchestrator.terminals | length' 1 "opening the orchestrator did not start it"
orchestrator_terminal="$(state '.orchestrator.terminals[0]')"
fails_with "starts no Claude Code conversation" conversation.new
[[ "$(state '.orchestrator.isSelected')" == true && "$(state '.windows[0].title')" == Orchestrator ]] || fail "the orchestrator is not the selected space"
wait_text "$orchestrator_terminal" "/Contents/Resources/kelpie-orchestrator-plugin --plugin-dir $KELPIE_ORCHESTRATOR/.kelpie/workflows-plugin --append-system-prompt-file "
wait_text "$orchestrator_terminal" "/kelpie-orchestrator-plugin/system-prompt.md --disallowedTools Edit,Write,NotebookEdit=end"
orchestrator_record="$KELPIE_SESSIONS/$(session_of "$orchestrator_terminal").json"
[[ "$(jq -r .folder "$orchestrator_record")" == "$(cd "$KELPIE_ORCHESTRATOR" && pwd -P)" ]] || fail "the orchestrator did not start in its own folder"
orchestrator_settings="$KELPIE_ORCHESTRATOR/.claude/settings.json"
[[ "$(jq -r '.sandbox.network.allowUnixSockets[0]' "$orchestrator_settings")" == "$(state .orchestrator.socket)" ]] \
    || fail "the orchestrator settings do not allow its socket in the sandbox"
[[ "$(jq -c '.permissions.allow' "$orchestrator_settings")" == '["Bash(kelpie)","Bash(kelpie *)"]' ]] || fail "the orchestrator settings do not allow kelpie"
[[ "$(jq -c '[.sandbox.enabled, .sandbox.allowUnsandboxedCommands]' "$orchestrator_settings")" == '[true,false]' ]] \
    || fail "the orchestrator settings do not keep its shell in the sandbox"
bin/kelpie invoke space.select space=scratchpad >/dev/null || fail "space.select of the Scratchpad after the orchestrator failed"
bin/kelpie invoke space.select space=orchestrator >/dev/null || fail "space.select of the orchestrator the second time failed"
[[ "$(state '.orchestrator.terminals | tostring')" == "[$orchestrator_terminal]" ]] || fail "opening the orchestrator again started another one"

orchestrator_socket="$(state .orchestrator.socket)"
wait_text "$orchestrator_terminal" "socket=[$orchestrator_socket]"
wait_text "$orchestrator_terminal" "workers=[]=listed"
if bin/kelpie state --socket "$orchestrator_socket" >/dev/null 2>&1; then fail "the orchestrator socket answered state"; fi
if bin/kelpie invoke app.quit --socket "$orchestrator_socket" >/dev/null 2>&1; then fail "the orchestrator socket ran app.quit"; fi
bin/kelpie ping >/dev/null || fail "app.quit on the orchestrator socket quit the app"
[[ "$(bin/kelpie commands --socket "$orchestrator_socket" | jq -c '[.[].id]')" == '["worker.start","worker.list","worker.show","worker.send","worker.interrupt","worker.stop","worker.remove","worker.step","worker.approve","worker.questions","worker.answer","worker.workflows","agent.list","project.list","project.requestClone"]' ]] \
    || fail "the orchestrator socket lists more than the orchestration commands"
fails_with "skips permissions" worker.start project=crew name=skip prompt=go mode=bypassPermissions
[[ "$(readlink "$KELPIE_ORCHESTRATOR/.kelpie/workflows-plugin/skills")" == "$KELPIE_WORKFLOWS" ]] || fail "the workflows plugin does not load the workflows folder"
mkdir -p "$KELPIE_WORKFLOWS/smoke-flow"
printf -- '---\nname: smoke-flow\ndescription: Plan, then ask for an approval.\n---\nBody\n' >"$KELPIE_WORKFLOWS/smoke-flow/SKILL.md"
[[ "$(bin/kelpie workflows --socket "$orchestrator_socket")" == '[{"description":"Plan, then ask for an approval.","name":"smoke-flow"}]' ]] \
    || fail "kelpie workflows did not list the workflow in the folder"
fails_with "needs a running orchestrator" --timeout 60 worker.handover project=crew name=form-worker prompt=go workflow=smoke-flow
[[ ! -e "$KELPIE_WORKSPACES/crew/form-worker" ]] || fail "a handover refused for its workflow made a worktree"
if bin/kelpie invoke worker.handover --socket "$orchestrator_socket" project=crew name=x prompt=go >/dev/null 2>&1; then
    fail "the orchestrator socket ran worker.handover"
fi
worker="$(bin/kelpie worker start --socket "$orchestrator_socket" --project crew --name smoke-worker --mode plan --workflow smoke --prompt - <<<'-do the task')" \
    || fail "kelpie worker start on the orchestrator socket failed"
worker_terminal="$(jq -r .terminal <<<"$worker")"
worker_tree="$(cd "$KELPIE_WORKSPACES/crew/smoke-worker" && pwd -P)" || fail "kelpie worker start made no worktree"
[[ "$(jq -c '[.project, .branch, .worktree]' <<<"$worker")" == "[\"crew\",\"smoke-worker\",\"$worker_tree\"]" ]] \
    || fail "kelpie worker start did not report the worker: $worker"
wait_text "$worker_terminal" "/worker-prompt.md --permission-mode plan -- -do the task=end"
wait_text "$worker_terminal" "socket=[]"
[[ "$(terminal "$worker_terminal" .worktree)" == "$worker_tree" && "$(state .orchestrator.isSelected)" == true ]] \
    || fail "the worker did not start in its worktree, or it took the selection from the orchestrator"
bin/kelpie invoke settings.set key=orchestrator.max-workers value=1 >/dev/null || fail "settings.set of the worker cap failed"
fails_with "already owns 1 workers" --timeout 60 worker.start project=crew name=over-cap prompt=go
[[ ! -e "$KELPIE_WORKSPACES/crew/over-cap" ]] || fail "a start past the cap made a worktree"
bin/kelpie invoke settings.reset key=orchestrator.max-workers >/dev/null || fail "settings.reset of the worker cap failed"
worker_show() { bin/kelpie worker show --socket "$orchestrator_socket" "$worker_terminal" | jq -r "$1"; }
bin/kelpie worker step --socket "$orchestrator_socket" "$worker_terminal" "plan the work" >/dev/null || fail "kelpie worker step failed"
[[ "$(state '.orchestrator.workers[0] | [.workflow, .step] | tostring')" == '["smoke","plan the work"]' ]] \
    || fail "state did not report the worker's workflow and step"
[[ "$(worker_show .step)" == "plan the work" ]] || fail "kelpie worker show did not report the step"
worker_listed() { bin/kelpie agents --socket "$orchestrator_socket" | jq -c "[.[] | select(.terminal == $worker_terminal) | [.project, .worker]]"; }
for _ in {1..50}; do [[ "$(worker_listed)" == '[["crew",true]]' ]] && break; sleep 0.1; done
[[ "$(worker_listed)" == '[["crew",true]]' ]] || fail "kelpie agents did not list the worker as one: $(worker_listed)"
bin/kelpie worker approve --socket "$orchestrator_socket" "$worker_terminal" --summary - <<<'Plan ready' >/dev/null || fail "kelpie worker approve failed"
[[ "$(state '[.orchestrator.pendingApprovals, .orchestrator.workers[0].approval] | tostring')" == '[1,"Plan ready"]' ]] \
    || fail "state did not report the pending approval"
[[ "$(state '.windows[0].controlPanel.waiting')" == 1 ]] || fail "the waiting badge did not count the approval"
if bin/kelpie invoke approval.grant "terminal=$worker_terminal" --socket "$orchestrator_socket" >/dev/null 2>&1; then fail "the orchestrator socket granted an approval"; fi
wait_state ".orchestrator.workers[0].agent" idle "the worker's agent never showed idle"
fails_with "not a worker of the orchestrator" worker.send "terminal=$orchestrator_terminal" text=hi
bin/kelpie worker send --socket "$orchestrator_socket" "$worker_terminal" --text 'next step' >/dev/null || fail "kelpie worker send failed"
wait_text "$worker_terminal" "got[next step]"
[[ "$(worker_show .agent)" == running ]] || fail "the worker did not run after kelpie worker send"
fails_with "is running, so interrupt it first" worker.send "terminal=$worker_terminal" text=more
bin/kelpie worker interrupt --socket "$orchestrator_socket" "$worker_terminal" >/dev/null || fail "kelpie worker interrupt failed"
[[ "$(worker_show '[.agent, (.seconds | type)] | tostring')" == '["idle","number"]' ]] || fail "the worker was not idle after an interrupt"
waited="$(dirname "$KELPIE_SESSIONS")/waited.txt"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 30 >"$waited" 2>&1 &
wait_pid=$!
sleep 0.5
bin/kelpie worker send --socket "$orchestrator_socket" "$worker_terminal" --text 'then finish' >/dev/null || fail "kelpie worker send of finish failed"
wait "$wait_pid" || fail "kelpie wait failed: $(cat "$waited")"
[[ "$(cat "$waited")" == "turn-finished terminal=$worker_terminal" ]] || fail "kelpie wait did not wake with the finished turn: $(cat "$waited")"
[[ "$(bin/kelpie worker questions --socket "$orchestrator_socket")" == "[]" ]] || fail "a done worker listed a question"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 30 >"$waited" 2>&1 &
wait_pid=$!
sleep 0.5
bin/kelpie worker send --socket "$orchestrator_socket" "$worker_terminal" --text 'now ask' >/dev/null || fail "kelpie worker send of ask failed"
wait "$wait_pid" || fail "kelpie wait for a question failed: $(cat "$waited")"
grep -qE "^question terminal=$worker_terminal options=2 wait=[0-9]+$" "$waited" || fail "kelpie wait did not wake with the question: $(cat "$waited")"
question="$(bin/kelpie worker questions --socket "$orchestrator_socket")" || fail "kelpie worker questions failed"
[[ "$(jq -c '[.[0].terminal, .[0].question, .[0].options]' <<<"$question")" == "[$worker_terminal,\"Which colour?\",[\"Red\",\"Blue\"]]" ]] \
    || fail "kelpie worker questions did not list the question: $question"
[[ "$(state '.windows[0].controlPanel.waiting')" == 2 ]] || fail "the waiting badge did not count the question and the approval"
fails_with "has options 1 to 2, not 3" worker.answer "terminal=$worker_terminal" option=3
fails_with "now waits on another question" worker.answer "terminal=$worker_terminal" option=1 wait=1
bin/kelpie worker answer --socket "$orchestrator_socket" "$worker_terminal" 2 --wait "$(jq -r '.[0].wait' <<<"$question")" >/dev/null \
    || fail "kelpie worker answer failed"
[[ "$(worker_show .agent)" == running ]] || fail "the worker did not run after kelpie worker answer"
fails_with "is running, so its task may not be over" --timeout 60 worker.remove "terminal=$worker_terminal"
[[ -d "$worker_tree" && "$(worker_show .agent)" == running ]] || fail "worker.remove of a running worker deleted the worktree or ended the agent"
fails_with "no longer waits on a question" worker.answer "terminal=$worker_terminal" option=1

must_fail orchestrator.new
# The next orchestrator reports like Claude Code, so the start form may hand it a workflow.
touch "$KELPIE_ORCHESTRATOR/smoke-agent"
bin/kelpie invoke orchestrator.new force=true >/dev/null || fail "orchestrator.new failed"
wait_state '.orchestrator.terminals | length' 1 "orchestrator.new did not start a new orchestrator"
fresh_orchestrator="$(state '.orchestrator.terminals[0]')"
[[ "$fresh_orchestrator" != "$orchestrator_terminal" ]] && ! has_terminal "$orchestrator_terminal" || fail "orchestrator.new kept the old session"
wait_text "$fresh_orchestrator" "\"terminal\":$worker_terminal,"
wait_state "[.terminals[] | select(.id == $fresh_orchestrator)][0].agent != null" true "the fresh orchestrator's agent never reported"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 30 >"$waited" 2>&1 &
wait_pid=$!
sleep 0.5
form_worker="$(bin/kelpie invoke --timeout 60 worker.handover project=crew name=form-worker prompt='form task' workflow=smoke-flow)" \
    || fail "worker.handover failed"
form_terminal="$(jq -r .terminal <<<"$form_worker")"
wait "$wait_pid" || fail "kelpie wait for the handover failed: $(cat "$waited")"
grep -qx "handover terminal=$form_terminal workflow=smoke-flow" "$waited" || fail "kelpie wait did not wake with the handover: $(cat "$waited")"
[[ "$(state "[.orchestrator.workers[] | select(.terminal == $form_terminal)][0].workflow")" == smoke-flow ]] \
    || fail "the orchestrator does not own the handed-over worker"
wait_text "$form_terminal" "/worker-prompt.md -- form task=end"
form_tree="$KELPIE_WORKSPACES/crew/form-worker"
touch "$form_tree/unsaved.txt"
fails_with "still holds uncommitted changes" --timeout 60 worker.remove "terminal=$form_terminal"
[[ -d "$form_tree" && "$(state "[.orchestrator.workers[] | select(.terminal == $form_terminal)] | length")" == 1 ]] \
    || fail "a refused worker.remove deleted the worktree or dropped the worker"
rm "$form_tree/unsaved.txt"
bin/kelpie worker remove --socket "$orchestrator_socket" "$form_terminal" >/dev/null || fail "kelpie worker remove of the handed-over worker failed"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 10 >"$waited" 2>&1 || fail "kelpie wait after the handover's removal failed: $(cat "$waited")"
grep -qx "removed terminal=$form_terminal" "$waited" || fail "kelpie wait did not return the removal of the handed-over worker: $(cat "$waited")"
[[ ! -e "$form_tree" ]] && ! has_terminal "$form_terminal" || fail "kelpie worker remove left the worktree or its terminal"
[[ -z "$(git -C "$crew" branch --list form-worker)" ]] || fail "kelpie worker remove kept the merged branch"
library="$(dirname "$crew")/library"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git init -q -b main "$library"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -c user.name=Kelpie -c user.email=kelpie@example.invalid -C "$library" commit -q --allow-empty -m first
library_url="file://$library"
[[ "$(bin/kelpie projects --socket "$orchestrator_socket" | jq -c '[.[] | select(.name == "crew") | .remote]')" == '[null]' ]] \
    || fail "kelpie projects did not list the workers' repository"
bin/kelpie projects request-clone --socket "$orchestrator_socket" --url "$library_url" --reason "smoke needs it" >/dev/null \
    || fail "kelpie projects request-clone failed"
if bin/kelpie invoke project.clone --socket "$orchestrator_socket" "url=$library_url" >/dev/null 2>&1; then fail "the orchestrator socket cloned"; fi
fails_with "projects folder" --timeout 60 project.clone "url=$library_url"
bin/kelpie invoke settings.set key=orchestrator.projects-folder "value=$(dirname "$crew")/cloned" >/dev/null || fail "settings.set of the projects folder failed"
bin/kelpie invoke --timeout 60 project.clone "url=$library_url" >/dev/null || fail "project.clone failed"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 10 >"$waited" 2>&1 || fail "kelpie wait after a clone failed: $(cat "$waited")"
grep -qx "clone decision=granted project=library url=$library_url" "$waited" || fail "kelpie wait did not wake with the clone: $(cat "$waited")"
[[ "$(bin/kelpie projects --socket "$orchestrator_socket" | jq -r '[.[] | select(.name == "library")][0].remote')" == "$library_url" ]] \
    || fail "the clone is not a project with its remote"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 60 >"$waited" 2>&1 &
wait_pid=$!
sleep 0.5
scripts/stop.sh "$app" >/dev/null
launch
wait "$wait_pid" || fail "kelpie wait across a relaunch failed: $(cat "$waited")"
[[ "$(cat "$waited")" == restarted ]] || fail "kelpie wait did not report the relaunch: $(cat "$waited")"
wait_state '.orchestrator.workers | map(.terminal) | tostring' "[$worker_terminal]" "the worker was not owned after a relaunch"
[[ "$(state '.orchestrator.workers[0].step')" == "plan the work" ]] || fail "the worker's step did not survive a relaunch"
[[ "$(state .orchestrator.pendingApprovals)" == 1 ]] || fail "the pending approval did not survive a relaunch"
bin/kelpie invoke approval.refuse "terminal=$worker_terminal" "note=split it" >/dev/null || fail "approval.refuse failed"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 10 >"$waited" 2>&1 || fail "kelpie wait after a refusal failed: $(cat "$waited")"
grep -qx "approval terminal=$worker_terminal decision=refused note=\"split it\"" "$waited" || fail "kelpie wait did not carry the refusal: $(cat "$waited")"
[[ "$(state .orchestrator.pendingApprovals)" == 0 ]] || fail "a refused approval still waits"
bin/kelpie worker stop --socket "$orchestrator_socket" "$worker_terminal" >/dev/null || fail "kelpie worker stop failed"
[[ "$(bin/kelpie worker list --socket "$orchestrator_socket")" == "[]" ]] || fail "a stopped worker is still listed"
bin/kelpie wait --socket "$orchestrator_socket" --timeout 10 >"$waited" 2>&1 || fail "kelpie wait after a stop failed: $(cat "$waited")"
[[ "$(tail -n 1 "$waited")" == "stopped terminal=$worker_terminal" ]] || fail "kelpie wait did not return the queued stop: $(cat "$waited")"
has_terminal "$worker_terminal" && [[ "$(terminal "$worker_terminal" .agent)" == null ]] || fail "kelpie worker stop closed the terminal or left the agent"
fails_with "not a worker of the orchestrator" worker.show "terminal=$worker_terminal"
bin/kelpie invoke terminal.close "terminal=$worker_terminal" force=true >/dev/null || fail "terminal.close of the worker failed"
bin/kelpie invoke terminal.close "terminal=$fresh_orchestrator" force=true >/dev/null || fail "terminal.close of the orchestrator failed"

jq -cn --arg screenshot "$shot" --argjson quit "$quit_seconds" '{smoke: "passed", screenshot: $screenshot, quitSeconds: $quit}'
