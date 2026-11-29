# shellcheck shell=bash
# Copy Predarch's desktop config into ~/.config. Files it replaces are backed up;
# files Predarch doesn't ship (DMS's generated hypr/dms/*.lua, hypr/user/local.lua) are left alone.

install_user_config() {
  step "Desktop config (~/.config)"
  local backup
  backup="$HOME/.config/predarch-backup/$(date +%Y%m%d-%H%M%S)"

  local opts=(-a --checksum --itemize-changes --backup "--backup-dir=$backup")
  [[ $DRY_RUN = 1 ]] && opts+=(--dry-run)
  local changes
  changes=$(rsync "${opts[@]}" "$PREDARCH_ROOT/config/" "$HOME/.config/" | grep -v '^\.' || true)  # '.' = attributes only, no content change
  if [[ -z $changes ]]; then
    ok "already up to date"
  else
    local line
    while IFS= read -r line; do info "$line"; done <<<"$changes"
    [[ -d $backup ]] && info "replaced files backed up to ${backup/#$HOME/\~}"
  fi

  if [[ $DRY_RUN = 0 && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    if "$HOME/.config/hypr/check.sh" --reload >/dev/null; then
      ok "Hyprland config valid, reloaded"
    else
      warn "Hyprland reports config errors; run ~/.config/hypr/check.sh to see them"
    fi
  fi
}
