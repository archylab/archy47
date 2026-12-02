# shellcheck shell=bash
# Archy47 is now Archelon: this user's side of the rename (the system's is the migration
# before this one). Moves ~/.config/archy47 and ~/.local/state/archy47 (with the record of
# done migrations), renames the names inside your config (Hyprland, the shell's settings
# and widgets, the wallpaper, Ghostty, fastfetch), moves the automatic-update timer, and
# points Claude Code and Codex at the new guide. Files linked into a repo (distro-dev)
# are left to it; changed files are backed up to ~/.config/archelon-backup/<date>/ first.

cfg=${XDG_CONFIG_HOME:-$HOME/.config}
state=${XDG_STATE_HOME:-$HOME/.local/state}
data=${XDG_DATA_HOME:-$HOME/.local/share}
backup=$cfg/archelon-backup/$(date +%Y%m%d-%H%M%S)-rename

# Merge one folder into its new name; files already there win.
merge() {
  local src=$1 dst=$2
  [[ -d $src && ! -L $src ]] || return 0
  mkdir -p "$dst"
  cp -an "$src/." "$dst/"
  rm -rf "$src"
}
merge "$state/archy47" "$state/archelon"
merge "$cfg/archy47" "$cfg/archelon"
# distro-dev's shell build is made from the old QML names: drop it, distro-dev rebuilds it.
rm -rf "$data/distro-dev/archy47"
rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/archy47"   # old update logs
[[ $(cat "$state/distro-dev/active" 2>/dev/null) = archy47 ]] && echo archelon > "$state/distro-dev/active"

# The names inside config files (real files only: links belong to their repo).
retext() {
  local f=$1
  # Text only: databases and other binary files are never edited.
  [[ -f $f && ! -L $f ]] && grep -qIE 'archy47|Archy47|ARCHY47|archylab' "$f" 2>/dev/null || return 0
  mkdir -p "$backup$(dirname "${f#"$HOME"}")"
  cp -a "$f" "$backup${f#"$HOME"}"
  sed -i -e 's#archylab/archy47-iso#getarchelon/archelon-iso#g' \
    -e 's#archylab/archy47#getarchelon/archelon-linux#g' -e 's#archylab#getarchelon#g' \
    -e 's#backgrounds/archy47/archy47-contract#backgrounds/archelon/archelon-carapace#g' \
    -e 's#backgrounds/archy47/archy47-signal#backgrounds/archelon/archelon-tide#g' \
    -e 's/archy47/archelon/g; s/Archy47/Archelon/g; s/ARCHY47/ARCHELON/g' "$f"
  info "renamed inside ${f/#$HOME/\~}"
}
while IFS= read -r -d '' f; do retext "$f"; done < <(
  find "$cfg/hypr" "$cfg/dms" "$cfg/ghostty" "$cfg/fastfetch" "$cfg/systemd/user" \
       "$state/DankMaterialShell" "$state/dms" "$data/applications" \
       -xdev -type f -size -2M -print0 2>/dev/null)

# The automatic-update timer (archelon-update --auto on) under its new name.
units=$cfg/systemd/user
if [[ -f $units/archy47-update.timer ]]; then
  systemctl --user disable --now archy47-update.timer >/dev/null 2>&1 || true
  mv "$units/archy47-update.timer" "$units/archelon-update.timer"
  [[ -f $units/archy47-update.service ]] && mv "$units/archy47-update.service" "$units/archelon-update.service"
  systemctl --user daemon-reload 2>/dev/null || true
  systemctl --user enable --now archelon-update.timer >/dev/null 2>&1 || warn "couldn't enable archelon-update.timer"
  info "automatic updates: archelon-update.timer"
fi

# Claude Code and Codex: drop the old guide block; the new one points at Archelon's guide.
python3 - <<'PY'
import pathlib, re
home = pathlib.Path.home()
for p in (home / ".claude/CLAUDE.md", home / ".codex/AGENTS.md"):
    if p.is_file() and "<!-- archy47:begin -->" in p.read_text():
        t = re.sub(r"\n*<!-- archy47:begin -->.*?<!-- archy47:end -->\n?", "\n", p.read_text(), flags=re.S)
        p.write_text(t.strip() + "\n" if t.strip() else "")
PY
if [[ -e ${ARCHELON_GUIDE:-/usr/share/archelon/AGENTS.md} ]]; then
  # shellcheck source=/dev/null
  source "$ARCHELON_ROOT/steps/50-user-config.sh"
  link_agent_guides >/dev/null
fi

# A running desktop picks the new names up now.
systemctl --user daemon-reload 2>/dev/null || true
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && has_cmd hyprctl; then
  hyprctl reload >/dev/null 2>&1 || true
fi
systemctl --user try-restart dms.service 2>/dev/null || true
exit 0
