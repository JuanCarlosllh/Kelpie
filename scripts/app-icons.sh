#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/app-paths.sh

[[ $# -eq 0 ]] || kelpie_fail usage "usage: scripts/app-icons.sh" 64
ictool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
[[ -x "$ictool" ]] || kelpie_fail app-icons "Icon Composer's ictool is missing, install Xcode 27"
bundle_icon="App/AppIcon.icon"
images="Packages/KelpieKit/Sources/KelpieUI/Resources/app-icons"
white_head="0.975,0.990,0.994 0.928,0.921,0.909"

# name | background top, bottom | head top, bottom | eye
palette="
original|0.187,0.767,0.751 0.123,0.190,0.417|$white_head|0.123,0.190,0.417
light|1.000,1.000,1.000 0.918,0.932,0.960|0.320,0.762,0.755 0.154,0.369,0.507|1.000,1.000,1.000
night|0.095,0.159,0.425 0.000,0.000,0.000|0.443,0.978,0.906 0.175,0.724,0.710|0.095,0.159,0.425
graphite|0.552,0.552,0.552 0.157,0.157,0.157|$white_head|0.157,0.157,0.157
sky|0.000,0.757,1.000 0.297,0.393,0.881|$white_head|0.297,0.393,0.881
indigo|0.412,0.318,0.954 0.417,0.104,0.495|$white_head|0.417,0.104,0.495
plum|0.969,0.657,0.873 0.396,0.133,0.274|$white_head|0.396,0.133,0.274
crimson|1.000,0.476,0.389 0.693,0.112,0.259|$white_head|0.693,0.112,0.259
sunset|0.991,0.793,0.359 0.959,0.436,0.329|$white_head|0.959,0.436,0.329
ochre|0.902,0.736,0.364 0.660,0.285,0.149|0.994,0.994,0.988 0.970,0.930,0.863|0.660,0.285,0.149
mint|0.583,0.939,0.761 0.000,0.507,0.420|$white_head|0.000,0.507,0.420
"

colours() { awk -F'|' -v name="$1" '$1 == name { print $2 "|" $3 "|" $4 }' <<<"$palette"; }

# Each appearance is the background, head and eye of one palette entry, in the order of the arguments.
icon_json() {
    local specs="[]" appearance="" name background head eye
    for name in "$@"; do
        IFS='|' read -r background head eye <<<"$(colours "$name")"
        specs="$(jq -c --arg appearance "$appearance" --arg background "$background" --arg head "$head" --arg eye "$eye" \
            '. + [{appearance: $appearance, background: ($background | split(" ")), head: ($head | split(" ")), eye: $eye}]' <<<"$specs")"
        appearance="dark"
    done
    jq --argjson specs "$specs" -n '
        def srgb: "srgb:" + . + ",1.000";
        def special(f): [$specs[] | (if .appearance == "" then {} else {appearance} end) + {value: f}];
        {
            "fill-specializations": special({"linear-gradient": (.background | map(srgb))}),
            groups: [{
                layers: [
                    {name: "eye", "image-name": "eye.png", glass: false, "fill-specializations": special({solid: (.eye | srgb)})},
                    {name: "head", "image-name": "head.png", glass: true, "fill-specializations": special({"linear-gradient": (.head | map(srgb))})}
                ],
                shadow: {kind: "neutral", opacity: 0.5},
                translucency: {enabled: true, value: 0.15}
            }],
            "supported-platforms": {squares: "shared"}
        }'
}

icon_json light original >"$bundle_icon/icon.json"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$images" "$work/colour.icon"
cp -R "$bundle_icon/Assets" "$work/colour.icon/"
while IFS='|' read -r name _; do
    [[ -n "$name" ]] || continue
    icon_json "$name" >"$work/colour.icon/icon.json"
    "$ictool" "$work/colour.icon" --export-image --output-file "$images/$name.png" \
        --platform macOS --rendition Default --width 256 --height 256 --scale 1 >/dev/null \
        || kelpie_fail app-icons "ictool could not render $name"
done <<<"$palette"
jq -cn --arg images "$images" '{rendered: $images}'
