# shellcheck shell=bash
# Mission Control follows your fingers: the 3-finger swipe up (and down) in
# user/input.lua now tells the shell how far you have swiped, so the windows lift and
# spread as you go and settle when you let go, instead of opening all at once. Only the
# swipe Archelon shipped is replaced; one you changed is left as it is, with a note.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
input=$conf/user/input.lua
[[ -f $input && ! -L $input ]] || exit 0
grep -q 'archelon-mission-gesture' "$input" && exit 0
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$input" "$backup/"
python3 - "$input" <<'PY' || { rm -rf "${backup%/hypr/user}"; warn "user/input.lua: the 3-finger swipe up was changed by you, so Mission Control opens all at once"; exit 0; }
import sys
path = sys.argv[1]
old = '-- Touchpad: 3-finger swipe up opens the workspace overview (same as Super+Tab:\n-- see every workspace, drag windows between them, find a window); swipe down closes it.\nhl.gesture({ fingers = 3, direction = "up", action = function()\n  hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr openOverview"))\nend })\nhl.gesture({ fingers = 3, direction = "down", action = function()\n  hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr closeOverview"))\nend })\n'
new = '-- Touchpad: 3-finger swipe up opens Mission Control (as Super + Tab), following the fingers:\n-- the windows lift and spread as far as you have swiped, and settle open or back when\n-- you let go. 3 fingers down closes it the same way. The shell reads the swipe from a\n-- small file it watches ($XDG_RUNTIME_DIR/archelon-mission-gesture): "open"/"close" as it\n-- begins, "p <0..1>" as it goes, "end 1" (open) or "end 0" (closed) at the end.\nlocal MISSION = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/archelon-mission-gesture"\nlocal MISSION_DISTANCE = 260     -- touchpad units from closed to fully open\nlocal function mission_say(s)\n  local f = io.open(MISSION, "w")\n  if f then f:write(s, "\\n"); f:close() end\nend\nmission_say("idle")   -- there before the shell starts, so its watch sees every change\nlocal function mission(opening)\n  local dy = 0\n  local function share()\n    local p = math.max(0, math.min(1, dy / MISSION_DISTANCE))\n    return opening and p or 1 - p\n  end\n  return {\n    start = function() dy = 0; mission_say(opening and "open" or "close") end,\n    update = function(e)\n      local d = (e.delta and e.delta.y) or 0\n      dy = dy + (opening and -d or d)\n      mission_say(string.format("p %.4f", share()))\n    end,\n    finish = function(e)\n      -- Past a quarter of the way (or a flick): the way you were going; else back.\n      local went = not e.cancelled and dy > MISSION_DISTANCE * 0.25\n      mission_say("end " .. (((went and opening) or (not went and not opening)) and "1" or "0"))\n      dy = 0\n    end,\n  }\nend\nhl.gesture({ fingers = 3, direction = "up", action = mission(true) })\nhl.gesture({ fingers = 3, direction = "down", action = mission(false) })\n'
text = open(path).read()
if old not in text:
    sys.exit(1)
open(path, "w").write(text.replace(old, new, 1))
PY
info "input.lua: Mission Control follows your fingers (old copy in ${backup/#$HOME/\~})"
