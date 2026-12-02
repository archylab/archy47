#!/bin/bash
# Archelon's lock screen view as PNGs (out/), offscreen, made-up values, no shell, no
# compositor and no lock:  tests/lock-preview/run.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
fonts=$(ls -d "${XDG_CACHE_HOME:-$HOME/.cache}"/archelon/shell-fonts-* 2>/dev/null | head -1)
[[ -n $fonts ]] || { echo "no shell fonts cached: run shell/build.sh once" >&2; exit 1; }
icons=$(find "$fonts" -name 'MaterialSymbolsRounded*.ttf' | head -1)
sans=$(find "$fonts" -name 'GoogleSansFlex.ttf' | head -1)
mono=$(find "$fonts" -name 'FiraCodeNerdFont-Regular.ttf' | head -1)
wall=${LOCK_PREVIEW_WALLPAPER:-$(ls /usr/share/backgrounds/archelon/*.png 2>/dev/null | head -1)}
mkdir -p "$here/out"
cd "$here"
QT_QPA_PLATFORM=offscreen QSG_RHI_BACKEND=${QSG_RHI_BACKEND:-opengl} timeout 60 /usr/lib/qt6/bin/qml preview.qml -- "$icons" "$sans" "$mono" "${wall:-none}"
ls "$here/out"
