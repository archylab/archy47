# shellcheck shell=bash
# The Archelon name and logo: os-release, the boot menu, fastfetch and the icon theme.

# /etc/os-release says Archelon and its version (also run by archelon-update when VERSION changes).
OS_RELEASE=${ARCHELON_OS_RELEASE:-/usr/share/archelon/os-release}
write_os_release() {
  sed -e "s|@VERSION@|$(<"$ARCHELON_ROOT/VERSION")|" -e "s|@URL@|$ARCHELON_URL|g" "$ARCHELON_ROOT/branding/os-release.in" \
    | write_root_file "$OS_RELEASE"
  install_root_file branding/apply-os-release /usr/local/lib/archelon/apply-os-release 755
  install_root_file branding/pacman-hooks/archelon-os-release.hook /etc/pacman.d/hooks/archelon-os-release.hook
  as_root /usr/local/lib/archelon/apply-os-release
}

# The version this machine says it runs (empty if it never had Archelon's os-release).
installed_version() { sed -n 's/^VERSION="\(.*\)"$/\1/p' "$OS_RELEASE" 2>/dev/null || true; }

install_branding() {
  step "Look and feel"
  local version size
  version=$(<"$ARCHELON_ROOT/VERSION")

  install_root_file branding/logo/logo.ansi /usr/share/archelon/logo.ansi
  install_root_file branding/logo/logo.svg /usr/share/archelon/logo.svg
  install_root_file branding/logo/logo.svg /usr/share/icons/hicolor/scalable/apps/archelon.svg
  for size in 64 256 512; do
    install_root_file "branding/logo/logo-$size.png" "/usr/share/archelon/logo-$size.png"
  done
  as_root rm -f /usr/share/archelon/logo.txt   # the older text logo
  has_cmd gtk-update-icon-cache && as_root gtk-update-icon-cache -qtf /usr/share/icons/hicolor

  write_os_release
  info "os-release: Archelon $version (Arch's original stays in /usr/lib/os-release)"

  if [[ $BOOTLOADER = systemd-boot && $DRY_RUN = 1 ]]; then
    info "[dry-run] would name the boot menu entries 'Archelon'"
  elif [[ $BOOTLOADER = systemd-boot ]]; then
    local esp entries e
    esp=$(bootctl --print-esp-path 2>/dev/null || true)
    [[ -n $esp ]] && entries=$(sudo find "$esp/loader/entries" -name '*.conf' 2>/dev/null || true)
    for e in ${entries:-}; do
      if sudo grep -qE '^title[[:space:]]+(Arch Linux|Archelon)' "$e"; then
        if sudo grep -q 'fallback' "$e"; then
          as_root sed -i -E 's/^title[[:space:]]+.*/title   Archelon (recovery)/' "$e"
        else
          as_root sed -i -E 's/^title[[:space:]]+.*/title   Archelon/' "$e"
        fi
      fi
    done
  fi
  ok "Archelon name, logo and boot menu"
}
