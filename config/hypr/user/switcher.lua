-- Alt + Tab: switch windows, the most recent first.
--
--   Alt + Tab, let go        back to the window you were in before; nothing flashes up
--   keep Alt held            the shell shows your windows (ArchelonSwitcher.qml)
--   Tab / Shift + Tab        the next / the one before
--   let go of Alt            go to the one picked (from any workspace; a minimised one
--                            comes back from the Dock)
--   Esc                      stay where you are
--   click one                go to it
--
-- The list and the choice live here; the shell only draws them. It watches
-- $XDG_RUNTIME_DIR/archelon-switcher, which holds "hide", or "show <n>" and then the
-- windows' addresses one per line (<n>: the picked one, from 1). A click calls pick(n).
local M = {}

M.STATE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/archelon-switcher"
M.SHOW_AFTER_MS = 120   -- held longer than this: the list shows
M.MINIMIZED = "special:minimized"
-- Kernel keycodes as Hyprland reports them, and the xkb ones (+8), just in case.
M.ALT = { [56] = true, [100] = true, [64] = true, [108] = true }
M.ESC = { [1] = true, [9] = true }

local list, index, shown, timer = nil, 0, false, nil

local function write(s)
  local f = io.open(M.STATE, "w")
  if not f then return end
  f:write(s)
  f:close()
end

local function class_of(w)
  return (w.class ~= nil and w.class ~= "" and w.class) or w.initial_class or ""
end

local function is_shell(class)
  return class == "org.quickshell" or class:match("^archelon") ~= nil
end

-- Every window you could want: on a workspace, or minimised to the Dock; not the
-- shell's own, not the scratchpad's. The most recently focused first.
function M.windows()
  local out = {}
  for _, w in ipairs(hl.get_windows() or {}) do
    local ws = w.workspace
    if w.mapped ~= false and ws and (not ws.special or ws.name == M.MINIMIZED) and not is_shell(class_of(w)) then
      out[#out + 1] = w
    end
  end
  local function rank(w)
    local h = tonumber(w.focus_history_id)
    return (h and h >= 0) and h or math.huge
  end
  table.sort(out, function(a, b)
    local ra, rb = rank(a), rank(b)
    if ra ~= rb then return ra < rb end
    return a.address < b.address
  end)
  return out
end

local function publish()
  if not (list and shown) then return end
  write("show " .. index .. "\n" .. table.concat(list, "\n") .. "\n")
end

local function stop()
  if timer then pcall(timer.set_enabled, timer, false) end
  timer = nil
  if shown then write("hide\n") end
  list, index, shown = nil, 0, false
end
M.cancel = stop

function M.active() return list ~= nil end

-- Tab (+1) or Shift + Tab (-1).
function M.step(delta)
  if not list then
    local ws = M.windows()
    if #ws == 0 then return end
    list = {}
    for i, w in ipairs(ws) do list[i] = w.address end
    -- The window you are in counts as the first: one step goes to the one before it.
    -- On an empty workspace there is none, and one step goes to the most recent.
    local a = hl.get_active_window()
    index = (a and a.address == list[1]) and 1 or 0
    if index == 0 and delta < 0 then index = #list + 1 end
    shown = false
    timer = hl.timer(function()
      timer = nil
      if list then
        shown = true
        publish()
      end
    end, { timeout = M.SHOW_AFTER_MS, type = "oneshot" })
  end
  index = ((index - 1 + delta) % #list) + 1
  publish()
end

-- Go to a window: its workspace comes in front; a minimised one comes back first.
function M.go(address)
  local w = hl.get_window("address:" .. address)
  if not w then return end
  if w.workspace and w.workspace.name == M.MINIMIZED then
    local ok, classic = pcall(require, "user.classic")
    if ok and classic.restore then
      classic.restore(address)
      return
    end
  end
  hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
  if w.floating then hl.dispatch(hl.dsp.window.bring_to_top()) end
end

function M.commit()
  local address = list and list[index]
  stop()
  if address then M.go(address) end
end

-- From the shell: a click on the n-th.
function M.pick(n)
  n = tonumber(n)
  if not (list and n and list[n]) then return end
  index = n
  M.commit()
end

-- Hyprland passes (keycode, time in ms, state: 0 up, 1 down, 2 repeat).
function M.key(code, state)
  if not list then return end
  if M.ALT[code] and state == 0 then
    M.commit()
  elseif M.ESC[code] and state == 1 then
    stop()
  end
end

if hl.on then
  hl.on("input.keyboard.key", function(code, time, state)
    if state == nil and (time == 0 or time == 1 or time == 2) then state = time end
    local ok = pcall(M.key, code, state)
    if not ok then pcall(stop) end
  end)
end
-- A reload mid-switch: nothing left showing.
write("hide\n")

return M
