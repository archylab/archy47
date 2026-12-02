#!/bin/bash
# Run a built Archelon Shell in a real Wayland session (headless Sway, inside a container),
# save its log and screenshots. Nothing touches the host's desktop.
#
#   shell/build.sh /tmp/shell && tests/headless/run.sh /tmp/shell /tmp/out [commands]
#
# Commands file, one per line: `sleep N`, `ipc TARGET FUNC ARGS` (archelon-shell ipc call),
# `shot NAME` (a PNG). Without one, a single screenshot. Then check the log:
#   grep -E 'not a type|failed to load|is not defined|ReferenceError|TypeError' OUT/shell.log
# Hyprland itself can't run without a GPU; Beacon only shows on Hyprland, so it stays
# hidden here. Needs docker.
set -euo pipefail
shell=$(realpath "$1"); out=$(realpath -m "$2"); cmds=${3:+$(realpath "$3")}
mkdir -p "$out"
docker run --rm -v "$shell:/shell:ro" -v "$out:/out" ${cmds:+-v "$cmds:/cmds:ro"} archlinux:latest bash -c '
pacman -Sy --noconfirm --needed sway quickshell grim ttf-dejavu inter-font ttf-jetbrains-mono-nerd \
  qt6-svg qt6-imageformats qt6-multimedia qt6-5compat qt6-shadertools >/dev/null 2>&1 || { echo "pacman failed"; exit 1; }
setcap -r /usr/bin/sway 2>/dev/null   # its capability is not allowed in a container
export XDG_RUNTIME_DIR=/tmp/rt HOME=/tmp/home; mkdir -p $XDG_RUNTIME_DIR $HOME; chmod 700 $XDG_RUNTIME_DIR
printf "output HEADLESS-1 resolution 1920x1200\n" > /tmp/sway.conf
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman sway -c /tmp/sway.conf >/out/sway.log 2>&1 &
for i in $(seq 1 50); do ls $XDG_RUNTIME_DIR/wayland-* >/dev/null 2>&1 && break; sleep 0.2; done
export WAYLAND_DISPLAY=$(basename "$(ls $XDG_RUNTIME_DIR/wayland-* | grep -v lock | head -1)")
quickshell -p /shell >/out/shell.log 2>&1 &
sleep 12
if [ -f /cmds ]; then
  while read -r a b; do
    case $a in
      sleep) sleep "$b" ;;
      ipc) quickshell ipc -p /shell call $b >>/out/ipc.log 2>&1 ;;
      shot) grim "/out/$b.png" ;;
    esac
  done < /cmds
else
  grim /out/screen.png
fi
'
