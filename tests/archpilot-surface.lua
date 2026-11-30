-- Super + P in config/hypr/user/archpilot.lua, run against a stand-in for Hyprland's hl
-- API: archpilot slides in and out on its own special workspace, like the agent surface.
-- Run: lua tests/archpilot-surface.lua (from the repo root)
package.path = "config/hypr/?.lua;" .. package.path
local state, dispatched, handlers, rules = {}, {}, {}, {}

local function dsp(name) return function(arg) return { name = name, arg = arg } end end
hl = {
  dispatch = function(d)
    dispatched[#dispatched + 1] = d
    -- Model what toggling does: show the special workspace, or hide it.
    if d.name == "toggle_special" then
      if state.special == "special:" .. d.arg then state.special = nil else state.special = "special:" .. d.arg end
    end
  end,
  on = function(event, fn) handlers[event] = fn end,
  workspace_rule = function(r) rules.workspace = r end,
  window_rule = function(r) rules.window = r end,
  get_windows = function() return state.windows end,
  get_active_monitor = function()
    return { active_special_workspace = state.special and { name = state.special } or nil }
  end,
  dsp = {
    exec_cmd = dsp("exec_cmd"),
    window = { move = dsp("move") },
    workspace = { toggle_special = dsp("toggle_special") },
  },
}

local ap = dofile("config/hypr/user/archpilot.lua")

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
local function names()
  local t = {}
  for _, d in ipairs(dispatched) do t[#t + 1] = d.name end
  return table.concat(t, ",")
end
local chrome = { class = "chrome-127.0.0.1__-Default", title = "archpilot", address = "0xa" }

print("== the surface")
expect("slides like the agent surface", rules.workspace.animation, "slidevert")
expect("on its own special workspace", rules.workspace.workspace, "special:archpilot")
expect("no window border", rules.workspace.border_size, 0)
expect("archpilot's window opens there", rules.window.workspace, "special:archpilot")

print("== Super + P")
state = { windows = {} }; dispatched = {}
ap.toggle()
expect("not running: starts archpilot", names() .. " " .. tostring(dispatched[1].arg):match("archpilot$"), "exec_cmd archpilot")

state = { windows = { { class = "firefox", address = "0x1", workspace = { name = "1" } },
                      { class = chrome.class, title = chrome.title, address = chrome.address,
                        workspace = { name = "special:archpilot" } } } }
dispatched = {}
ap.toggle()
expect("running, hidden: slides in", names() .. " " .. tostring(state.special), "toggle_special special:archpilot")
dispatched = {}
ap.toggle()
expect("shown: Super + P again slides it away", names() .. " " .. tostring(state.special), "toggle_special nil")

state = { special = "special:agent", windows = { { class = chrome.class, address = chrome.address,
                                                   workspace = { name = "special:archpilot" } } } }
dispatched = {}
ap.toggle()
expect("over the agent surface: archpilot takes its place", tostring(state.special), "special:archpilot")

state = { windows = { { class = chrome.class, address = chrome.address, workspace = { name = "special:magic" } } } }
dispatched = {}
ap.toggle()
expect("found on the scratchpad: brought to its surface, then shown", names(), "move,toggle_special")
expect("  moved without following", dispatched[1].arg.follow, false)
expect("  to special:archpilot", dispatched[1].arg.workspace, "special:archpilot")

print("== which window is archpilot")
expect("Chrome app window", ap.is_archpilot({ class = "chrome-127.0.0.1__-Default" }), true)
expect("Firefox (--name archpilot)", ap.is_archpilot({ class = "archpilot" }), true)
expect("the terminal app", ap.is_archpilot({ class = "archy47.archpilot" }), true)
expect("class not set yet: initial class", ap.is_archpilot({ class = "", initial_class = "archy47.archpilot" }), true)
expect("an ordinary Chrome window is not", ap.is_archpilot({ class = "google-chrome" }), false)

print("== a new archpilot window")
state = { windows = {} }; dispatched = {}
handlers["window.open"]({ class = chrome.class, address = "0xb", workspace = { name = "special:archpilot" } })
expect("shows its surface", tostring(state.special), "special:archpilot")
dispatched = {}
handlers["window.open"]({ class = chrome.class, address = "0xc", workspace = { name = "special:archpilot" } })
expect("already shown: left shown (no toggle off)", names(), "")
dispatched = {}
handlers["window.open"]({ class = "kitty", address = "0xd", workspace = { name = "1" } })
expect("other windows: nothing", names(), "")

print()
if fails > 0 then
  print(("%d of %d failed"):format(fails, count))
  os.exit(1)
end
print(("all %d passed"):format(count))
