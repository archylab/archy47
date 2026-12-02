#!/bin/bash
# Archelon Dock's face as PNGs (out/), offscreen, no shell or compositor needed:
#   tests/dock-preview/run.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$here/out"
cd "$here"
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen timeout 60 /usr/lib/qt6/bin/qml preview.qml
ls "$here/out"
