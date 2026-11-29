# shellcheck shell=bash

finish() {
  local took=$((SECONDS - ${START_TIME:-0}))
  step "Done in $((took / 60))m $((took % 60))s"
  if [[ $DRY_RUN = 1 ]]; then
    info "Dry run finished. Nothing was changed. Run without --dry-run to install."
    return 0
  fi
  info "Reboot to start Predarch:  systemctl reboot"
  info ""
  info "Then:"
  info "  Super+Space      launcher (File Manager, Email, Theme, Screenshot: ...)"
  info "  Super+Shift+/    every keybind"
  info "  Super+A          archpilot"
  info "  gh auth login    connect GitHub;  claude, codex, grok, agy: sign in with your accounts"
}
