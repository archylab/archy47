# shellcheck shell=bash
# scope: system
# Archy47 is now Archelon. Everything the installer put outside home gets the new name:
# commands, launcher entries, icons, wallpapers, the shell, the boot splash, os-release,
# the login greeting, boot menu titles, config drop-ins, udev links and the hostname
# (only while it is still "archy47"). Then the renamed files are refreshed from the repo.
# /usr/local/bin/archy47-update stays as a link to archelon-update.
#
# It is numbered before every other migration so that, on a machine that skipped some,
# those run against the new names. One root call does it all (one password prompt).
# ARCHELON_SYSROOT runs it against a copy of / instead (tests).

# shellcheck disable=SC2016  # run by the root shell below
ROOT_SH='set -eu
repo=$1 version=$2 url=$3 dev=$4 esp=$5 R=$6
ren() { printf "%s" "$1" | sed "s/archy47/archelon/g; s/Archy47/Archelon/g; s/ARCHY47/ARCHELON/g"; }
retext() {
  [ -f "$1" ] && [ ! -L "$1" ] && grep -Iq . "$1" 2>/dev/null || return 0
  sed -i -e "s#archylab/archy47-iso#getarchelon/archelon-iso#g" \
    -e "s#archylab/archy47#getarchelon/archelon-linux#g" -e "s#archylab#getarchelon#g" \
    -e "s/archy47/archelon/g; s/Archy47/Archelon/g; s/ARCHY47/ARCHELON/g" "$1"
}
# Commands that change the running machine; skipped against a copy.
live() { [ -z "$R" ] || return 0; "$@"; }
# Move one file or folder to its new name. A link (distro-dev) or a path whose new name
# already exists is only removed. Folders get every name and text file inside renamed,
# except the built shell, which archelon-update rebuilds.
move() {
  src=$1
  [ -e "$src" ] || [ -L "$src" ] || return 0
  dst=$(dirname "$src")/$(ren "$(basename "$src")")
  if [ -d "$src" ] && [ ! -L "$src" ] && [ -d "$dst" ]; then
    # Both exist (distro-dev set the new one up): keep the old folder real files the new
    # one lacks (a built shell, done-migration records), not its links.
    (cd "$src" && find . ! -type d ! -type l) | while read -r f; do
      [ -e "$dst/$f" ] || { mkdir -p "$(dirname "$dst/$f")" && cp -a "$src/$f" "$dst/$f"; }
    done
    rm -rf "$src"
    echo "  ${src#"$R"} merged into ${dst#"$R"}"
    return 0
  fi
  if [ -L "$src" ] || [ -e "$dst" ]; then rm -rf "$src"; return 0; fi
  mv "$src" "$dst"
  if [ -d "$dst" ]; then
    find "$dst" -depth -mindepth 1 -name "*rchy47*" -not -path "$dst/shell/*" | while read -r f; do
      mv "$f" "$(dirname "$f")/$(ren "$(basename "$f")")"
    done
    find "$dst" -type f -not -path "$dst/shell/*" | while read -r f; do retext "$f"; done
  else
    retext "$dst"
  fi
  echo "  ${src#"$R"} -> ${dst#"$R"}"
}

for d in /usr/share/archy47 /usr/local/lib/archy47 /usr/share/backgrounds/archy47 \
         /usr/share/plymouth/themes/archy47 /etc/archy47 /var/lib/archy47; do
  move "$R$d"
done
for f in $(find "$R/usr/local/bin" "$R/usr/local/share/applications" "$R/usr/share/icons/hicolor/scalable/apps" \
             "$R/etc/modprobe.d" "$R/etc/sysctl.d" "$R/etc/udev/rules.d" "$R/etc/pacman.d/hooks" \
             "$R/etc/systemd/system" "$R/etc/systemd/user" -maxdepth 2 -name "*archy47*" \
             -not -name "*.pre-archy47" 2>/dev/null); do
  move "$f"
done
# Backups of files Archelon replaced keep their originals; only the suffix changes.
for f in $(find "$R/etc" -maxdepth 3 -name "*.pre-archy47" 2>/dev/null); do
  [ -e "${f%.pre-archy47}.pre-archelon" ] || mv "$f" "${f%.pre-archy47}.pre-archelon"
