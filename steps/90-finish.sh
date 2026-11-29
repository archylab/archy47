# shellcheck shell=bash

finish() {
  [[ $STEP_OPEN = 1 ]] && ok ""
  local took=$((SECONDS - ${START_TIME:-0}))
  if [[ $DRY_RUN = 1 ]]; then
    printf '\n  Dry run finished in %ds. Nothing was changed.\n\n' "$took"
    return 0
  fi
  log "finished in ${took}s"
  printf '\n  %s%sPredarch is ready.%s %sInstalled in %dm %ds.%s\n\n' "$C_ACC" "$C_B" "$C_OFF" "$C_DIM" "$((took / 60))" "$((took % 60))" "$C_OFF"
  printf '  %sSuper+Space%s    apps, Theme, Screenshot\n' "$C_B" "$C_OFF"
  printf '  %sSuper+A%s        AI agents: Claude, Codex, Antigravity, Grok side by side\n' "$C_B" "$C_OFF"
  printf '  %sSuper+Shift+A%s  archpilot: change anything by chatting\n' "$C_B" "$C_OFF"
  printf '  %sSuper+Y%s        wallpapers (each one recolours the desktop)\n' "$C_B" "$C_OFF"
  printf '  %sSuper+Shift+/%s  every shortcut\n\n' "$C_B" "$C_OFF"
  printf '  %sSign in to the AI tools with your own accounts: claude, codex, grok, agy, gh auth login%s\n' "$C_DIM" "$C_OFF"
  printf '  %sInstall log: %s%s\n\n' "$C_DIM" "$LOG" "$C_OFF"
  if [[ ${ASSUME_YES:-0} != 1 && -t 0 ]]; then
    local ans
    prompt ans "Restart now to start Predarch? [Y/n]"
    [[ $ans =~ ^[Nn] ]] || systemctl reboot
  fi
}
