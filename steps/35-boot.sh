# shellcheck shell=bash
# A clean boot: no menu delay, no kernel or systemd text, a splash screen, then
# the Predarch login. Hold Space while powering on to see the boot menu.

QUIET_PARAMS=(quiet splash loglevel=3 rd.udev.log_level=3 systemd.show_status=auto
  vt.global_cursor_default=0 rd.systemd.show_status=auto)

# Add the plymouth hook to whichever mkinitcpio file defines HOOKS (the last one wins).
add_plymouth_hook() {
  local f last=""
  for f in /etc/mkinitcpio.conf /etc/mkinitcpio.conf.d/*.conf; do
    [[ -f $f ]] && grep -q '^HOOKS=' "$f" && last=$f
  done
  [[ -n $last ]] || { warn "no HOOKS= line found in mkinitcpio config; splash not enabled"; return 1; }
  if grep -qE '^HOOKS=.*\bplymouth\b' "$last"; then return 1; fi
  # After systemd (or udev), before the hooks that need to show prompts.
  if grep -qE '^HOOKS=.*\bsystemd\b' "$last"; then
    as_root sed -i -E '/^HOOKS=/ s/\bsystemd\b/systemd plymouth/' "$last"
  else
    as_root sed -i -E '/^HOOKS=/ s/\budev\b/udev plymouth/' "$last"
  fi
  info "initramfs: plymouth hook added (${last})"
  return 0
}

add_boot_params() {
  local esp e p changed=0
  esp=$(bootctl --print-esp-path 2>/dev/null || true)
  [[ -n $esp ]] || return 0
  for e in $(sudo find "$esp/loader/entries" -name '*.conf' 2>/dev/null); do
    # Leave the fallback entry verbose: it's the one to use when something's wrong.
    as_root grep -qi fallback "$e" && continue
    for p in "${QUIET_PARAMS[@]}"; do
      if ! as_root grep -qE "^options .*(^| )${p%%=*}(=| |$)" "$e"; then
        as_root sed -i -E "s/^(options .*)$/\1 $p/" "$e"
        changed=1
      fi
    done
  done
  ((changed)) && info "kernel: quiet boot parameters added"

  # Boot straight in; the menu shows while Space is held.
  local conf=$esp/loader/loader.conf
  if as_root test -f "$conf"; then
    if as_root grep -qE '^timeout' "$conf"; then
      as_root sed -i -E 's/^timeout.*/timeout 0/' "$conf"
    else
      echo "timeout 0" | as_root tee -a "$conf" >/dev/null
    fi
  fi
  info "boot menu: hidden (hold Space at power-on to show it)"
}

install_boot() {
  step "Boot experience"
  install_root_file system/etc/sysctl.d/20-predarch-quiet-console.conf /etc/sysctl.d/20-predarch-quiet-console.conf

  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would add the plymouth hook, set the bgrt splash (your laptop's logo),"
    info "[dry-run] add ${QUIET_PARAMS[*]} to the boot entries, and hide the boot menu"
    return 0
  fi

  local rebuild=0
  add_plymouth_hook && rebuild=1
  # bgrt shows the firmware's own logo (the Predator logo on Acer laptops), with a spinner.
  if [[ $(plymouth-set-default-theme 2>/dev/null) != bgrt ]]; then
    as_root plymouth-set-default-theme bgrt
    rebuild=1
  fi
  [[ $BOOTLOADER = systemd-boot ]] && add_boot_params
  if ((rebuild)); then
    info "rebuilding the initramfs"
    as_root mkinitcpio -P >/dev/null
  fi
  ok "silent boot with splash"
}
