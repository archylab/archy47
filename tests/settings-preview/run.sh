#!/bin/bash
# Archelon Settings' view as PNGs (out/), offscreen, no shell or compositor needed:
#   tests/settings-preview/run.sh            the real schema (shell/src/.../schema.js)
#   tests/settings-preview/run.sh sample     the small sample schema here
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
schema=$here/../../shell/src/Modules/ArchelonSettings/schema.js
[[ ${1:-} = sample || ! -f $schema ]] && schema=$here/sample.js
fonts=$(ls -d "${XDG_CACHE_HOME:-$HOME/.cache}"/archelon/shell-fonts-* 2>/dev/null | head -1)
[[ -n $fonts ]] || { echo "no shell fonts cached: run shell/build.sh once" >&2; exit 1; }
icons=$(find "$fonts" -name 'MaterialSymbolsRounded*.ttf' | head -1)
sans=$(find "$fonts" -name 'GoogleSansFlex.ttf' | head -1)
cp "$schema" "$here/schema.js"
trap 'rm -f "$here/schema.js"' EXIT
mkdir -p "$here/out"
cd "$here"
QT_QPA_PLATFORM=offscreen timeout 60 /usr/lib/qt6/bin/qml -I "$here/stubs" preview.qml -- "$icons" "$sans"
ls "$here/out"
