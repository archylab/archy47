# shellcheck shell=bash
# scope: system
# Archelon Shell runs on Quickshell by itself now: archelon-shell starts it with
# `quickshell -p /usr/share/archelon/shell`, and binds and scripts talk to it with
# `archelon-shell ipc call ...`. dms, DankMaterialShell's backend (package dux-shell), is
# no longer used, so it goes (unless another package still needs it), and with it the
# dms.service drop-in. What the shell uses instead is installed: cliphist and wl-clipboard
# (clipboard history), matugen (colours), accountsservice (user pictures), hyprpicker (the
# colour picker). The commands that called dms are replaced, and "Open with…" and the
# shell's Notepad keep their launcher entries (they came with dux-shell).
#
# The running shell keeps going; archelon-update restarts it with the new archelon-shell
# once it has rebuilt the shell (refresh_shell, after the migrations).

[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-shell ]] || exit 0
bin=${ARCHELON_BIN:-/usr/local/bin}
apps=${ARCHELON_APPS:-/usr/local/share/applications}
tidy=${ARCHELON_TIDY:-/usr/local/lib/archelon/tidy-launcher}

# Commands (links into a checkout, from tools/distro-dev, are left to it).
for f in archelon-shell archelon-open-with archelon-theme archelon-style archelon-session \
         archelon-fingerprint; do
  [[ -L $bin/$f ]] || install_root_file "system/usr/local/bin/$f" "$bin/$f" 755
done
install_plugin_system   # archelon-plugin and the built-in plugins call archelon-shell
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
[[ -L $tidy ]] || install_root_file system/usr/local/lib/archelon/tidy-launcher "$tidy" 755
for f in dms-open.desktop dev.duxlabs.shell.notepad.desktop; do
  [[ -L $apps/$f ]] || install_root_file "system/usr/local/share/applications/$f" "$apps/$f"
done

# Packages, in one root call: what the shell needs, kept as wanted on their own (they may
# have come in as dux-shell's dependencies, which removing it would take along), then
# dux-shell itself.
# shellcheck disable=SC2016  # expanded by the root shell
ROOT_SH='set -eu
need=""
for p in quickshell matugen cliphist wl-clipboard accountsservice hyprpicker qrencode hyprsunset brightnessctl pacman-contrib glib2 xdg-utils wtype dnsmasq pciutils bluez-utils networkmanager libnotify; do
  pacman -Q "$p" >/dev/null 2>&1 || need="$need $p"
done
[ -z "$need" ] || pacman -S --needed --noconfirm $need
pacman -D --asexplicit quickshell matugen cliphist wl-clipboard accountsservice hyprpicker qrencode hyprsunset brightnessctl pacman-contrib >/dev/null
if pacman -Q dux-shell >/dev/null 2>&1; then
  users=$(pacman -Qi dux-shell | sed -n "s/^Required By *: *//p")
  if [ -n "$users" ] && [ "$users" != None ]; then
    echo "dux-shell kept: $users still need it"
  else
    pacman -Rns --noconfirm dux-shell
    echo "dux-shell removed"
  fi
fi
rm -f /etc/systemd/user/dms.service.d/archelon.conf
rmdir /etc/systemd/user/dms.service.d 2>/dev/null || true'
as_root bash -c "$ROOT_SH"
as_root "$tidy"
info "shell: runs on Quickshell by itself (archelon-shell); dms (dux-shell) removed"
