-- Keyboard, mouse, touchpad. (DMS Settings may also write dms/input.lua, which wins.)
hl.config({
  input = {
    kb_layout = "gb",
    follow_mouse = 1,   -- focus follows the pointer
    sensitivity = 0,
    touchpad = { natural_scroll = true },
  },
})

-- Touchpad: 3-finger swipe left/right. With the agent surface open (Super + C) it moves
-- between the agents, and the workspace behind stays put; otherwise it switches
-- workspace. Decided once per swipe, when the fingers start moving. Fingers left goes
-- to the next workspace or agent, right to the previous one.
local SWIPE_DISTANCE = 80        -- touchpad units the fingers must travel
local swipe = { dx = 0, agents = false }

local function agent_surface_open()
  local mon = hl.get_active_monitor()
  local sp = mon and mon.active_special_workspace
  return sp ~= nil and sp.name == "special:agent"
end

hl.gesture({
  fingers = 3,
  direction = "horizontal",
  action = {
    start = function(e)
      swipe.dx = (e.delta and e.delta.x) or 0
      swipe.agents = agent_surface_open()
    end,
    update = function(e)
      swipe.dx = swipe.dx + ((e.delta and e.delta.x) or 0)
    end,
    finish = function(e)
      local dx = swipe.dx
      swipe.dx = 0
      if e.cancelled or math.abs(dx) < SWIPE_DISTANCE then return end
      local forward = dx < 0
      if swipe.agents then
        local w = hl.get_active_window()
        if w and w.group then  -- agents tabbed together (Super + G): next/previous tab
          hl.dispatch(forward and hl.dsp.group.next() or hl.dsp.group.prev())
        else
          hl.dispatch(hl.dsp.window.cycle_next({ next = forward, tiled = true }))
        end
      else
        require("user.workspaces").step(forward and 1 or -1)  -- stops at the desktop / last one
      end
    end,
  },
})

-- Touchpad: 3-finger swipe up opens the workspace overview (same as Super+Tab:
-- see every workspace, drag windows between them, find a window); swipe down closes it.
-- With the agent surface open, up and down switch agent space instead (next and
-- previous in the surface's sidebar).
hl.gesture({ fingers = 3, direction = "up", action = function()
  if agent_surface_open() then
    hl.dispatch(hl.dsp.exec_cmd("archelon-agent space next"))
  else
    hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr openOverview"))
  end
end })
hl.gesture({ fingers = 3, direction = "down", action = function()
  if agent_surface_open() then
    hl.dispatch(hl.dsp.exec_cmd("archelon-agent space prev"))
  else
    hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr closeOverview"))
  end
end })
