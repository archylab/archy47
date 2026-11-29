# shellcheck shell=bash
# The Archy47 name and logo: os-release, the boot menu, fastfetch and the icon theme.

# /etc/os-release says Archy47 and its version (also run by archy47-update when VERSION changes).
OS_RELEASE=${ARCHY47_OS_RELEASE:-/usr/share/archy47/os-release}
write_os_release() {
  sed -e "s|@VERSION@|$(<"$ARCHY47_ROOT/VERSION")|" -e "s|@URL@|$ARCHY47_URL|g" "$ARCHY47_ROOT/branding/os-release.in" \
    | write_root_file "$OS_RELEASE"
  install_root_file branding/apply-os-release /usr/local/lib/archy47/apply-os-release 755
  install_root_file branding/pacman-hooks/archy47-os-release.hook /etc/pacman.d/hooks/archy47-os-release.hook
  as_root /usr/local/lib/archy47/apply-os-release
}

# The version this machine says it runs (empty if it never had Archy47's os-release).
installed_version() { sed -n 's/^VERSION="\(.*\)"$/\1/p' "$OS_RELEASE" 2>/dev/null || true; }

install_branding() {
  step "Look and feel"
  local version size
  version=$(<"$ARCHY47_ROOT/VERSION")

  install_root_file branding/logo/logo.ansi /usr/share/archy47/logo.ansi
  install_root_file branding/logo/logo.svg /usr/share/archy47/logo.svg
  install_root_file branding/logo/logo.svg /usr/share/icons/hicolor/scalable/apps/archy47.svg
  for size in 64 256 512; do
    install_root_file "branding/logo/logo-$size.png" "/usr/share/archy47/logo-$size.png"
  done
  as_root rm -f /usr/share/archy47/logo.txt   # the older text logo
  has_cmd gtk-update-icon-cache && as_root gtk-update-icon-cache -qtf /usr/share/icons/hicolor

  write_os_release
  info "os-release: Archy47 $version (Arch's original stays in /usr/lib/os-release)"

  if [[ $BOOTLOADER = systemd-boot && $DRY_RUN = 1 ]]; then
    info "[dry-run] would name the boot menu entries 'Archy47'"
  elif [[ $BOOTLOADER = systemd-boot ]]; then
    local esp entries e
    esp=$(bootctl --print-esp-path 2>/dev/null || true)
    [[ -n $esp ]] && entries=$(sudo find "$esp/loader/entries" -name '*.conf' 2>/dev/null || true)
    for e in ${entries:-}; do
      if sudo grep -qE '^title[[:space:]]+(Arch Linux|Archy47)' "$e"; then
        if sudo grep -q 'fallback' "$e"; then
          as_root sed -i -E 's/^title[[:space:]]+.*/title   Archy47 (recovery)/' "$e"
        else
          as_root sed -i -E 's/^title[[:space:]]+.*/title   Archy47/' "$e"
        fi
      fi
    done
  fi
  ok "Archy47 name, logo and boot menu"
}
