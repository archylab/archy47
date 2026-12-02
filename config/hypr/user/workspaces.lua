-- Workspaces in a row with the desktop at the far left.
--
-- The desktop is a workspace of its own ("name:desktop") that always stays clear, so
-- you can see the wallpaper and desktop widgets. Super + Left/Right, Super + scroll, the
-- mouse side buttons and the 3-finger swipe all step along the row:
--   desktop, 1, 2, 3, ...   (only workspaces that exist; no wrapping at either end)
-- Super + D or the Home button in the bar (left of the workspaces) goes to the desktop,
-- and back again. An app opened on the desktop gets a new workspace of its own.
--
-- The row has no gaps: Super + 1..9 go to the 1st..9th workspace that exists (the bar's
-- 1st..9th pill), whatever Hyprland numbers them, and past the last one to a new
-- workspace at the end. Empty workspaces disappear when you leave them (Hyprland), so
-- the rest close up; windows are never shuffled between workspaces to renumber them.
local M = {}

M.NAME = "desktop"
M.SELECTOR = "name:desktop"

function M.is_desktop(ws)
  return ws ~= nil and ws.name == M.NAME
end

-- Numbered workspaces on a monitor, in order.
local function numbered(monitor)
  local ids = {}
  for _, ws in ipairs(hl.get_workspaces() or {}) do
    local on_monitor = not monitor or not ws.monitor or ws.monitor.name == monitor
    if not ws.special and ws.id and ws.id > 0 and on_monitor then ids[#ids + 1] = ws.id end
  end
  table.sort(ids)
  return ids
end

-- A workspace number no workspace has yet, after every existing one (on any monitor),
-- so a new workspace always joins the end of the row.
function M.new_id()
  local top = 0
  for _, ws in ipairs(hl.get_workspaces() or {}) do
    if not ws.special and ws.id and ws.id > top then top = ws.id end
  end
  return top + 1
end

-- The n-th workspace in the row on the active monitor, or a new one at the end.
function M.nth(n)
  local mon = hl.get_active_monitor()
  local ids = numbered(mon and mon.name)
  return ids[n] or M.new_id()
end

function M.go(n) hl.dispatch(hl.dsp.focus({ workspace = M.nth(n) })) end
function M.send(n) hl.dispatch(hl.dsp.window.move({ workspace = M.nth(n) })) end

-- The workspace `delta` steps along the row from the current one, or nil at an end.
function M.target(delta)
  local mon = hl.get_active_monitor()
  local cur = hl.get_active_workspace()
  local ids = numbered(mon and mon.name)
  if M.is_desktop(cur) or not cur then
    if delta > 0 then return ids[1] or M.new_id() end
    return nil
  end
  local i
  for k, id in ipairs(ids) do
    if id == cur.id then i = k end
  end
  if not i then return nil end
  local j = i + delta
  if j < 1 then return M.SELECTOR end
  return ids[j]
end

-- What lies `delta` steps along the row: "there" (a workspace on this monitor, which a
-- swipe can drag in), "new" (stepping there makes or fetches it), or nil at an end.
function M.neighbour(delta)
  local t = M.target(delta)
  if t == nil then return nil end
  local mon = hl.get_active_monitor()
  for _, ws in ipairs(hl.get_workspaces() or {}) do
    local here = not mon or not ws.monitor or ws.monitor.name == mon.name
    if here and not ws.special then
      if t == M.SELECTOR then
        if M.is_desktop(ws) then return "there" end
      elseif ws.id == t then
        return "there"
      end
    end
  end
  return "new"
end

function M.step(delta)
  local t = M.target(delta)
  if t then hl.dispatch(hl.dsp.focus({ workspace = t })) end
end

-- Carry the focused window `delta` steps along the row, and follow it. Past the last
-- workspace it gets a new one; it never goes onto the desktop, which stays clear.
function M.carry(delta)
  if M.is_desktop(hl.get_active_workspace()) then return end
  local t = M.target(delta)
  if t == M.SELECTOR then return end
  if t == nil and delta > 0 then t = M.new_id() end
  if t then hl.dispatch(hl.dsp.window.move({ workspace = t })) end
end

-- Desktop, or back to the workspace you were on.
function M.toggle_desktop()
  if M.is_desktop(hl.get_active_workspace()) then
    hl.dispatch(hl.dsp.focus({ workspace = "previous" }))
  else
    hl.dispatch(hl.dsp.focus({ workspace = M.SELECTOR }))
  end
end

-- The desktop is always there, so a swipe from the first workspace can drag it in.
if hl.workspace_rule then hl.workspace_rule({ workspace = M.SELECTOR, persistent = true }) end

-- Keep the desktop clear: an app opened there moves to a new workspace, and you follow.
if hl.on then
  hl.on("window.open", function(w)
    if not w or not M.is_desktop(w.workspace) then return end
    -- The shell's own windows (Settings, its dialogs) float over Home instead.
    local class = (w.class ~= "" and w.class) or w.initial_class or ""
    if class == "org.quickshell" or class == "archelon.shell" then return end
    hl.dispatch(hl.dsp.window.move({ workspace = M.new_id(), window = "address:" .. w.address }))
  end)
end

-- Leaving the desktop slides the way the row runs: the workspace comes in from the right.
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

return M
