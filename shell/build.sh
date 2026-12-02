#!/bin/bash
# Build Archelon Shell from its source (shell/src) into OUTDIR:
#   shell/build.sh OUTDIR
# The code is all here. Only the fonts it ships (Material Symbols, Google Sans Flex,
# Fira Code Nerd Font: 23 MB that never change) come from the pinned dux-qml-common
# commit, downloaded once and cached.
set -euo pipefail
FONTS_REPO=https://github.com/duxlabs-dev/dux-qml-common.git
FONTS_SHA=0877466a25b8e191a865bf75d0e500de6351ae04
here=$(cd "$(dirname "$0")" && pwd)
out=${1:?usage: shell/build.sh OUTDIR}
version=$(cat "$here/../VERSION" 2>/dev/null || echo dev)
cache=${XDG_CACHE_HOME:-$HOME/.cache}/archelon/shell-fonts-$FONTS_SHA

if [[ ! -f $cache/.complete ]]; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  git clone -q "$FONTS_REPO" "$tmp/common"
  git -C "$tmp/common" -c advice.detachedHead=false checkout -q "$FONTS_SHA"
  rm -rf "$cache" && mkdir -p "$(dirname "$cache")"
  cp -r "$tmp/common/DCommon/assets/fonts" "$cache"
  touch "$cache/.complete"
fi

rm -rf "$out.new" && mkdir -p "$(dirname "$out")"
cp -r "$here/src" "$out.new"
mkdir -p "$out.new/DCommon/assets"
cp -r "$cache" "$out.new/DCommon/assets/fonts"
rm -f "$out.new/DCommon/assets/fonts/.complete"
rm -rf "$out" && mv "$out.new" "$out"
echo "Archelon Shell $version -> $out"
