# shellcheck shell=bash
# scope: system
# Hardening, as new installs get it (steps/30-system.sh setup_hardening): kernel settings
# (/etc/sysctl.d/30-archelon-hardening.conf), AppArmor with the profiles Arch ships (on
# the kernel command line from the next start), firmware metadata kept fresh for fwupd,
# and archelon-secureboot for Secure Boot with your own keys.

src=$ARCHELON_ROOT/system/etc/sysctl.d/30-archelon-hardening.conf
[[ -f $src ]] || exit 0
pacman -Q apparmor >/dev/null 2>&1 || as_root pacman -S --needed --noconfirm apparmor
install_root_file system/etc/sysctl.d/30-archelon-hardening.conf /etc/sysctl.d/30-archelon-hardening.conf
as_root sysctl -q -p /etc/sysctl.d/30-archelon-hardening.conf || true
install_root_file system/usr/local/bin/archelon-secureboot /usr/local/bin/archelon-secureboot 755
for u in apparmor.service fwupd-refresh.timer; do
  as_root systemctl enable "$u" >/dev/null 2>&1 || warn "couldn't enable $u"
done

# AppArmor on the kernel command line, the way the boot step adds its parameters: as
# root in one go (one password, and its reads of the root-only boot partition work).
# shellcheck disable=SC2016  # expanded by the root shell
as_root env ARCHELON_ROOT="$ARCHELON_ROOT" DRY_RUN="$DRY_RUN" bash -c '
  set -Eeuo pipefail
  source "$ARCHELON_ROOT/lib/common.sh"; trap - ERR
  source "$ARCHELON_ROOT/steps/35-boot.sh"
  if grep -q "Product: systemd-boot" <<<"$(bootctl status 2>/dev/null || true)"; then
    BOOTLOADER=systemd-boot UKI_REBUILD=0
    quiet_systemd_boot
    if ((UKI_REBUILD)); then mkinitcpio -P; fi
  elif [[ -f /etc/default/grub ]] && command -v grub-mkconfig >/dev/null; then
    BOOTLOADER=grub
    quiet_grub
  fi'
info "hardening: kernel settings now; AppArmor from the next start; archelon-secureboot"
