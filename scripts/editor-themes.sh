#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/app-paths.sh

[[ $# -le 1 ]] || kelpie_fail usage "usage: scripts/editor-themes.sh [folder]" 64
folder="${1:-Packages/KelpieKit/Sources/KelpieThemes/Resources/themes}"

# id | origin | source | version or commit | path inside the extension | uiTheme
themes="
catppuccin-latte|openvsx|Catppuccin/catppuccin-vsc|3.19.0|themes/latte.json|vs
catppuccin-mocha|openvsx|Catppuccin/catppuccin-vsc|3.19.0|themes/mocha.json|vs-dark
dracula|openvsx|dracula-theme/theme-dracula|2.25.1|theme/dracula.json|vs-dark
github-light|openvsx|GitHub/github-vscode-theme|6.3.5|themes/light-default.json|vs
github-dark|openvsx|GitHub/github-vscode-theme|6.3.5|themes/dark-default.json|vs-dark
gruvbox-light|openvsx|jdinhlife/gruvbox|1.29.2|themes/gruvbox-light-medium.json|vs
gruvbox-dark|openvsx|jdinhlife/gruvbox|1.29.2|themes/gruvbox-dark-medium.json|vs-dark
nord|github|nordtheme/visual-studio-code|8ead09822c02d0d49d0f764104505e5a34d3689f|themes/nord-color-theme.json|vs-dark
rose-pine|github|rose-pine/vscode|d8f5ebe8e096fa833e997c07eb7685ee1677a4ba|themes/rose-pine-color-theme.json|vs-dark
rose-pine-dawn|github|rose-pine/vscode|d8f5ebe8e096fa833e997c07eb7685ee1677a4ba|themes/rose-pine-dawn-color-theme.json|vs
solarized-light|github|microsoft/vscode|3c9f9614464a26e1ac44c46854db2b39986594e8|extensions/theme-solarized-light/themes/solarized-light-color-theme.json|vs
solarized-dark|github|microsoft/vscode|3c9f9614464a26e1ac44c46854db2b39986594e8|extensions/theme-solarized-dark/themes/solarized-dark-color-theme.json|vs-dark
tokyo-night|github|enkia/tokyo-night-vscode-theme|7c0f11eaef322f293621ca7befe462214b7ea468|themes/tokyo-night-color-theme.json|vs-dark
"

work="$(mktemp -d /tmp/kelpie-editor-themes.XXXXXX)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$folder"
index="[]"

fetch() { curl -fsSL --max-time 60 "$1" -o "$2" || kelpie_fail editor-themes "could not download $1"; }

while IFS='|' read -r id origin source version path ui_theme; do
    [[ -n "$id" ]] || continue
    if [[ "$origin" == openvsx ]]; then
        package="$work/${source//\//.}-$version.vsix"
        [[ -f "$package" ]] || fetch "https://open-vsx.org/api/$source/$version/file/${source//\//.}-$version.vsix" "$package"
        unzip -p "$package" "extension/$path" >"$folder/$id.json" || kelpie_fail editor-themes "$source $version has no $path"
        entries="$(unzip -Z1 "$package")"
        licence="$(grep -E -i -m1 '^extension/licen[cs]e(\.md|\.txt)?$' <<<"$entries")" \
            || kelpie_fail editor-themes "$source $version has no licence file"
        unzip -p "$package" "$licence" >"$folder/$id.LICENSE"
    else
        fetch "https://raw.githubusercontent.com/$source/$version/$path" "$folder/$id.json"
        licensed=""
        for name in LICENSE LICENSE.md LICENSE.txt license license.md; do
            curl -fsSL --max-time 60 "https://raw.githubusercontent.com/$source/$version/$name" -o "$folder/$id.LICENSE" 2>/dev/null \
                && licensed=yes && break
        done
        [[ -n "$licensed" ]] || kelpie_fail editor-themes "$source $version has no licence file"
    fi
    ! grep -q '"include"' "$folder/$id.json" || kelpie_fail editor-themes "$id includes another file, which this script does not vendor"
    index="$(jq -c --arg id "$id" --arg uiTheme "$ui_theme" --arg source "$source@$version" \
        '. + [{id: $id, uiTheme: $uiTheme, source: $source}]' <<<"$index")"
done <<<"$themes"

jq . <<<"$index" >"$folder/index.json"
jq -c -n --arg folder "$folder" --argjson count "$(jq length <<<"$index")" '{folder: $folder, themes: $count}'
