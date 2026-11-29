# shellcheck shell=bash
# Hardware: the quirks in hardware/quirks.conf that this machine matches, then the
# hardware profile's own setup.

# Each matching quirk as one line: name|packages|services (fields trimmed).
matching_quirks() {
  local name when pkgs units cond ok conds
  while IFS='|' read -r name when pkgs units; do
    read -r name <<<"$name"; read -r pkgs <<<"$pkgs"; read -r units <<<"$units"   # trim
    [[ -z $name || $name == \#* ]] && continue
    read -ra conds <<<"$when"
    ok=1
    for cond in "${conds[@]}"; do hw_is "$cond" || { ok=0; break; }; done
    ((ok)) && printf '%s|%s|%s\n' "$name" "$pkgs" "$units"
  done < "$ARCHY47_ROOT/hardware/quirks.conf"
  return 0
}

# Packages the matching quirks need (called by the Packages step).
hardware_packages() {
  local name pkgs units list
  while IFS='|' read -r name pkgs units; do
    read -ra list <<<"$pkgs"
    ((${#list[@]})) && printf '%s\n' "${list[@]}"
  done < <(matching_quirks)
  return 0
}

apply_quirks() {
  local name pkgs units u fn list applied=()
  # The list comes in on fd 3, so nothing a quirk runs (sudo included) can read it.
  while IFS='|' read -r -u3 name pkgs units; do
    read -ra list <<<"$units"
    fn=quirk_${name//-/_}
    if declare -F "$fn" >/dev/null; then
      "$fn" || { warn "quirk $name did not finish"; continue; }
    fi
    for u in "${list[@]}"; do
      # Offline installs may not have the package yet; the next run enables it.
      systemctl list-unit-files "$u" >/dev/null 2>&1 || [[ $DRY_RUN = 1 ]] || continue 2
      enable_units "$u"
    done
    applied+=("$name")
  done 3< <(matching_quirks)
  if ((${#applied[@]})); then
    local IFS=' '
    info "Quirks: ${applied[*]}"
  fi
  return 0
}

# Older Archy47 versions handled these differently; drop their leftovers.
retire_old_quirks() {
  local old=/etc/systemd/system/archy47-mt7925-bluetooth-shutdown.service
  if [[ -f $old ]]; then
    as_root systemctl disable archy47-mt7925-bluetooth-shutdown.service >/dev/null 2>&1 || true
    as_root rm -f "$old"
  fi
  as_root rm -f /etc/systemd/zram-generator.conf.d/90-archy47-low-memory.conf \
    /etc/sysctl.d/90-archy47-low-memory.conf
}

# MediaTek MT7925: after a warm reboot the Bluetooth half of the card can stay missing.
# Taking btusb out whenever bluetoothd stops (shutdown included) and putting it back
# before bluetoothd starts keeps the card in a state it comes back from.
quirk_mt7925_bluetooth() {
  install_root_file system/etc/systemd/system/bluetooth.service.d/archy47-mt7925.conf \
    /etc/systemd/system/bluetooth.service.d/archy47-mt7925.conf
}

# Wi-Fi region: the country of the configured time zone, given to cfg80211 when it loads,
# so the channels and transmit power allowed there are available. Left alone if a region
# is already set either way.
quirk_wifi_region() {
  local conf=/etc/modprobe.d/archy47-wifi-region.conf tz cc zone _
  [[ -f $conf ]] && return 0
  grep -qs '^WIRELESS_REGDOM=' /etc/conf.d/wireless-regdom && return 0
  grep -qs 'ieee80211_regdom=' /etc/modprobe.d/*.conf && return 0
  tz=$(readlink -f /etc/localtime 2>/dev/null) || return 0
  tz=${tz#*/zoneinfo/}
  while read -r cc _ zone _; do
    [[ $cc == \#* ]] && continue
    [[ $zone == "$tz" ]] && break
    cc=""
  done < /usr/share/zoneinfo/zone.tab
  [[ $cc =~ ^[A-Z]{2}$ ]] || return 0
  printf '# Wi-Fi region from the time zone (%s). Archy47.\noptions cfg80211 ieee80211_regdom=%s\n' \
    "$tz" "$cc" | write_root_file "$conf"
}

# NetworkManager runs the network. A leftover systemd-networkd or iwd (archinstall can
# enable them) competes with it for the same interfaces, and wait-online then holds up
# every boot.
quirk_networkd_off() {
  local u
  for u in systemd-networkd.service systemd-networkd.socket iwd.service; do
    systemctl is-enabled --quiet "$u" 2>/dev/null && as_root systemctl disable "$u" >/dev/null 2>&1
  done
  as_root systemctl mask systemd-networkd-wait-online.service >/dev/null 2>&1 || true
}

# 8 GB or less: zram is already sized to all of RAM there (zram-generator.conf); this
# makes the kernel use it eagerly, so idle browser tabs get compressed instead of the
# desktop stalling.
quirk_low_memory() {
  install_root_file system/etc/sysctl.d/90-archy47-zram-eager.conf /etc/sysctl.d/90-archy47-zram-eager.conf
}

install_hardware() {
  step "Laptop support"
  retire_old_quirks
  apply_quirks
  local script=$ARCHY47_ROOT/hardware/$PROFILE/install.sh
  if [[ -f $script ]]; then
    # shellcheck source=/dev/null
    source "$script"
    declare -F profile_install >/dev/null || die "hardware/$PROFILE/install.sh has no profile_install()"
    profile_install
  else
    ok "no laptop-specific extras"
  fi
}
