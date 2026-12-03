-- Workspaces in a row with the desktop at the far left.
--
-- The desktop is a workspace of its own ("name:desktop") that always stays clear, so
-- you can see the wallpaper and desktop widgets. Super + Left/Right, Super + scroll, the
-- mouse side buttons and the 3-finger swipe all step along the row:
--   desktop, 1, 2, 3, ...   (only workspaces that exist; no wrapping at either end)
-- Super + D or the Home button in the bar (left of the workspaces) goes to the desktop,
-- and back again. You start on the desktop when you log in.
--
-- Each app gets a workspace of its own: an app opened on the desktop, or one opened
-- beside other apps' windows on a tiled workspace, moves to a new workspace at the end
-- of the row, and you follow it. A second window of an app that is already open (a
-- new terminal, a browser window) opens where you are, beside the others; so do dialogs
-- and anything that floats. Set OWN_WORKSPACE = false (user/local.lua:
-- require("user.workspaces").OWN_WORKSPACE = false) to keep new apps where you are.
--
-- The row has no gaps: Super + 1..9 go to the 1st..9th workspace that exists (the bar's
-- 1st..9th pill), whatever Hyprland numbers them, and past the last one to a new
-- workspace at the end. Empty workspaces disappear when you leave them (Hyprland), so
-- the rest close up; windows are never shuffled between workspaces to renumber them.
local M = {}

M.NAME = "desktop"
M.OWN_WORKSPACE = true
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

-- Going straight to a workspace (Super + N, a click on the bar, Home) is instant: no
-- slide. The slide comes back with the next switch (M.slide, on workspace.active), so
-- stepping along the row and the swipe still glide.
function M.jump(target)
  local cur = hl.get_active_workspace()
  local here = cur and ((target == M.SELECTOR and M.is_desktop(cur)) or (cur.id ~= nil and cur.id == target))
  if not here and hl.animation then
    hl.animation({ leaf = "workspaces", enabled = false })
  end
  hl.dispatch(hl.dsp.focus({ workspace = target }))
end

function M.go(n) M.jump(M.nth(n)) end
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
    if hl.animation then hl.animation({ leaf = "workspaces", enabled = false }) end
    hl.dispatch(hl.dsp.focus({ workspace = "previous" }))
  else
    M.jump(M.SELECTOR)
  end
end

-- The desktop is always there, so a swipe from the first workspace can drag it in.
if hl.workspace_rule then hl.workspace_rule({ workspace = M.SELECTOR, persistent = true }) end

-- Keep the desktop clear, and give each app a workspace of its own; you follow it.
local function class_of(w)
  return (w.class ~= nil and w.class ~= "" and w.class) or w.initial_class or ""
end

-- Is `w` the first window of its app? (Another window with its class or its process.)
local function first_of_app(w)
  local class = class_of(w)
  for _, o in ipairs(hl.get_windows and hl.get_windows() or {}) do
    if o.address ~= w.address and o.mapped ~= false then
      if (class ~= "" and class_of(o) == class) or (w.pid and w.pid > 0 and o.pid == w.pid) then return false end
    end
  end
  return true
end

-- Does the workspace already show another app's tiled window?
local function others_tiled(w)
  local id = w.workspace and w.workspace.id
  for _, o in ipairs(hl.get_windows and hl.get_windows() or {}) do
    if o.address ~= w.address and not o.floating and o.workspace and o.workspace.id == id
        and not (o.workspace.special) then
      return true
    end
  end
  return false
end

-- Where a new window should go instead of where it opened: a new workspace, or nil.
function M.new_home(w)
  if not w or not w.workspace or w.workspace.special then return nil end
  local class = class_of(w)
  -- The shell's own windows (Settings, its dialogs) float over Home instead.
  if class == "org.quickshell" or class == "archelon.shell" or class:match("^archelon") then return nil end
  if M.is_desktop(w.workspace) then return M.new_id() end
  if not M.OWN_WORKSPACE or w.floating then return nil end
  if (w.workspace.id or 0) < 1 or not first_of_app(w) or not others_tiled(w) then return nil end
  return M.new_id()
end

if hl.on then
  hl.on("window.open", function(w)
    local id = M.new_home(w)
    if id then hl.dispatch(hl.dsp.window.move({ workspace = id, window = "address:" .. w.address })) end
  end)
  -- Logging in: the desktop first; the first app you open gets workspace 1.
  hl.on("hyprland.start", function()
    hl.dispatch(hl.dsp.focus({ workspace = M.SELECTOR }))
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
