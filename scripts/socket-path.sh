#!/bin/sh
set -eu
root="$(cd "$(dirname "$0")/.." && pwd -P)"
checkout="$(printf %s "$root" | shasum | cut -c1-8)"
printf '%s/Library/Application Support/Kelpie/debug-%s.sock\n' "$HOME" "$checkout"
