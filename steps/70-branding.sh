# shellcheck shell=bash
# Predarch name in os-release, the boot menu and fastfetch.

install_branding() {
  step "Branding"
  local version url
  version=$(<"$PREDARCH_ROOT/VERSION")
  url=$PREDARCH_URL

  install_root_file branding/logo.txt /usr/share/predarch/logo.txt
  sed -e "s|@VERSION@|$version|" -e "s|@URL@|$url|g" "$PREDARCH_ROOT/branding/os-release.in" \
    | write_root_file /usr/share/predarch/os-release
  install_root_file branding/apply-os-release /usr/local/lib/predarch/apply-os-release 755
  install_root_file branding/pacman-hooks/predarch-os-release.hook /etc/pacman.d/hooks/predarch-os-release.hook
  as_root /usr/local/lib/predarch/apply-os-release
  info "os-release: Predarch $version (Arch's original stays in /usr/lib/os-release)"

  if [[ $BOOTLOADER = systemd-boot && $DRY_RUN = 1 ]]; then
    info "[dry-run] would rename 'Arch Linux' boot menu entries to 'Predarch'"
  elif [[ $BOOTLOADER = systemd-boot ]]; then
    local esp entries e
    esp=$(bootctl --print-esp-path 2>/dev/null || true)
    [[ -n $esp ]] && entries=$(sudo find "$esp/loader/entries" -name '*.conf' 2>/dev/null || true)
    for e in ${entries:-}; do
      if as_root grep -qE '^title[[:space:]]+Arch Linux' "$e"; then
        if as_root grep -q 'fallback' "$e"; then
          as_root sed -i -E 's/^title[[:space:]]+.*/title   Predarch (fallback initramfs)/' "$e"
        else
          as_root sed -i -E 's/^title[[:space:]]+.*/title   Predarch/' "$e"
        fi
        info "boot menu: ${e##*/} -> Predarch"
      fi
    done
  fi
  ok "branding applied"
}