done
for f in "$R/etc/greetd/config.toml" "$R/etc/plymouth/plymouthd.conf" "$R"/etc/systemd/user/dms.service.d/*.conf; do
  retext "$f"
done
if [ -n "$esp" ] && [ -d "$R$esp/loader/entries" ]; then
  sed -i -E "s/^(title[[:space:]]+)Archy47/\1Archelon/" "$R$esp"/loader/entries/*.conf 2>/dev/null || true
fi
if [ "$(cat "$R/etc/hostname" 2>/dev/null)" = archy47 ]; then
  if [ -n "$R" ] || ! hostnamectl hostname archelon 2>/dev/null; then echo archelon > "$R/etc/hostname"; fi
  sed -i -E "s/([[:space:]])archy47([.[:space:]]|\$)/\1archelon\2/g" "$R/etc/hosts"
  echo "  hostname: archelon"
fi
if [ "$(cat "$R/etc/distro-dev-active" 2>/dev/null)" = archy47 ]; then echo archelon > "$R/etc/distro-dev-active"; fi

# Fresh copies from the repo (distro-dev links these itself).
if [ "$dev" = 0 ]; then
  inst() { [ -f "$repo/$1" ] && install -Dm"${3:-644}" "$repo/$1" "$R$2"; return 0; }
  for f in "$repo"/system/usr/local/bin/archelon-* "$repo"/system/usr/local/bin/hypr-session; do
    inst "system/usr/local/bin/${f##*/}" "/usr/local/bin/${f##*/}" 755
  done
  for f in "$repo"/system/usr/local/share/applications/archelon-*.desktop; do
    inst "system/usr/local/share/applications/${f##*/}" "/usr/local/share/applications/${f##*/}"
  done
  for f in "$repo"/system/usr/share/icons/hicolor/scalable/apps/archelon-*.svg; do
    inst "system/usr/share/icons/hicolor/scalable/apps/${f##*/}" "/usr/share/icons/hicolor/scalable/apps/${f##*/}"
  done
  # Two of the old own wallpapers were redrawn under new names (carapace, tide).
  rm -f "$R/usr/share/backgrounds/archelon/archelon-contract.png" "$R/usr/share/backgrounds/archelon/archelon-signal.png"
  for f in "$repo"/branding/wallpapers/*.png "$repo"/branding/wallpapers/index.json; do
    inst "branding/wallpapers/${f##*/}" "/usr/share/backgrounds/archelon/${f##*/}"
  done
  inst system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
  inst system/usr/local/lib/archelon/tidy-launcher /usr/local/lib/archelon/tidy-launcher 755
  inst system/usr/local/lib/archelon/developer-folder /usr/local/lib/archelon/developer-folder 755
  inst system/etc/pacman.d/hooks/archelon-launcher.hook /etc/pacman.d/hooks/archelon-launcher.hook
  inst system/etc/systemd/user/dms.service.d/archelon.conf /etc/systemd/user/dms.service.d/archelon.conf
  inst branding/logo/logo.ansi /usr/share/archelon/logo.ansi
  inst branding/logo/logo.svg /usr/share/archelon/logo.svg
  inst branding/logo/logo.svg /usr/share/icons/hicolor/scalable/apps/archelon.svg
  for s in 64 256 512; do inst "branding/logo/logo-$s.png" "/usr/share/archelon/logo-$s.png"; done
  inst branding/apply-os-release /usr/local/lib/archelon/apply-os-release 755
  inst branding/pacman-hooks/archelon-os-release.hook /etc/pacman.d/hooks/archelon-os-release.hook
  mkdir -p "$R/usr/share/archelon"
  sed -e "s|@VERSION@|$version|" -e "s|@URL@|$url|g" "$repo/branding/os-release.in" > "$R/usr/share/archelon/os-release"
  chmod 644 "$R/usr/share/archelon/os-release"
  live /usr/local/lib/archelon/apply-os-release
  if [ -x /usr/local/lib/archelon/tidy-launcher ]; then live /usr/local/lib/archelon/tidy-launcher || true; fi
fi
# The old name still runs the updater (scripts, habits, the docs of old releases).
if [ -e "$R/usr/local/bin/archelon-update" ]; then ln -sfn archelon-update "$R/usr/local/bin/archy47-update"; fi
if command -v gtk-update-icon-cache >/dev/null; then live gtk-update-icon-cache -qtf /usr/share/icons/hicolor || true; fi
live systemctl daemon-reload 2>/dev/null || true
if [ -f "$R/etc/udev/rules.d/61-archelon-gpu.rules" ]; then
  live udevadm control --reload && live udevadm trigger --subsystem-match=drm --action=change || true
fi
# The boot splash is copied, also under distro-dev (the initramfs cannot follow links into
# home), and lives in the initramfs: rebuild that once for the new theme.
for f in "$repo"/branding/plymouth/archelon/*; do
  install -Dm644 "$f" "$R/usr/share/plymouth/themes/archelon/${f##*/}"
done
if grep -q "^Theme=archelon" "$R/etc/plymouth/plymouthd.conf" 2>/dev/null \
   && command -v mkinitcpio >/dev/null; then
  live mkinitcpio -P >/dev/null 2>&1 || echo "  mkinitcpio -P failed; run it once by hand for the boot splash"
fi
exit 0'

R=${ARCHELON_SYSROOT:-}

# Nothing left to rename: a fresh install, or this ran already.
leftover() {
  local f
  for f in "$R"/usr/share/archy47 "$R"/usr/local/lib/archy47 "$R"/usr/share/backgrounds/archy47 \
           "$R"/usr/share/plymouth/themes/archy47 "$R"/var/lib/archy47 "$R"/usr/local/bin/archy47-*; do
    [[ $f = */usr/local/bin/archy47-update && -L $f ]] && continue
    [[ -e $f || -L $f ]] && return 0
  done
  return 1
}
leftover || exit 0

dev=0
[[ -e $R/etc/distro-dev-active ]] && dev=1
esp=""
[[ -z $R ]] && esp=$(bootctl --print-esp-path 2>/dev/null || true)
script=$(mktemp)
printf '%s\n' "$ROOT_SH" > "$script"
as_root bash "$script" "$ARCHELON_ROOT" "$(<"$ARCHELON_ROOT/VERSION")" "$ARCHELON_URL" "$dev" "$esp" "$R"
rm -f "$script"
info "renamed the system: Archy47 -> Archelon"
