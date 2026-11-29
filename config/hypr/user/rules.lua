-- Window and layer rules. Give every rule a unique `name`.
hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "dms-float", match = { class = "^(dev\\.duxlabs\\.shell|org\\.quickshell)$" }, float = true })
hl.window_rule({ name = "pavucontrol-float", match = { class = "^(org\\.pulseaudio\\.pavucontrol)$" }, float = true })
hl.window_rule({
  name = "fix-xwayland-drags",
  match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
  no_focus = true,
})

-- Agent surface (Super + A): a full-height area for AI agents over a dimmed desktop.
-- Each agent is a tiled window on special:agent, so several sit side by side
-- (Super + Shift + + adds one). Agents belong to spaces (the sidebar on the left, see
-- archy47-agent): the current space's agents are on special:agent, the others wait
-- on special:agents-<name>, which is never shown.
hl.workspace_rule({
  workspace = "special:agent",
  animation = "slidevert",
  -- left: room for the spaces sidebar; bottom: for the shortcut hints (shell/overlay).
  gaps_out = { top = 8, right = 24, bottom = 62, left = 208 },
})
hl.window_rule({
  name = "agent-console",
  match = { class = "^archy47\\.agent$" },
  workspace = "special:agent",
})

-- Only agents belong on the agent surface.
--  * New windows open on the focused workspace, so an app launched while the surface is
--    showing would land among the agents. It is moved to the normal workspace behind
--    the surface instead, quietly: the surface stays open and the agent keeps focus.
--  * Focusing an app that is already running (single-instance apps like Command Slate
--    just raise their existing window) hides the surface so that window is in view.
-- Shell dialogs (e.g. a password prompt an agent triggered) are left alone.
local function on_agent_surface_ok(w)
  local class = (w.class ~= "" and w.class) or w.initial_class or ""
  return class == "archy47.agent" or class == "dev.duxlabs.shell" or class == "org.quickshell"
end

local last_agent = nil   -- address of the agent that last had focus
local moved_at = {}      -- address -> time it was moved off the surface

hl.on("window.open", function(w)
  if not w or not w.workspace or w.workspace.name ~= "special:agent" or on_agent_surface_ok(w) then return end
  local mon = w.monitor
  local target = mon and mon.active_workspace and mon.active_workspace.id
  if not target then return end
  moved_at[w.address] = os.time()
  hl.dispatch(hl.dsp.window.move({ workspace = target, window = "address:" .. w.address, follow = false }))
  -- Give focus back to an agent on the surface: the last one used if it is still there
  -- (agents of other workspaces are parked on special:agents-<name>), else any.
  local back = nil
  for _, a in ipairs(hl.get_windows() or {}) do
    if a.class == "archy47.agent" and a.workspace and a.workspace.name == "special:agent" then
      if a.address == last_agent or not back then back = a.address end
    end
  end
  if back then
    last_agent = back
    hl.dispatch(hl.dsp.focus({ window = "address:" .. back }))
  end
end)

hl.on("window.active", function(w)
  if not w or not w.workspace then return end
  local class = (w.class ~= "" and w.class) or w.initial_class or ""
  if class == "archy47.agent" then last_agent = w.address return end
  if w.workspace.special or on_agent_surface_ok(w) then return end
  -- The window we just moved behind the surface: don't let it pull the surface down.
  local t = moved_at[w.address]
  if t then
    moved_at[w.address] = nil
    if os.time() - t <= 2 then
      if last_agent then hl.dispatch(hl.dsp.focus({ window = "address:" .. last_agent })) end
      return
    end
  end
  local sp = w.monitor and w.monitor.active_special_workspace
  if sp and sp.name == "special:agent" then
    hl.dispatch(hl.dsp.workspace.toggle_special("agent"))
  end
end)

hl.on("window.destroy", function(w)
  if w and w.address == last_agent then last_agent = nil end
end)
