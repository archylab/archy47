# shellcheck shell=bash
# Check this is a booted Arch system we can safely install onto.

preflight() {
  step "Checking the system"
  [[ $EUID -ne 0 ]] || die "run as your normal user, not root (it uses sudo when needed)"
  [[ -f /etc/arch-release ]] || die "this isn't Arch Linux (no /etc/arch-release)"
  has_cmd pacman || die "pacman not found"
  [[ -d /run/systemd/system ]] || die "systemd isn't running (are you in a chroot?)"
  [[ $(uname -m) = x86_64 ]] || die "only x86_64 is supported"

  if [[ $DRY_RUN = 0 ]]; then
    has_cmd sudo || die "sudo is missing: as root, run  pacman -S sudo  and add yourself to wheel"
    sudo -v || die "sudo failed"
    # Keep sudo alive for the rest of the run.
    while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
  fi

  if ! curl -fsS --max-time 10 -o /dev/null https://archlinux.org 2>/dev/null; then
    if [[ $DRY_RUN = 1 ]]; then warn "no internet (fine for a dry run)"; else die "no internet connection"; fi
  fi

  if [[ -d /sys/firmware/efi ]]; then BOOT_MODE=uefi; else BOOT_MODE=bios; fi
  # The loader that booted us reports itself in an EFI variable (readable without root).
  if grep -q 'Product: systemd-boot' <<<"$(bootctl status 2>/dev/null)"; then
    BOOTLOADER=systemd-boot
  else
    BOOTLOADER=other
  fi
  ok "Arch $(uname -r), $BOOT_MODE, bootloader: $BOOTLOADER"
}
