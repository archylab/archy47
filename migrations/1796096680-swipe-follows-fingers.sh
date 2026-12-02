# shellcheck shell=bash
# The 3-finger swipe between workspaces now follows your fingers (drag part of the way and
# let go, or flick across) instead of switching once the swipe is over. The new lines are
# in config/hypr/user/input.lua and workspaces.lua; this brings them to installed copies,
# both files or neither, since the swipe asks workspaces.lua what lies each way.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
input=$conf/user/input.lua
ws=$conf/user/workspaces.lua
new=$ARCHELON_ROOT/config/hypr/user
[[ -f $input && ! -L $input && -f $ws && ! -L $ws ]] || exit 0
[[ -f $new/input.lua && -f $new/workspaces.lua ]] || exit 0
grep -q 'action = "workspace"' "$input" && grep -q '^function M.neighbour' "$ws" && exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$input" "$backup/input.lua"
cp -a "$ws" "$backup/workspaces.lua"

python3 - "$input" "$ws" "$new" <<'PY' || { rm -rf "${backup%/hypr/user}"; warn "input.lua or workspaces.lua: changed by you; the 3-finger swipe still switches when you let go"; exit 0; }
import sys
input_path, ws_path, new = sys.argv[1:]

def between(text, start, end):
    a = text.find(start)
    b = text.find(end, a + 1) if a >= 0 else -1
    if a < 0 or b < 0:
        sys.exit(1)
    return a, b

SWIPE, OVERVIEW = "-- Touchpad: 3-finger swipe left/right switches workspace", "-- Touchpad: 3-finger swipe up opens"
NEIGHBOUR, STEP = "-- What lies `delta` steps along the row", "function M.step(delta)"
ALWAYS, CLEAR = "-- The desktop is always there", "-- Keep the desktop clear"

text, shipped = open(input_path).read(), open(new + "/input.lua").read()
if 'action = "workspace"' not in text:
    a, b = between(text, SWIPE, OVERVIEW)
    if 'require("user.workspaces").step(dx < 0 and 1 or -1)' not in text[a:b]:
        sys.exit(1)  # not the swipe Archelon shipped
    na, nb = between(shipped, SWIPE, OVERVIEW)
    text = text[:a] + shipped[na:nb] + text[b:]

wtext, wshipped = open(ws_path).read(), open(new + "/workspaces.lua").read()
if "function M.neighbour" not in wtext:
    for start, end in ((NEIGHBOUR, STEP), (ALWAYS, CLEAR)):
        na, nb = between(wshipped, start, end)
        at = wtext.find(end)
        if at < 0 or "function M.target" not in wtext:
            sys.exit(1)
        wtext = wtext[:at] + wshipped[na:nb] + wtext[at:]

open(input_path, "w").write(text)
open(ws_path, "w").write(wtext)
PY
info "input.lua, workspaces.lua: the 3-finger swipe follows your fingers (old copies in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/input.lua" "$input"
    cp -a "$backup/workspaces.lua" "$ws"
    hypr_ok --reload || true
    warn "Hyprland rejected the new swipe; put the old files back"
    exit 1
  fi
fi
