# shellcheck shell=bash
# The arrow keys follow the workspace row: Super + Left/Right step along Home, 1, 2, 3...
# (they used to move focus; Super + Up/Down did the stepping), Super + Up/Down select the
# previous/next window on the workspace, and Super + Ctrl + Shift + Left/Right carry the
# window along the row (past the last: a new workspace). This brings installed copies of
# user/binds.lua, user/workspaces.lua and user/look.lua to it, when their arrow lines are
# still the ones Archelon shipped; someone's own arrow binds are left alone.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
binds=$conf/user/binds.lua
wsf=$conf/user/workspaces.lua
look=$conf/user/look.lua
[[ -f $binds && ! -L $binds && -f $wsf && ! -L $wsf ]] || exit 0

arrows() {
python3 - "$@" <<'PY'
import os, sys
mode, binds, wsf, look = sys.argv[1:5]

def edit(path, pairs):
    if not os.path.isfile(path) or os.path.islink(path):
        return
    s = open(path).read()
    for old, new in pairs:
        s = s.replace(old, new)
    open(path, "w").write(s)

BINDS = [
('''-- Arrows: Super = focus, +Shift = move, +Alt = swap, +Ctrl = resize
for _, dir in ipairs({ "left", "right", "up", "down" }) do
  if dir == "left" or dir == "right" then  -- Super + Up/Down cycle workspaces (below)
    bind(M(dir),         hl.dsp.focus({ direction = dir }),       "Focus " .. dir)
  end
''', '''-- Arrows: Super + Left/Right = workspaces, Super + Up/Down = select window (below);
-- +Shift = move, +Alt = swap, +Ctrl = resize
for _, dir in ipairs({ "left", "right", "up", "down" }) do
'''),
('''-- Super + Up/Down: step along desktop, 1, 2, 3... (user/workspaces.lua). Stops at the
-- ends instead of wrapping; repeats while held. The pointer never moves (overrides.lua).
bind(M("down"), function() ws.step(1) end,  "Next workspace",     { repeating = true })
bind(M("up"),   function() ws.step(-1) end, "Previous workspace (desktop at the far end)", { repeating = true })
''', '''-- Super + Left/Right: step along desktop, 1, 2, 3... (user/workspaces.lua). Stops at the
-- ends instead of wrapping; repeats while held. The pointer never moves (overrides.lua).
bind(M("right"), function() ws.step(1) end,  "Next workspace",     { repeating = true })
bind(M("left"),  function() ws.step(-1) end, "Previous workspace (desktop at the far end)", { repeating = true })
-- Super + Up/Down: select the previous/next window on this workspace (any layout).
bind(M("up"),   hl.dsp.window.cycle_next({ next = false }), "Select previous window", { repeating = true })
bind(M("down"), hl.dsp.window.cycle_next({ next = true }),  "Select next window",     { repeating = true })
bind(M("CTRL + SHIFT + left"),  function() ws.carry(-1) end, "Carry window to previous workspace")
bind(M("CTRL + SHIFT + right"), function() ws.carry(1) end,  "Carry window to next workspace (past the last: a new one)")
'''),
]
if mode == "check":
    # Only when both arrow blocks are still exactly as shipped.
    b, w = open(binds).read(), open(wsf).read()
    ok = all(old in b for old, _ in BINDS) and ("function M.carry" in w or "-- Desktop, or back to the workspace you were on." in w)
    sys.exit(0 if ok else 1)
edit(binds, BINDS)

carry = '''-- Carry the focused window `delta` steps along the row, and follow it. Past the last
-- workspace it gets a new one; it never goes onto the desktop, which stays clear.
function M.carry(delta)
  if M.is_desktop(hl.get_active_workspace()) then return end
  local t = M.target(delta)
  if t == M.SELECTOR then return end
  if t == nil and delta > 0 then t = M.new_id() end
  if t then hl.dispatch(hl.dsp.window.move({ workspace = t })) end
end

'''
s = open(wsf).read()
if "function M.carry" not in s:
    s = s.replace("-- Desktop, or back to the workspace you were on.", carry + "-- Desktop, or back to the workspace you were on.", 1)
s = s.replace("you can see the wallpaper and desktop widgets. Super + Up/Down, Super + scroll, the",
              "you can see the wallpaper and desktop widgets. Super + Left/Right, Super + scroll, the")
open(wsf, "w").write(s)

edit(look, [("so holding Super + Up/Down stays fluid.", "so holding Super + Left/Right stays fluid.")])
PY
}
arrows check "$binds" "$wsf" "$look" || exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$binds" "$wsf" "$backup/"
[[ -f $look && ! -L $look ]] && cp -a "$look" "$backup/"

arrows apply "$binds" "$wsf" "$look"
info "binds.lua: Super + Left/Right walk the workspaces, Super + Up/Down select windows (old copies in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/binds.lua" "$binds"
    cp -a "$backup/workspaces.lua" "$wsf"
    [[ -f $backup/look.lua ]] && cp -a "$backup/look.lua" "$look"
    hypr_ok --reload || true
    warn "Hyprland rejected the new arrow keys; put the old files back"
    exit 1
  fi
fi
