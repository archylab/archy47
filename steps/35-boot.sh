# shellcheck shell=bash
# A clean boot: no menu, no scrolling text, the Predarch splash, then the login screen.
# Works with systemd-boot and GRUB. Hold Space (systemd-boot) or Esc (GRUB) at power-on
# for the menu; the recovery entry stays verbose for when something's wrong.

QUIET_PARAMS=(quiet splash loglevel=3 rd.udev.log_level=3 udev.log_level=3 systemd.show_status=auto
  rd.systemd.show_status=auto vt.global_cursor_default=0 plymouth.ignore-serial-consoles)

# The last console= on the kernel command line is the main console, and Plymouth only
# draws its splash there. Images made for servers and VMs often end with a serial
# console (console=ttyS0); move console=tty0 to the end so the screen comes first.
screen_console_last() {   # screen_console_last "<cmdline>"  -> prints the fixed cmdline
  local p
  local w out=()
  if [[ " $1 " != *" console="* ]]; then printf '%s' "$1"; return; fi
  read -ra w <<<"$1"
  for p in "${w[@]}"; do [[ $p == console=tty0 ]] || out+=("$p"); done
  printf '%s console=tty0' "${out[*]}"
}

# Add the plymouth hook to whichever mkinitcpio file defines HOOKS (the last one wins).
add_plymouth_hook() {
  local f last=""
  for f in /etc/mkinitcpio.conf /etc/mkinitcpio.conf.d/*.conf; do
    [[ -f $f ]] && grep -q '^HOOKS=' "$f" && last=$f
  done
  [[ -n $last ]] || { warn "no HOOKS= line in the mkinitcpio config; splash not enabled"; return 1; }
  grep -qE '^HOOKS=.*\bplymouth\b' "$last" && return 1
  if grep -qE '^HOOKS=.*\bsystemd\b' "$last"; then
    as_root sed -i -E '/^HOOKS=/ s/\bsystemd\b/systemd plymouth/' "$last"
  else
    as_root sed -i -E '/^HOOKS=/ s/\budev\b/udev plymouth/' "$last"
  fi
  info "initramfs: plymouth hook added ($last)"
}

quiet_systemd_boot() {
  local esp e p changed=0
  esp=$(bootctl --print-esp-path 2>/dev/null || true)
  [[ -n $esp ]] || return 0
  for e in $(sudo find "$esp/loader/entries" -name '*.conf' 2>/dev/null); do
    sudo grep -qiE 'fallback|recovery' "$e" && continue
    for p in "${QUIET_PARAMS[@]}"; do
      if ! sudo grep -qE "^options .*(^| )${p%%=*}(=| |$)" "$e"; then
        as_root sed -i -E "s/^(options .*)$/\1 $p/" "$e"
        changed=1
      fi
    done
    local opts fixed
    opts=$(sudo sed -n 's/^options[[:space:]]*//p' "$e" | head -1)
    fixed=$(screen_console_last "$opts")
    if [[ $fixed != "$opts" ]]; then
      as_root sed -i -E "s|^options .*|options $fixed|" "$e"
      changed=1
    fi
  done
  ((changed)) && info "systemd-boot: quiet parameters added"
  local conf=$esp/loader/loader.conf
  if sudo test -f "$conf"; then
    if sudo grep -qE '^timeout' "$conf"; then
      as_root sed -i -E 's/^timeout.*/timeout 0/' "$conf"
    else
      echo "timeout 0" | as_root tee -a "$conf" >/dev/null
    fi
  fi
  info "systemd-boot: menu hidden (hold Space at power-on)"
}

# set_grub KEY VALUE: set a line in /etc/default/grub.
set_grub() {
  local f=/etc/default/grub
  if grep -qE "^#?$1=" "$f"; then
    as_root sed -i -E "s|^#?$1=.*|$1=$2|" "$f"
  else
    echo "$1=$2" | as_root tee -a "$f" >/dev/null
  fi
}

quiet_grub() {
  local f=/etc/default/grub p cmdline
  [[ -f $f ]] || return 0
  set_grub GRUB_TIMEOUT 0
  set_grub GRUB_TIMEOUT_STYLE hidden
  set_grub GRUB_RECORDFAIL_TIMEOUT 0
  cmdline=$(sed -n 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/\1/p' "$f")
  for p in "${QUIET_PARAMS[@]}"; do
    [[ " $cmdline " == *" ${p%%=*}="* || " $cmdline " == *" $p "* ]] || cmdline+=" $p"
  done
  cmdline=$(screen_console_last "${cmdline# }")
  set_grub GRUB_CMDLINE_LINUX_DEFAULT "\"$cmdline\""
  # GRUB prints "Loading Linux ..." itself; silence those lines in the generated menu.
  # shellcheck disable=SC2016  # the $( is literal text in 10_linux
  if [[ -f /etc/grub.d/10_linux ]] && grep -q 'message="$(gettext_printf "Loading' /etc/grub.d/10_linux; then
    as_root sed -i -E 's/^(\s*)(message="\$\(gettext_printf "Loading)/\1: # \2/' /etc/grub.d/10_linux
  fi
  as_root grub-mkconfig -o /boot/grub/grub.cfg
  info "GRUB: menu hidden (hold Esc at power-on), quiet parameters added"
}

install_boot() {
  step "Boot"
  install_root_file system/etc/sysctl.d/20-predarch-quiet-console.conf /etc/sysctl.d/20-predarch-quiet-console.conf
  local f
  for f in predarch.plymouth predarch.script logo.png dot.png; do
    install_root_file "branding/plymouth/predarch/$f" "/usr/share/plymouth/themes/predarch/$f"
  done

  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would add the plymouth hook, set the Predarch splash, add"
    info "[dry-run] ${QUIET_PARAMS[*]} and hide the boot menu ($BOOTLOADER)"
    return 0
  fi

  local rebuild=0
  add_plymouth_hook && rebuild=1
  if [[ $(plymouth-set-default-theme 2>/dev/null) != predarch ]]; then
    as_root plymouth-set-default-theme predarch
    rebuild=1
  fi
  case $BOOTLOADER in
    systemd-boot) quiet_systemd_boot ;;
    grub)         quiet_grub ;;
    *)            warn "unknown boot loader: add '${QUIET_PARAMS[*]}' to your kernel command line" ;;
  esac
  ((rebuild)) && as_root mkinitcpio -P
  ok "Predarch splash, silent start"
}
