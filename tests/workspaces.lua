-- The workspace row in config/hypr/user/workspaces.lua, run against a stand-in for
-- Hyprland's hl API: Super + N goes to the N-th workspace that exists, never a gap.
-- Run: lua tests/workspaces.lua (from the repo root)
package.path = "config/hypr/?.lua;" .. package.path
-- state.open: numbered workspaces that exist, as {id, monitor}; state.ws: the current
-- one (an id, or "desktop"); state.mon: the active monitor.
local state
local dispatched, handlers, slide = {}, {}, nil

local function dsp(name) return function(arg) return { name = name, arg = arg } end end
hl = {
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  on = function(event, fn) handlers[event] = fn end,
  animation = function(a) if a.leaf == "workspaces" then slide = a.enabled == false and "off" or a.style end end,
  get_active_monitor = function() return { name = state.mon } end,
  get_active_workspace = function()
    if state.ws == "desktop" then return { name = "desktop" } end
    return { id = state.ws, name = tostring(state.ws) }
  end,
  get_workspaces = function()
    local list = { { name = "desktop", id = -1337, monitor = { name = state.mon } },
                   { name = "special:magic", id = -98, special = true } }
    for _, w in ipairs(state.open) do
      list[#list + 1] = { id = w[1], name = tostring(w[1]), monitor = { name = w[2] or "eDP-1" } }
    end
    return list
  end,
  get_windows = function() return state.windows or {} end,
  dsp = { focus = dsp("focus"), window = { move = dsp("move") } },
}

local ws = dofile("config/hypr/user/workspaces.lua")

local fails, count = 0, 0
local function expect(label, got, want)
  count = count + 1
  if got == want then
    print("  ok    " .. label)
  else
    fails = fails + 1
    print(("  FAIL  %s\n        got:  %s\n        want: %s"):format(label, tostring(got), tostring(want)))
  end
end
local function setup(open, current, mon)
  state = { open = open, ws = current, mon = mon or "eDP-1" }
  dispatched = {}
end
local function last()
  local d = dispatched[#dispatched]
  if not d then return "nothing" end
  return d.name .. " " .. tostring(d.arg.workspace)
end

print("== Super + N: the N-th workspace in the row")
setup({ { 1 }, { 4 }, { 7 } }, "desktop")
ws.go(1); expect("from Home, Super+1 goes to the first workspace", last(), "focus 1")
ws.go(2); expect("Super+2 goes to the second one, though Hyprland calls it 4", last(), "focus 4")
ws.go(3); expect("Super+3 goes to the third (7)", last(), "focus 7")
ws.go(4); expect("Super+4, past the last: a new workspace at the end, not a gap", last(), "focus 8")
ws.go(9); expect("Super+9 the same", last(), "focus 8")

setup({ { 3 } }, "desktop")
ws.go(1); expect("only workspace 3 exists: Super+1 goes there", last(), "focus 3")

setup({}, "desktop")
ws.go(1); expect("no workspaces at all: Super+1 starts workspace 1", last(), "focus 1")

setup({ { 1 }, { 2 } }, 2)
ws.send(1); expect("Super+Shift+1 moves the window to the first workspace", last(), "move 1")
ws.send(5); expect("Super+Shift+5 past the end: to a new workspace at the end", last(), "move 3")

print("== more than one monitor")
setup({ { 1, "eDP-1" }, { 2, "HDMI-A-1" }, { 5, "eDP-1" } }, 1, "eDP-1")
ws.go(2); expect("Super+2 counts this monitor's workspaces only", last(), "focus 5")
ws.go(3); expect("a new one gets a number no monitor uses yet", last(), "focus 6")

print("== going straight there: no slide")
setup({ { 1 }, { 2 } }, 1); slide = nil
ws.go(2); expect("Super+2 from 1: the slide is off for this one", slide, "off")
expect("  and it goes there", last(), "focus 2")
setup({ { 1 }, { 2 } }, 2); slide = nil
ws.go(2); expect("Super+2 on 2 already: the slide is left alone", slide, nil)
setup({ { 1 }, { 2 } }, 1); slide = nil
handlers["workspace.active"](); expect("the next switch brings the slide back", slide, "slidefade 18%")
setup({ { 1 } }, 1); slide = nil
ws.toggle_desktop(); expect("Home: no slide either", slide, "off")

print("== Super + Left/Right")
setup({ { 2 }, { 6 } }, "desktop")
ws.step(1); expect("Right from Home: the first workspace", last(), "focus 2")
setup({ { 2 }, { 6 } }, 2)
ws.step(1); expect("Right: the next one, skipping the gap", last(), "focus 6")
ws.step(-1); expect("Left from the first: Home", last(), "focus name:desktop")
setup({ { 2 }, { 6 } }, 6)
dispatched = {}; ws.step(1); expect("Right at the last: stays (no wrapping)", last(), "nothing")
setup({}, "desktop")
ws.step(1); expect("Right from Home with no workspaces: a new one", last(), "focus 1")

print("== Super + Ctrl + Shift + Left/Right: carry the window along")
setup({ { 2 }, { 6 } }, 2)
ws.carry(1); expect("Right: to the next workspace, skipping the gap", last(), "move 6")
setup({ { 2 }, { 6 } }, 6)
ws.carry(1); expect("Right past the last: a new workspace at the end", last(), "move 7")
setup({ { 2 }, { 6 } }, 6)
ws.carry(-1); expect("Left: to the one before", last(), "move 2")
setup({ { 2 }, { 6 } }, 2)
ws.carry(-1); expect("Left from the first: stays (never onto Home)", last(), "nothing")
setup({ { 2 } }, "desktop")
ws.carry(1); expect("on Home: nothing to carry", last(), "nothing")

print("== Home stays clear")
setup({ { 1 }, { 3 } }, "desktop")
handlers["window.open"]({ address = "0xabc", workspace = { name = "desktop" } })
expect("an app opened on Home moves to a new workspace at the end", last(), "move 4")
dispatched = {}
handlers["window.open"]({ address = "0xdef", workspace = { id = 1, name = "1" } })
expect("an app opened on an empty workspace stays there", last(), "nothing")

print("== each app on a workspace of its own")
local term = { address = "0x1", class = "com.mitchellh.ghostty", pid = 10, workspace = { id = 1, name = "1" } }
local function opened(w) state.windows[#state.windows + 1] = w; dispatched = {}; handlers["window.open"](w); return last() end
setup({ { 1 } }, 1); state.windows = { term }
expect("a new app beside another app's window: a new workspace at the end", opened({ address = "0x2", class = "firefox", pid = 20, workspace = { id = 1, name = "1" } }), "move 2")
setup({ { 1 } }, 1); state.windows = { term }
expect("a second window of an app already open: stays beside it", opened({ address = "0x3", class = "com.mitchellh.ghostty", pid = 11, workspace = { id = 1, name = "1" } }), "nothing")
setup({ { 1 } }, 1); state.windows = { term }
expect("a window of the same process (a dialog with another class): stays", opened({ address = "0x4", class = "portal", pid = 10, workspace = { id = 1, name = "1" } }), "nothing")
setup({ { 1 } }, 1); state.windows = { term }
expect("anything that floats: stays", opened({ address = "0x5", class = "pavucontrol", pid = 30, floating = true, workspace = { id = 1, name = "1" } }), "nothing")
setup({ { 1 } }, 1); state.windows = { { address = "0x6", class = "mpv", pid = 40, floating = true, workspace = { id = 1, name = "1" } } }
expect("beside only floating windows: stays", opened({ address = "0x7", class = "firefox", pid = 20, workspace = { id = 1, name = "1" } }), "nothing")
setup({ { 1 } }, 1); state.windows = { term }; ws.OWN_WORKSPACE = false
expect("turned off: a new app stays where you are", opened({ address = "0x8", class = "firefox", pid = 20, workspace = { id = 1, name = "1" } }), "nothing")
ws.OWN_WORKSPACE = true
setup({ { 1 } }, "desktop"); state.windows = { term }
expect("from Home, even an app already open elsewhere gets a new workspace", opened({ address = "0x9", class = "com.mitchellh.ghostty", pid = 12, workspace = { name = "desktop" } }), "move 2")
setup({ { 1 } }, "desktop"); state.windows = {}
expect("the shell's own windows stay over Home", opened({ address = "0xa", class = "org.quickshell", pid = 50, workspace = { name = "desktop" } }), "nothing")

print("== logging in")
setup({}, 1); handlers["hyprland.start"]()
expect("you start on Home", last(), "focus name:desktop")

print("== the slide leaving Home")
setup({ { 1 }, { 3 } }, "desktop")
handlers["workspace.active"]()
expect("on Home: the next workspace comes in from the right", slide, "slidefade right 18%")
state.ws = 1
handlers["workspace.active"]()
expect("on a workspace: Hyprland picks the side by number again", slide, "slidefade 18%")
state.ws = "desktop"
handlers["monitor.focused"]()
expect("focus moves to a monitor showing Home: from the right", slide, "slidefade right 18%")

print()
if fails > 0 then
  print(("%d of %d failed"):format(fails, count))
  os.exit(1)
end
print(("all %d passed"):format(count))
