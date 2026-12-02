-- Workspaces in a row with the desktop at the far left.
--
-- The desktop is a workspace of its own ("name:desktop") that always stays clear, so
-- you can see the wallpaper and desktop widgets. Super + Up/Down, Super + scroll, the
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

function M.step(delta)
  local t = M.target(delta)
  if t == M.SELECTOR then M.hide_surfaces() end   -- stepping Home: see Home
  if t then hl.dispatch(hl.dsp.focus({ workspace = t })) end
end


-- The agents' surface, if it's showing: slide it away. True if it did.
local SURFACES = { ["special:agent"] = "agent" }
function M.hide_surfaces()
  local mon = hl.get_active_monitor()
  local sp = mon and mon.active_special_workspace
  if sp and SURFACES[sp.name] then
    hl.dispatch(hl.dsp.workspace.toggle_special(SURFACES[sp.name]))
    return true
  end
  return false
end

-- Desktop, or back to the workspace you were on. A surface showing slides away first;
-- if you were already Home, that's all (you wanted to see Home).
function M.toggle_desktop()
  local hid = M.hide_surfaces()
  if M.is_desktop(hl.get_active_workspace()) then
    if not hid then hl.dispatch(hl.dsp.focus({ workspace = "previous" })) end
  else
    hl.dispatch(hl.dsp.focus({ workspace = M.SELECTOR }))
  end
end

-- Where a window that must not stay on the current workspace should go: the current
-- one, or a fresh workspace at the end of the row when that is the desktop.
function M.home_for_windows(ws)
  if not ws then return nil end
  if M.is_desktop(ws) then return M.new_id() end
  return ws.id
end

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

return M
