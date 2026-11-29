-- The 3-finger swipe in config/hypr/user/input.lua, run against a stand-in for
-- Hyprland's hl API. Run: lua tests/gestures.lua (from the repo root)
local state = { special = nil, grouped = false, ws = 2, open = { 1, 2, 3 } }
package.path = "config/hypr/?.lua;" .. package.path
local dispatched, gestures = {}, {}

local function dsp(name) return function(arg) return { name = name, arg = arg } end end
hl = {
  config = function() end,
  gesture = function(spec) gestures[#gestures + 1] = spec end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  get_active_monitor = function()
    return { active_special_workspace = state.special and { name = state.special } or nil }
  end,
  get_active_window = function() return { group = state.grouped and {} or nil } end,
  -- Workspaces: state.ws is the current one (a number, or "desktop"); state.open the
  -- numbered ones that exist.
  get_active_workspace = function()
    if state.ws == "desktop" then return { name = "desktop" } end
    return { id = state.ws, name = tostring(state.ws) }
  end,
  get_workspaces = function()
    local list = { { name = "desktop" } }
    for _, id in ipairs(state.open) do list[#list + 1] = { id = id, name = tostring(id) } end
    return list
  end,
  dsp = {
    exec_cmd = dsp("exec_cmd"),
    focus = dsp("focus"),
    group = { next = dsp("group.next"), prev = dsp("group.prev") },
    window = { cycle_next = dsp("cycle_next") },
  },
}

dofile("config/hypr/user/input.lua")

local swipe, up, down
for _, g in ipairs(gestures) do
  if g.fingers == 3 and g.direction == "horizontal" then swipe = g end
  if g.fingers == 3 and g.direction == "up" then up = g end
  if g.fingers == 3 and g.direction == "down" then down = g end
end
assert(up and down, "no 3-finger up/down gestures")
assert(swipe and type(swipe.action) == "table", "no 3-finger horizontal gesture with start/update/finish")

-- Play one swipe: deltas spread over a start and a few updates.
local function play(total, cancelled)
  dispatched = {}
  swipe.action.start({ phase = "start", delta = { x = total / 4, y = 0 } })
  for _ = 1, 3 do swipe.action.update({ phase = "update", delta = { x = total / 4, y = 0 } }) end
  swipe.action.finish({ phase = "end", cancelled = cancelled or false })
  local d = dispatched[1]
  if not d then return "nothing" end
  if d.name == "focus" then return "workspace " .. d.arg.workspace end
  if d.name == "cycle_next" then return d.arg.next and "next agent" or "previous agent" end
  return d.name
end

local fails, count = 0, 0
local function expect(label, got, want)
  count = count + 1
  if got == want then print("  ok    " .. label)
  else print("  FAIL  " .. label .. "\n        got:  " .. got .. "\n        want: " .. want); fails = fails + 1 end
end

print("== 3-finger swipe")
state.special = nil
expect("on 2, fingers left: next workspace", play(-200), "workspace 3")
expect("on 2, fingers right: previous workspace", play(200), "workspace 1")
expect("on 2, tiny swipe: nothing", play(-40), "nothing")
expect("on 2, cancelled: nothing", play(-200, true), "nothing")
state.ws = 1
expect("on 1, fingers right: the desktop", play(200), "workspace name:desktop")
state.ws = "desktop"
expect("desktop, fingers right: nothing (no wrap)", play(200), "nothing")
expect("desktop, fingers left: first workspace", play(-200), "workspace 1")
state.ws = 3
expect("on the last, fingers left: nothing (no wrap)", play(-200), "nothing")
state.open = {}
state.ws = "desktop"
expect("desktop, no workspaces yet: workspace 1", play(-200), "workspace 1")
state.open = { 1, 2, 3 }
state.ws = 2

state.special = "special:agent"
expect("agents open, fingers left: next agent", play(-200), "next agent")
expect("agents open, fingers right: previous agent", play(200), "previous agent")
state.grouped = true
expect("agents tabbed, fingers left: next tab", play(-200), "group.next")
expect("agents tabbed, fingers right: previous tab", play(200), "group.prev")
state.grouped = false

state.special = "special:magic"
expect("scratchpad open: workspace as usual", play(-200), "workspace 3")

print("== 3-finger swipe up/down")
local function vertical(g)
  dispatched = {}
  g.action()
  local d = dispatched[1]
  return d and d.name == "exec_cmd" and d.arg or "nothing"
end
state.special = nil
expect("desktop, up: overview", vertical(up), "dms ipc call hypr openOverview")
expect("desktop, down: close overview", vertical(down), "dms ipc call hypr closeOverview")
state.special = "special:agent"
expect("agents open, up: next agent space", vertical(up), "archy47-agent space next")
expect("agents open, down: previous agent space", vertical(down), "archy47-agent space prev")

print()
if fails > 0 then print(fails .. " of " .. count .. " failed"); os.exit(1) end
print("all " .. count .. " passed")
