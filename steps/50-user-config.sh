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

  init_theme

  if [[ $DRY_RUN = 0 && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    if "$HOME/.config/hypr/check.sh" --reload >/dev/null; then
      ok "Hyprland config valid, reloaded"
    else
      warn "Hyprland reports config errors; run ~/.config/hypr/check.sh to see them"
    fi
  fi
}

# First install only: Predator Red, dark, with GTK and Qt apps following the theme.
# Someone who already picked a theme keeps it.
init_theme() {
  local settings=$HOME/.config/dms/settings.json
  if [[ -f $settings ]] && grep -q '"matugenSeedColor"' "$settings"; then
    info "theme: keeping your current theme ($(predarch-theme list 2>/dev/null | grep -o '^ *[a-z#0-9]* .*<- current' | awk '{print $1}'))"
    return 0
  fi
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would set the theme to Predator Red, dark mode"
    return 0
  fi
  python3 - "$settings" <<'PY'
import json, os, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except (OSError, ValueError):
    d = {}
# Let DankMaterialShell colour every app it knows, not only itself.
for k in ("Gtk", "Hyprland", "Ghostty", "Firefox", "Kcolorscheme", "Vscode", "Zed", "Qt5ct", "Qt6ct"):
    d.setdefault("matugenTemplate" + k, True)
d.setdefault("runUserMatugenTemplates", True)
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(d, open(p, "w"), indent=2)
PY
  /usr/local/bin/predarch-theme predator >/dev/null 2>&1 || true
  /usr/local/bin/predarch-theme dark >/dev/null 2>&1 || true
  ok "theme: Predator Red, dark (change it any time: launcher > Theme)"
}
