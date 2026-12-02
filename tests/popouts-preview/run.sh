#!/bin/bash
# Archelon's popouts (Today, battery, durations, power menu, updates, VPN, a tray menu) as
# PNGs (out/), offscreen, with made-up values; no shell or compositor needed:
#   tests/popouts-preview/run.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
fonts=$(ls -d "${XDG_CACHE_HOME:-$HOME/.cache}"/archelon/shell-fonts-* 2>/dev/null | head -1)
[[ -n $fonts ]] || { echo "no shell fonts cached: run shell/build.sh once" >&2; exit 1; }
icons=$(find "$fonts" -name 'MaterialSymbolsRounded*.ttf' | head -1)
sans=$(find "$fonts" -name 'GoogleSansFlex.ttf' | head -1)
mkdir -p "$here/out"
cd "$here"
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen timeout 60 /usr/lib/qt6/bin/qml preview.qml -- "$icons" "$sans"
ls "$here/out"
