-- Workspaces in a row with the desktop at the far left.
--
-- The desktop is a workspace of its own ("name:desktop") that always stays clear, so
-- you can see the wallpaper and desktop widgets. Super + Up/Down, Super + scroll, the
-- mouse side buttons and the 3-finger swipe all step along the row:
--   desktop, 1, 2, 3, ...   (only workspaces that exist; no wrapping at either end)
-- Super + D or the Home button in the bar (left of the workspaces) goes to the desktop,
-- and back again. An app opened on the desktop gets a new workspace of its own.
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

-- The workspace `delta` steps along the row from the current one, or nil at an end.
function M.target(delta)
  local mon = hl.get_active_monitor()
  local cur = hl.get_active_workspace()
  local ids = numbered(mon and mon.name)
  if M.is_desktop(cur) or not cur then
    if delta > 0 then return ids[1] or 1 end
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
  if t then hl.dispatch(hl.dsp.focus({ workspace = t })) end
end

-- Desktop, or back to the workspace you were on.
function M.toggle_desktop()
  if M.is_desktop(hl.get_active_workspace()) then
    hl.dispatch(hl.dsp.focus({ workspace = "previous" }))
  else
    hl.dispatch(hl.dsp.focus({ workspace = M.SELECTOR }))
  end
end

-- Where a window that must not stay on the current workspace should go: the current
-- one, or a fresh workspace when that is the desktop.
function M.home_for_windows(ws)
  if not ws then return nil end
  if M.is_desktop(ws) then return "empty" end
  return ws.id
end

-- Keep the desktop clear: an app opened there moves to a new workspace, and you follow.
if hl.on then
  hl.on("window.open", function(w)
    if not w or not M.is_desktop(w.workspace) then return end
    hl.dispatch(hl.dsp.window.move({ workspace = "empty", window = "address:" .. w.address }))
  end)
end

return M
