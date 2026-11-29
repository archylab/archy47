#!/bin/bash
# Build Predarch Shell: the pinned Dux Modular Shell UI, rebranded.
#   shell/build.sh OUTDIR
# The UI must match the installed `dms` backend, so DMS_TAG is the dux-shell version
# Predarch is tested with. To move to a new DMS release: set DMS_TAG and COMMON_SHA
# (git ls-tree <tag> dux-qml-common), run this, and fix any patch rebrand.py reports.
set -euo pipefail

DMS_REPO=https://github.com/duxlabs-dev/dux-shell.git
DMS_TAG=v2.1.2
COMMON_REPO=https://github.com/duxlabs-dev/dux-qml-common.git
COMMON_SHA=0877466a25b8e191a865bf75d0e500de6351ae04

here=$(cd "$(dirname "$0")" && pwd)
out=${1:?usage: shell/build.sh OUTDIR}
version=$(cat "$here/../VERSION" 2>/dev/null || echo dev)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git -c advice.detachedHead=false clone -q --depth 1 --branch "$DMS_TAG" "$DMS_REPO" "$tmp/dms"
git clone -q "$COMMON_REPO" "$tmp/common"
git -C "$tmp/common" -c advice.detachedHead=false checkout -q "$COMMON_SHA"
rm -rf "$tmp/dms/dux-qml-common" && ln -s "$tmp/common" "$tmp/dms/dux-qml-common"

# Same layout as upstream's embedded UI (core/Makefile sync-shell): quickshell/ with
# the shared DCommon library copied in, minus tests and dev tooling.
mkdir -p "$tmp/ui"
tar -C "$tmp/dms/quickshell" --exclude=.qmlls.ini --exclude=tests --exclude=.git \
    --exclude=AGENTS.md --exclude=qmlformat-all.sh -chf - . | tar -C "$tmp/ui" -xf -
cp "$tmp/dms/LICENSE" "$tmp/ui/LICENSE"   # MIT: keep upstream's copyright notice

python3 "$here/rebrand.py" "$tmp/ui" "$version"

rm -rf "$out.new" && mkdir -p "$(dirname "$out")" && mv "$tmp/ui" "$out.new"
rm -rf "$out" && mv "$out.new" "$out"
echo "Predarch Shell $version (DMS UI ${DMS_TAG}) -> $out"
