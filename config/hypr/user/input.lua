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

-- Touchpad: 3-finger swipe up opens the workspace overview (same as Super+Tab:
-- see every workspace, drag windows between them, find a window); swipe down closes it.
hl.gesture({ fingers = 3, direction = "up", action = function()
  hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr openOverview"))
end })
hl.gesture({ fingers = 3, direction = "down", action = function()
  hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr closeOverview"))
end })
