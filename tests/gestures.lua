-- The 3-finger swipe in config/hypr/user/input.lua, run against a stand-in for
-- Hyprland's hl API. Run: lua tests/gestures.lua (from the repo root)
local state = { special = nil, grouped = false, ws = 2, open = { 1, 2, 3 } }
-- Mission Control's swipe is written to a file under XDG_RUNTIME_DIR: a scratch one here,
-- never the session's (the running shell watches that).
local tmp = os.tmpname(); os.remove(tmp); os.execute("mkdir -p " .. tmp)
local real_getenv = os.getenv
os.getenv = function(k) if k == "XDG_RUNTIME_DIR" then return tmp end return real_getenv(k) end
local function said()
  local f = io.open(tmp .. "/archelon-mission-gesture"); if not f then return nil end
  local t = f:read("*a"):gsub("%s+$", ""); f:close(); return t
end
package.path = "config/hypr/?.lua;" .. package.path
local dispatched, gestures, handlers = {}, {}, {}

local function dsp(name) return function(arg) return { name = name, arg = arg } end end
hl = {
  config = function() end,
  -- Like Hyprland: one gesture per fingers + direction; "unset" takes it away again and
  -- needs the same scale; a second one on the same direction is refused.
  gesture = function(spec)
    for i, g in ipairs(gestures) do
      if g.fingers == spec.fingers and g.direction == spec.direction then
        if spec.action ~= "unset" then error("overshadowed") end
        if g.scale ~= spec.scale then error("no such gesture") end
        table.remove(gestures, i)
        return
      end
    end
    if spec.action == "unset" then error("no such gesture") end
    gestures[#gestures + 1] = spec
  end,
  on = function(event, fn) handlers[event] = fn end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  get_active_monitor = function()
    return { name = "eDP-1", active_special_workspace = state.special and { name = state.special } or nil }
  end,
  get_active_window = function() return { group = state.grouped and {} or nil } end,
  -- Workspaces: state.ws is the current one (a number, or "desktop"); state.open the
  -- numbered ones that exist.
  get_active_workspace = function()
    if state.ws == "desktop" then return { name = "desktop" } end
    return { id = state.ws, name = tostring(state.ws) }
  end,
  get_workspaces = function()
    local list = { { name = "desktop", monitor = { name = state.desktop_on or "eDP-1" } } }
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

local up, down
for _, g in ipairs(gestures) do
  if g.fingers == 3 and g.direction == "up" then up = g end
  if g.fingers == 3 and g.direction == "down" then down = g end
end
assert(up and down, "no 3-finger up/down gestures")
assert(handlers["workspace.active"] and handlers["workspace.removed"], "the swipe doesn't follow the row")

-- The 3-finger gesture for fingers moving `direction` once the row is as state says.
local function side(direction)
  handlers["workspace.active"]()
  for _, g in ipairs(gestures) do
    if g.fingers == 3 and g.direction == direction then return g end
  end
end
-- What it is: Hyprland's finger-following swipe and which way it goes, a plain swipe, or nothing.
local function kind(direction)
  local g = side(direction)
  if not g then return "nothing" end
  if g.action == "workspace" then return "follows the fingers, " .. (g.scale > 0 and "next" or "previous") end
  return type(g.action) == "table" and "plain swipe" or tostring(g.action)
end
-- Play one plain swipe: deltas spread over a start and a few updates.
local function play(total, cancelled)
  local swipe = side(total < 0 and "left" or "right")
  dispatched = {}
  swipe.action.start({ phase = "start", delta = { x = total / 4, y = 0 } })
  for _ = 1, 3 do swipe.action.update({ phase = "update", delta = { x = total / 4, y = 0 } }) end
  swipe.action.finish({ phase = "end", cancelled = cancelled or false })
  local d = dispatched[1]
  if not d then return "nothing" end
  if d.name == "focus" then return "workspace " .. d.arg.workspace end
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
expect("on 2, fingers left", kind("left"), "follows the fingers, next")
expect("on 2, fingers right", kind("right"), "follows the fingers, previous")
state.ws = 1
expect("on 1, fingers right: the desktop comes with them", kind("right"), "follows the fingers, previous")
state.ws = "desktop"
expect("desktop, fingers right: nothing (no wrap)", kind("right"), "nothing")
expect("desktop, fingers left: the first workspace", kind("left"), "follows the fingers, next")
state.ws = 3
expect("on the last, fingers left: nothing (no wrap)", kind("left"), "nothing")
expect("on the last, fingers right", kind("right"), "follows the fingers, previous")
state.special = "special:magic"
state.ws = 2
expect("scratchpad open: workspace as usual", kind("left"), "follows the fingers, next")
state.special = nil

print("== where there is nothing to drag in yet: a plain swipe")
state.open = {}
state.ws = "desktop"
expect("desktop, no workspaces yet", kind("left"), "plain swipe")
expect("fingers left: workspace 1", play(-200), "workspace 1")
expect("tiny swipe: nothing", play(-40), "nothing")
expect("cancelled: nothing", play(-200, true), "nothing")
state.open = { 1, 2, 3 }
state.ws = 1
state.desktop_on = "HDMI-A-1"
expect("on 1, the desktop on another monitor", kind("right"), "plain swipe")
expect("fingers right: the desktop", play(200), "workspace name:desktop")
state.desktop_on = nil
state.ws = 2
expect("back on 2: both ways follow the fingers again", kind("left") .. "; " .. kind("right"),
       "follows the fingers, next; follows the fingers, previous")

print("== 3 fingers up/down: Mission Control, under the fingers")
expect("before any swipe the file is there, saying nothing", said(), "idle")
local function swipe(g, ys, cancelled)
  local log = {}
  g.action.start({})
  log[#log + 1] = said()
  for _, y in ipairs(ys) do g.action.update({ delta = { x = 0, y = y } }); log[#log + 1] = said() end
  g.action.finish({ cancelled = cancelled })
  log[#log + 1] = said()
  return table.concat(log, " | ")
end
expect("up a little, then more: opens, following, and stays open", swipe(up, { -65, -65 }),
       "open 0.0000 | open 0.2500 | open 0.5000 | done open 1")
expect("up only a little: back closed", swipe(up, { -30 }), "open 0.0000 | open 0.1154 | done open 0")
expect("up past the end: no further than open", swipe(up, { -400 }), "open 0.0000 | open 1.0000 | done open 1")
expect("down far enough: closes, following", swipe(down, { 130 }), "close 1.0000 | close 0.5000 | done close 1")
expect("down only a little: stays open", swipe(down, { 20 }), "close 1.0000 | close 0.9231 | done close 0")
expect("a cancelled swipe up: closed", swipe(up, { -200 }, true), "open 0.0000 | open 0.7692 | done open 0")
-- A flick: short, but fast at the end.
up.action.start({ delta = { x = 0, y = 0 }, time_ms = 1000 })
up.action.update({ delta = { x = 0, y = -10 }, time_ms = 1010 })
up.action.update({ delta = { x = 0, y = -20 }, time_ms = 1020 })
up.action.finish({})
expect("a short flick up: opens", said(), "done open 1")
up.action.start({ delta = { x = 0, y = 0 }, time_ms = 1000 })
up.action.update({ delta = { x = 0, y = -10 }, time_ms = 1100 })
up.action.update({ delta = { x = 0, y = -10 }, time_ms = 1200 })
up.action.finish({})
expect("short and slow: falls back", said(), "done open 0")
os.execute("rm -rf " .. tmp)

print()
if fails > 0 then print(fails .. " of " .. count .. " failed"); os.exit(1) end
print("all " .. count .. " passed")
