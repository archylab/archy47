# shellcheck shell=bash
# Copy Predarch's desktop config into ~/.config. Files it replaces are backed up;
# files Predarch doesn't ship (DMS's generated hypr/dms/*.lua, hypr/user/local.lua) are left alone.

install_user_config() {
  step "Desktop"
  local backup
  backup="$HOME/.config/predarch-backup/$(date +%Y%m%d-%H%M%S)"

  local opts=(-a --checksum --itemize-changes --backup "--backup-dir=$backup")
  [[ $DRY_RUN = 1 ]] && opts+=(--dry-run)
  local changes
  changes=$(rsync "${opts[@]}" "$PREDARCH_ROOT/config/" "$HOME/.config/" | grep -v '^\.' || true)  # '.' = attributes only, no content change
  local line n=0
  while IFS= read -r line; do [[ -n $line ]] && { info "$line"; n=$((n + 1)); }; done <<<"$changes"
  [[ -d $backup ]] && info "replaced files backed up to ${backup/#$HOME/\~}"

  init_theme
  link_agent_guides
  # Folders open in the File Manager (COSMIC Files).
  [[ $DRY_RUN = 0 ]] && has_cmd xdg-mime \
    && run xdg-mime default com.system76.CosmicFiles.desktop inode/directory
  ok "$( ((n)) && echo "$n config files" || echo "config up to date" ) · theme: launcher > Theme"

  if [[ $DRY_RUN = 0 && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    if "$HOME/.config/hypr/check.sh" --reload >/dev/null; then
      info "Hyprland config valid, reloaded"
    else
      warn "Hyprland reports config errors; run ~/.config/hypr/check.sh to see them"
    fi
  fi
}

# First install only: Crimson, dark, with GTK and Qt apps following the theme.
# Someone who already picked a theme keeps it.
init_theme() {
  local settings=$HOME/.config/dms/settings.json
  if [[ -f $settings ]] && grep -q '"matugenSeedColor"' "$settings"; then
    info "theme: keeping your current theme ($(predarch-theme list 2>/dev/null | grep -o '^ *[a-z#0-9]* .*<- current' | awk '{print $1}'))"
    return 0
  fi
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would set the theme to Crimson, dark mode"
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
# The wallpaper picker and next/previous use Predarch's own set.
d.setdefault("wallpaperCyclingFolder", "/usr/share/backgrounds/predarch")
d.setdefault("wallpaperCyclingEnabled", False)
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(d, open(p, "w"), indent=2)
PY
  /usr/local/bin/predarch-theme crimson >/dev/null 2>&1 || true
  /usr/local/bin/predarch-theme dark >/dev/null 2>&1 || true
  info "theme: Crimson, dark"
}

# Point the AI command-line tools at the Predarch guide, in a marked block so the
# user's own instructions in those files stay as they are.
link_agent_guides() {
  local guide=/usr/share/predarch/AGENTS.md
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would add the Predarch guide to ~/.claude/CLAUDE.md and ~/.codex/AGENTS.md"
    return 0
  fi
  python3 - "$guide" <<'PY'
import pathlib, re, sys
guide = pathlib.Path(sys.argv[1])
home = pathlib.Path.home()
begin, end = "<!-- predarch:begin -->", "<!-- predarch:end -->"
targets = {
    # Claude Code follows @imports in its user memory file.
    home / ".claude/CLAUDE.md": f"This machine runs Predarch. Follow its guide:\n@{guide}",
    # Codex reads ~/.codex/AGENTS.md as global instructions (no imports), so embed the text.
    home / ".codex/AGENTS.md": guide.read_text().strip() if guide.exists() else "",
}
for path, body in targets.items():
    if not body:
        continue
    block = f"{begin}\n{body}\n{end}"
    old = path.read_text() if path.exists() else ""
    if begin in old:
        new = re.sub(re.escape(begin) + r".*?" + re.escape(end), lambda _: block, old, flags=re.S)
    else:
        new = (old.rstrip() + "\n\n" if old.strip() else "") + block + "\n"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(new)
PY
  info "AI tools: Predarch guide linked for Claude Code and Codex"
}
