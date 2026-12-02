-- Window and layer rules. Give every rule a unique `name`.
hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "dms-float", match = { class = "^(archelon\\.shell|org\\.quickshell)$" }, float = true })
hl.window_rule({ name = "pavucontrol-float", match = { class = "^(org\\.pulseaudio\\.pavucontrol)$" }, float = true })
hl.window_rule({
  name = "fix-xwayland-drags",
  match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
  no_focus = true,
})

-- Agent surface (Super + C): a full-height area for AI agents over a dimmed desktop.
-- Each agent is a tiled window on special:agent, so several sit side by side
-- (Super + Shift + + adds one). Agents belong to spaces (the sidebar on the left, see
-- archelon-agent): the current space's agents are on special:agent, the others wait
-- on special:agents-<name>, which is never shown.
hl.workspace_rule({
  workspace = "special:agent",
  animation = "slidevert",
  -- left: room for the spaces sidebar; bottom: for the shortcut hints (Archelon Shell).
  gaps_out = { top = 8, right = 24, bottom = 62, left = 208 },
  -- No window border round the agents (DMS gives every window one, in the accent colour).
  border_size = 0,
})
-- Parked spaces (never shown) lay their agents out exactly like the surface, so a space
-- switch brings them in at the size they already are: no resize, no terminal redraw.
hl.workspace_rule({
  workspace = "n[s:special:agents-]",
  gaps_out = { top = 8, right = 24, bottom = 62, left = 208 },
  border_size = 0,
})
hl.window_rule({
  name = "agent-console",
  match = { class = "^archelon\\.agent$" },
  workspace = "special:agent",
})

-- The agent surface (Super + C) steps aside for your apps.
--  * New windows open on the focused workspace, so an app launched while a surface is
--    showing would land on it. It goes to the normal workspace instead (a new one at
--    the end when that's Home), the surface slides away and the app has focus.
--  * Focusing an app that is already running (single-instance apps just raise their
--    existing window) slides the surface away too, so that window is in view.
--  * Going Home (Super + D, the Home button, the Super ring) slides them away
--    (user/workspaces.lua, toggle_desktop).
-- What belongs on it stays: agents, and shell dialogs (e.g. a password prompt an
-- agent triggered).
local SURFACES = { ["special:agent"] = "agent" }

local function belongs(w, surface)
  local class = (w.class ~= "" and w.class) or w.initial_class or ""
  if class == "archelon.shell" or class == "org.quickshell" then return true end
  return class == "archelon.agent"
end

local last_agent = nil   -- address of the agent that last had focus

hl.on("window.open", function(w)
  if not w or not w.workspace then return end
  local surface = w.workspace.name
  if not SURFACES[surface] or belongs(w, surface) then return end
  local mon = w.monitor
  local target = mon and require("user.workspaces").home_for_windows(mon.active_workspace)
  if not target then return end
  hl.dispatch(hl.dsp.window.move({ workspace = target, window = "address:" .. w.address, follow = false }))
  hl.dispatch(hl.dsp.workspace.toggle_special(SURFACES[surface]))
  hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
end)

hl.on("window.active", function(w)
  if not w or not w.workspace then return end
  local class = (w.class ~= "" and w.class) or w.initial_class or ""
  if class == "archelon.agent" then last_agent = w.address return end
  if w.workspace.special then return end
  if class == "archelon.shell" or class == "org.quickshell" then return end
  local sp = w.monitor and w.monitor.active_special_workspace
  if sp and SURFACES[sp.name] then
    hl.dispatch(hl.dsp.workspace.toggle_special(SURFACES[sp.name]))
  end
end)

hl.on("window.destroy", function(w)
  if w and w.address == last_agent then last_agent = nil end
end)

-- Clicking an agent's desktop notification asks Hyprland to activate that terminal, which
-- (focus_on_activate is off) marks it urgent. Bring it forward: its space, the surface,
-- focused. Agent terminals don't ask for attention on a bell (archelon-agent launch), so
-- only a click does this, never an agent that merely rings.
hl.on("window.urgent", function(w)
  if not w or w.class ~= "archelon.agent" then return end
  hl.dispatch(hl.dsp.exec_cmd("archelon-agent focus " .. w.address))
end)

-- While the agent surface is showing it is the only thing in focus, so no window has a
-- border: the desktop windows behind it lose theirs too (the colours go transparent
-- rather than the border size changing, so nothing behind re-lays out). Closing the
-- surface brings the theme's colours back and gives focus back to the window that had
-- it before the surface opened, without moving the pointer.
do
  local CLEAR = "rgba(00000000)"
  local last_desktop = nil    -- last focused normal (non-special) window
  local return_to = nil       -- what had focus when the surface opened
  local was_open = false

  local function surface_open()
    for _, m in ipairs(hl.get_monitors() or {}) do
      local sp = m.active_special_workspace
      if sp and sp.name == "special:agent" then return true end
    end
    return false
  end

  -- Theme colours as DMS last wrote them (they follow the wallpaper, so read them fresh).
  local function theme_colours()
    local c = { active = "rgb(ffb3b6)", inactive = "rgb(9f8c8c)", locked = "rgb(ffb4ab)" }
    local f = io.open(os.getenv("HOME") .. "/.config/hypr/dms/colors.lua")
    if f then
      local s = f:read("*a")
      f:close()
      c.active = s:match('active_border%s*=%s*"([^"]+)"') or c.active
      c.inactive = s:match('inactive_border%s*=%s*"([^"]+)"') or c.inactive
      c.locked = s:match('border_locked_active%s*=%s*"([^"]+)"') or c.locked
    end
    return c
  end

  local function set_borders(hidden)
    local c = theme_colours()
    local a, i, l = c.active, c.inactive, c.locked
    if hidden then a, i, l = CLEAR, CLEAR, CLEAR end
    hl.config({
      general = { col = { active_border = a, inactive_border = i } },
      group = { col = { border_active = a, border_inactive = i,
                        border_locked_active = l, border_locked_inactive = i } },
    })
  end

  local function refocus()
    local addr = return_to
    return_to = nil
    if not addr then return end
    for _, w in ipairs(hl.get_windows() or {}) do
      -- Only if it is still on a workspace in view, so this never switches workspace.
      if w.address == addr and w.workspace and not w.workspace.special
         and w.monitor and w.monitor.active_workspace
         and w.monitor.active_workspace.name == w.workspace.name then
        local pos = hl.get_cursor_pos()
        hl.dispatch(hl.dsp.focus({ window = "address:" .. addr }))
        if pos then hl.dispatch(hl.dsp.cursor.move({ x = pos.x, y = pos.y })) end
        return
      end
    end
  end

  local function sync()
    local open = surface_open()
    if open == was_open then return end
    was_open = open
    set_borders(open)
    if open then return_to = last_desktop else refocus() end
  end

  hl.on("window.active", function(w)
    if w and w.workspace and not w.workspace.special then last_desktop = w.address end
  end)
  hl.on("window.destroy", function(w)
    if w and w.address == last_desktop then last_desktop = nil end
    if w and w.address == return_to then return_to = nil end
  end)
  hl.on("workspace.special_active", sync)
  hl.on("workspace.active", sync)
  -- A reload (e.g. DMS writing new theme colours) resets the colours: re-apply.
  hl.on("config.reloaded", function()
    was_open = surface_open()
    if was_open then set_borders(true) end
  end)
end
