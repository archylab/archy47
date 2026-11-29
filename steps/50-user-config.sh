# shellcheck shell=bash
# Copy Archy47's desktop config into ~/.config. Files it replaces are backed up;
# files Archy47 doesn't ship (DMS's generated hypr/dms/*.lua, hypr/user/local.lua) are left alone.

install_user_config() {
  step "Desktop"
  local backup
  backup="$HOME/.config/archy47-backup/$(date +%Y%m%d-%H%M%S)"

  local opts=(-a --checksum --itemize-changes --backup "--backup-dir=$backup")
  [[ $DRY_RUN = 1 ]] && opts+=(--dry-run)
  local changes
  changes=$(rsync "${opts[@]}" "$ARCHY47_ROOT/config/" "$HOME/.config/" | grep -v '^\.' || true)  # '.' = attributes only, no content change
  local line n=0
  while IFS= read -r line; do [[ -n $line ]] && { info "$line"; n=$((n + 1)); }; done <<<"$changes"
  [[ -d $backup ]] && info "replaced files backed up to ${backup/#$HOME/\~}"

  init_theme
  init_shell_style
  init_desktop_widgets
  link_agent_guides
  init_agent_statusline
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

# Desktop widgets. Coming from Predarch: its widgets get Archy47's names, so they keep
# showing. A fresh desktop gets Archy47's set (clock, weather, calendar, agent limits),
# written before the shell first starts, since it reads widget positions only then.
init_desktop_widgets() {
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would set up Archy47's desktop widgets"
    return 0
  fi
  local w=/usr/local/bin/archy47-widgets
  [[ -x $w ]] || return 0
  "$w" rename predarch archy47 >/dev/null 2>&1 || true
  if ! dms ipc call settings get fontFamily >/dev/null 2>&1; then
    "$w" defaults >/dev/null 2>&1 && info "desktop widgets: clock, weather, calendar, agent limits"
  fi
  return 0
}

# First install only: Crimson, dark, with GTK and Qt apps following the theme.
# Someone who already picked a theme keeps it.
init_theme() {
  local settings=$HOME/.config/dms/settings.json
  if [[ -f $settings ]] && grep -q '"matugenSeedColor"' "$settings"; then
    info "theme: keeping your current theme ($(archy47-theme list 2>/dev/null | grep -o '^ *[a-z#0-9]* .*<- current' | awk '{print $1}'))"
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
# The wallpaper picker and next/previous use Archy47's own set.
d.setdefault("wallpaperCyclingFolder", "/usr/share/backgrounds/archy47")
d.setdefault("wallpaperCyclingEnabled", False)
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(d, open(p, "w"), indent=2)
PY
  /usr/local/bin/archy47-theme crimson >/dev/null 2>&1 || true
  /usr/local/bin/archy47-theme dark >/dev/null 2>&1 || true
  # Start on the signature wallpaper rather than a random red one.
  dms ipc call wallpaper set /usr/share/backgrounds/archy47/archy47-signature.png >/dev/null 2>&1 || true
  info "theme: Crimson, dark, signature wallpaper"
}

# Archy47's look for the shell (archy47-style agent: black panels with a signal-red
# hairline, 2px corners, a flat bar on the top edge, the Agents panel), applied once per style version so later changes in Shell settings
# stick. The marker is a separate file because DMS drops unknown keys from settings.json.
# A first install has no bar yet; archy47-session applies the style at first login.
SHELL_STYLE=3   # 2: elegant replaced pixel; 3: agent, Archy47's own look, replaces elegant
init_shell_style() {
  local marker=$HOME/.config/archy47/shell-style
  [[ $(cat "$marker" 2>/dev/null) -ge $SHELL_STYLE ]] 2>/dev/null && return 0
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would apply the Archy47 shell style (version $SHELL_STYLE)"
    return 0
  fi
  # Turn the Agents bar plugin on (config/dms/plugins/AgentsPanel).
  python3 - "$HOME/.config/dms/plugin_settings.json" <<'PY'
import json, os, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except (OSError, ValueError):
    d = {}
d.setdefault("archy47Agents", {})["enabled"] = True
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(d, open(p, "w"), indent=2)
PY
  if [[ -f $HOME/.config/dms/settings.json ]]; then
    /usr/local/bin/archy47-style agent >/dev/null 2>&1 || warn "couldn't apply the shell style; run archy47-style agent"
  fi
  mkdir -p "${marker%/*}" && echo "$SHELL_STYLE" > "$marker"
  info "shell style: agent (black and signal red, 2px corners, Agents panel)"
}

# Claude Code reports its plan limits only to its status line; Archy47's status line
# saves them for the Agents panel. Set it only when the user has none of their own.
init_agent_statusline() {
  local settings=$HOME/.claude/settings.json
  has_cmd claude || [[ -d $HOME/.claude ]] || return 0
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would set Claude Code's status line to archy47-agent-statusline (if unset)"
    return 0
  fi
  python3 - "$settings" <<'PY'
import json, os, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except (OSError, ValueError):
    d = {}
if "statusLine" in d:
    sys.exit(0)
d["statusLine"] = {"type": "command", "command": "/usr/local/bin/archy47-agent-statusline"}
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(d, open(p, "w"), indent=2)
PY
}

# Point the AI command-line tools at the Archy47 guide, in a marked block so the
# user's own instructions in those files stay as they are.
link_agent_guides() {
  local guide=/usr/share/archy47/AGENTS.md
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would add the Archy47 guide to ~/.claude/CLAUDE.md and ~/.codex/AGENTS.md"
    return 0
  fi
  python3 - "$guide" <<'PY'
import pathlib, re, sys
guide = pathlib.Path(sys.argv[1])
home = pathlib.Path.home()
begin, end = "<!-- archy47:begin -->", "<!-- archy47:end -->"
targets = {
    # Claude Code follows @imports in its user memory file.
    home / ".claude/CLAUDE.md": f"This machine runs Archy47. Follow its guide:\n@{guide}",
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
  info "AI tools: Archy47 guide linked for Claude Code and Codex"
}
