# shellcheck shell=bash
# Settings (and the shell's other windows) open where you are, floating over Home,
# instead of being moved to a new workspace out of view like apps are.
# config/hypr/user/workspaces.lua has the new lines; this adds them to installed copies.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
ws=$conf/user/workspaces.lua
[[ -f $ws && ! -L $ws ]] || exit 0
grep -q 'org.quickshell' "$ws" && exit 0
old='    if not w or not M.is_desktop(w.workspace) then return end'
grep -qxF -- "$old" "$ws" || { warn "workspaces.lua: changed by you; Settings may open on a new workspace from Home"; exit 0; }

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$ws" "$backup/workspaces.lua"
python3 - "$ws" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = "    if not w or not M.is_desktop(w.workspace) then return end\n"
new = old + ("    -- The shell's own windows (Settings, its dialogs) float over Home instead.\n"
             "    local class = (w.class ~= \"\" and w.class) or w.initial_class or \"\"\n"
             "    if class == \"org.quickshell\" or class == \"dev.duxlabs.shell\" then return end\n")
open(p, "w").write(s.replace(old, new, 1))
PY
info "workspaces.lua: the shell's windows stay over Home (old copy in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/workspaces.lua" "$ws"
    hypr_ok --reload || true
    warn "Hyprland rejected the new workspaces.lua; put the old one back"
    exit 1
  fi
fi
