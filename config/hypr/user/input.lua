-- Keyboard, mouse, touchpad. (DMS Settings may also write dms/input.lua, which wins.)
hl.config({
  input = {
    kb_layout = "gb",
    follow_mouse = 2,   -- click a window to work in it; scrolling goes to the one under the pointer
    sensitivity = 0,
    touchpad = { natural_scroll = true },
  },
})

-- Touchpad: 3-finger swipe left/right switches workspace, and the workspaces follow your
-- fingers: drag part of the way and let go to fall back, or flick to go across. Fingers
-- left goes to the next workspace, right to the previous one; the row ends at the desktop
-- and at the last workspace (no wrapping).
hl.config({
  gestures = {
    workspace_swipe_invert = false,                 -- each side below sets its own way
    workspace_swipe_create_new = false,
    workspace_swipe_direction_lock_threshold = 0,   -- a swipe never turns back past where it began
    workspace_swipe_cancel_ratio = 0.3,             -- let go under a third of the way: stay
  },
})

-- Hyprland's own swipe wraps around the row (the desktop is a named workspace, which it
-- puts before the numbered ones), so each direction is only handed to it while there is
-- a workspace that way. Where the next one has to be made first (the first workspace,
-- from an empty desktop), a plain swipe steps there instead.
local ws = require("user.workspaces")
local SWIPE_DISTANCE = 80        -- touchpad units the fingers must travel for a plain swipe
local sides = {
  { direction = "left", delta = 1, scale = 1 },     -- fingers left: next
  { direction = "right", delta = -1, scale = -1 },  -- fingers right: previous
}

local function stepper(side)
  local dx = 0
  return {
    start = function(e) dx = (e.delta and e.delta.x) or 0 end,
    update = function(e) dx = dx + ((e.delta and e.delta.x) or 0) end,
    finish = function(e)
      local travelled = math.abs(dx)
      dx = 0
      if e.cancelled or travelled < SWIPE_DISTANCE then return end
      ws.step(side.delta)
    end,
  }
end

local function set(side, kind)
  if side.kind == kind then return end
  if side.kind then
    pcall(hl.gesture, { fingers = 3, direction = side.direction, scale = side.scale, action = "unset" })
  end
  side.kind = kind
  if kind == "there" then
    pcall(hl.gesture, { fingers = 3, direction = side.direction, scale = side.scale, action = "workspace" })
  elseif kind == "new" then
    pcall(hl.gesture, { fingers = 3, direction = side.direction, scale = side.scale, action = stepper(side) })
  end
end

local function sync()
  for _, side in ipairs(sides) do set(side, ws.neighbour(side.delta)) end
end
if hl.on then
  for _, event in ipairs({ "workspace.active", "workspace.created", "workspace.removed",
                           "workspace.move_to_monitor", "monitor.focused" }) do
    hl.on(event, sync)
  end
end
if not pcall(sync) then  -- nothing to ask yet (Hyprland still starting): both ways, fixed on the first event
  for _, side in ipairs(sides) do set(side, "there") end
end

-- Touchpad: 3-finger swipe up opens Mission Control (as Super + Tab), following the fingers:
-- the windows lift and spread as far as you have swiped, and settle open or back when
-- you let go. 3 fingers down closes it the same way. The shell reads the swipe from a
-- small file it watches ($XDG_RUNTIME_DIR/archelon-mission-gesture). It reads after the
-- fact and a fast swipe overwrites lines it never sees, so every line stands alone:
-- "open <0..1>" / "close <0..1>" as it goes (how far open), then "done open 1|0" or
-- "done close 1|0" (whether the swipe went the way it was going).
local MISSION = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/archelon-mission-gesture"
local MISSION_DISTANCE = 260     -- touchpad units from closed to fully open
local MISSION_FLICK = 0.6        -- units per ms: let go this fast and it goes, however short
local function mission_say(s)
  local f = io.open(MISSION, "w")
  if f then f:write(s, "\n"); f:close() end
end
mission_say("idle")   -- there before the shell starts, so its watch sees every change
local function mission(opening)
  local kind = opening and "open" or "close"
  local dy, speed, last = 0, 0, nil
  local function share()
    local p = math.max(0, math.min(1, dy / MISSION_DISTANCE))
    return opening and p or 1 - p
  end
  local function moved(e)
    local d = (e.delta and e.delta.y) or 0
    d = opening and -d or d
    dy = dy + d
    if e.time_ms and last and e.time_ms > last then speed = d / (e.time_ms - last) end
    last = e.time_ms
  end
  return {
    start = function(e)
      dy, speed, last = 0, 0, nil
      moved(e)
      mission_say(string.format("%s %.4f", kind, share()))
    end,
    update = function(e)
      moved(e)
      mission_say(string.format("%s %.4f", kind, share()))
    end,
    finish = function(e)
      -- Past a quarter of the way, or flicked: the way you were going; else back.
      local went = not e.cancelled and dy > 0
                   and (dy > MISSION_DISTANCE * 0.25 or speed > MISSION_FLICK)
      mission_say("done " .. kind .. (went and " 1" or " 0"))
      dy, speed, last = 0, 0, nil
    end,
  }
end
hl.gesture({ fingers = 3, direction = "up", action = mission(true) })
hl.gesture({ fingers = 3, direction = "down", action = mission(false) })
