#!/bin/bash
# Archelon notifications and indicators as PNGs (out/), offscreen, no shell or compositor:
#   tests/notifications-preview/run.sh
# Popups, the centre and the indicators are the shell's own views; the values are made up.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
fonts=$(ls -d "${XDG_CACHE_HOME:-$HOME/.cache}"/archelon/shell-fonts-* 2>/dev/null | head -1)
[[ -n $fonts ]] || { echo "no shell fonts cached: run shell/build.sh once" >&2; exit 1; }
icons=$(find "$fonts" -name 'MaterialSymbolsRounded*.ttf' | head -1)
sans=$(find "$fonts" -name 'GoogleSansFlex-500.ttf' -o -name 'GoogleSansFlex.ttf' | head -1)
mkdir -p "$here/out"
cd "$here"
QT_QPA_PLATFORM=offscreen timeout 60 /usr/lib/qt6/bin/qml preview.qml -- "$icons" "$sans"
ls "$here/out"
