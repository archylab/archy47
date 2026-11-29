# shellcheck shell=bash

finish() {
  step "Done"
  if [[ $DRY_RUN = 1 ]]; then
    info "Dry run finished. Nothing was changed. Run without --dry-run to install."
    return 0
  fi
  info "Reboot to start Predarch:  systemctl reboot"
  info "Then: Super+Shift+/ lists every keybind, Super+A opens archpilot."
  info "Your accounts aren't part of Predarch: set git up with"
  info "  git config --global user.name 'Your Name'; git config --global user.email you@example.com"
}
