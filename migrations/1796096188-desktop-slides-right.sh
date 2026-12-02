# shellcheck shell=bash
# Going from the desktop to a workspace slid the wrong way: the workspace came in from
# the left, though the desktop is at the far left of the row. Hyprland only works out a
# direction between two numbered workspaces, and the desktop is a named one, so
# config/hypr/user/workspaces.lua now tells the animation which side while the desktop is
# showing. This adds those lines to installed copies.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
ws=$conf/user/workspaces.lua
[[ -f $ws && ! -L $ws ]] || exit 0
grep -q 'slidefade right' "$ws" && exit 0
if [[ $(tail -n 1 "$ws") != "return M" ]] || ! grep -q '^function M.is_desktop' "$ws"; then
  warn "workspaces.lua: changed by you; from the desktop, workspaces still slide in from the left"
  exit 0
fi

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
end = "return M\n"
new = '''-- Leaving the desktop slides the way the row runs: the workspace comes in from the right.
-- Hyprland only works out a direction between two numbered workspaces, and the desktop
-- is a named one, so while it is showing the workspace animation is told which side.
-- (Speed and curve as in user/look.lua.)
function M.slide()
  local on_desktop = M.is_desktop(hl.get_active_workspace())
  hl.animation({ leaf = "workspaces", enabled = true, speed = 2.4, bezier = "glide",
                 style = on_desktop and "slidefade right 18%" or "slidefade 18%" })
end
if hl.on and hl.animation then
  hl.on("workspace.active", M.slide)
  hl.on("monitor.focused", M.slide)
  pcall(M.slide)  -- a reload while on the desktop
end

'''
open(p, "w").write(s[:-len(end)] + new + end)
PY
info "workspaces.lua: from the desktop, workspaces slide in from the right (old copy in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/workspaces.lua" "$ws"
    hypr_ok --reload || true
    warn "Hyprland rejected the new workspaces.lua; put the old one back"
    exit 1
  fi
fi
