# shellcheck shell=bash
# The 3-finger swipe up opens Mission Control under your fingers again. The shell reads the
# swipe from a file after the fact, and a swipe writes faster than it reads, so it missed
# the line that said a swipe had begun and ignored all the rest: nothing moved. Now every
# line says what it is about, and a short fast flick counts. Only the swipe Archelon
# shipped is replaced; one you changed is left as it is, with a note.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
input=$conf/user/input.lua
[[ -f $input && ! -L $input ]] || exit 0
grep -q 'archelon-mission-gesture' "$input" || exit 0
grep -q 'MISSION_FLICK' "$input" && exit 0
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$input" "$backup/"
python3 - "$input" <<'PY2' || { rm -rf "${backup%/hypr/user}"; warn "user/input.lua: the 3-finger swipe up was changed by you, so it is left as it is"; exit 0; }
import sys
path = sys.argv[1]
old = '-- Touchpad: 3-finger swipe up opens Mission Control (as Super + Tab), following the fingers:\n-- the windows lift and spread as far as you have swiped, and settle open or back when\n-- you let go. 3 fingers down closes it the same way. The shell reads the swipe from a\n-- small file it watches ($XDG_RUNTIME_DIR/archelon-mission-gesture): "open"/"close" as it\n-- begins, "p <0..1>" as it goes, "end 1" (open) or "end 0" (closed) at the end.\nlocal MISSION = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/archelon-mission-gesture"\nlocal MISSION_DISTANCE = 260     -- touchpad units from closed to fully open\nlocal function mission_say(s)\n  local f = io.open(MISSION, "w")\n  if f then f:write(s, "\\n"); f:close() end\nend\nmission_say("idle")   -- there before the shell starts, so its watch sees every change\nlocal function mission(opening)\n  local dy = 0\n  local function share()\n    local p = math.max(0, math.min(1, dy / MISSION_DISTANCE))\n    return opening and p or 1 - p\n  end\n  return {\n    start = function() dy = 0; mission_say(opening and "open" or "close") end,\n    update = function(e)\n      local d = (e.delta and e.delta.y) or 0\n      dy = dy + (opening and -d or d)\n      mission_say(string.format("p %.4f", share()))\n    end,\n    finish = function(e)\n      -- Past a quarter of the way (or a flick): the way you were going; else back.\n      local went = not e.cancelled and dy > MISSION_DISTANCE * 0.25\n      mission_say("end " .. (((went and opening) or (not went and not opening)) and "1" or "0"))\n      dy = 0\n    end,\n  }\nend\n'
new = '-- Touchpad: 3-finger swipe up opens Mission Control (as Super + Tab), following the fingers:\n-- the windows lift and spread as far as you have swiped, and settle open or back when\n-- you let go. 3 fingers down closes it the same way. The shell reads the swipe from a\n-- small file it watches ($XDG_RUNTIME_DIR/archelon-mission-gesture). It reads after the\n-- fact and a fast swipe overwrites lines it never sees, so every line stands alone:\n-- "open <0..1>" / "close <0..1>" as it goes (how far open), then "done open 1|0" or\n-- "done close 1|0" (whether the swipe went the way it was going).\nlocal MISSION = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/archelon-mission-gesture"\nlocal MISSION_DISTANCE = 260     -- touchpad units from closed to fully open\nlocal MISSION_FLICK = 0.6        -- units per ms: let go this fast and it goes, however short\nlocal function mission_say(s)\n  local f = io.open(MISSION, "w")\n  if f then f:write(s, "\\n"); f:close() end\nend\nmission_say("idle")   -- there before the shell starts, so its watch sees every change\nlocal function mission(opening)\n  local kind = opening and "open" or "close"\n  local dy, speed, last = 0, 0, nil\n  local function share()\n    local p = math.max(0, math.min(1, dy / MISSION_DISTANCE))\n    return opening and p or 1 - p\n  end\n  local function moved(e)\n    local d = (e.delta and e.delta.y) or 0\n    d = opening and -d or d\n    dy = dy + d\n    if e.time_ms and last and e.time_ms > last then speed = d / (e.time_ms - last) end\n    last = e.time_ms\n  end\n  return {\n    start = function(e)\n      dy, speed, last = 0, 0, nil\n      moved(e)\n      mission_say(string.format("%s %.4f", kind, share()))\n    end,\n    update = function(e)\n      moved(e)\n      mission_say(string.format("%s %.4f", kind, share()))\n    end,\n    finish = function(e)\n      -- Past a quarter of the way, or flicked: the way you were going; else back.\n      local went = not e.cancelled and dy > 0\n                   and (dy > MISSION_DISTANCE * 0.25 or speed > MISSION_FLICK)\n      mission_say("done " .. kind .. (went and " 1" or " 0"))\n      dy, speed, last = 0, 0, nil\n    end,\n  }\nend\n'
text = open(path).read()
if old not in text:
    sys.exit(1)
open(path, "w").write(text.replace(old, new, 1))
PY2
info "input.lua: the swipe up opens Mission Control under your fingers (old copy in ${backup/#$HOME/\~})"
