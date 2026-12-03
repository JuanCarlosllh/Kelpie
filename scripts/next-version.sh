#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/app-paths.sh

previous="$(git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null || true)"

if [[ -z "$previous" ]]; then
    version="$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"$/\1/p' project.yml)"
else
    subjects="$(git log --format=%s "$previous..HEAD")"
    [[ -n "$subjects" ]] || exit 0
    IFS=. read -r major minor patch <<<"${previous#v}"
    if grep -qE '^(:boom:|💥)' <<<"$subjects"; then
        version="$((major + 1)).0.0"
    elif grep -qE '^(:sparkles:|✨)' <<<"$subjects"; then
        version="$major.$((minor + 1)).0"
    else
        version="$major.$minor.$((patch + 1))"
    fi
fi

[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || kelpie_fail version "Could not work out the next version, got '$version'"
echo "version=$version"
echo "previous=$previous"
echo "build=$(git rev-list --count HEAD)"
