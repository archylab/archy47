-- Alt + Tab (config/hypr/user/switcher.lua), run against a stand-in for Hyprland's windows,
-- key events and timers: the order, a quick tap, holding Alt, Esc, minimised windows.
-- Files go to a temporary folder, never the real session's.
-- Run: lua tests/switcher.lua (from the repo root)
package.path = "config/hypr/?.lua;" .. package.path
local TMP = os.tmpname()
os.remove(TMP)
os.execute("mkdir -p '" .. TMP .. "'")
local real_getenv = os.getenv
os.getenv = function(k)
  if k == "XDG_RUNTIME_DIR" then return TMP end
  return real_getenv(k)
end

local timers, handlers, dispatched, windows, restored = {}, {}, {}, {}, {}
local function dsp(name) return function(arg) return { name = name, arg = arg or {} } end end
hl = {
  on = function(event, fn) handlers[event] = fn end,
  timer = function(fn, opts)
    local t = { fn = fn, enabled = true, timeout = opts.timeout }
    function t:set_enabled(v) self.enabled = v end
    timers[#timers + 1] = t
    return t
  end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  get_windows = function() return windows end,
  get_window = function(sel)
    local a = sel:match("^address:(.*)$")
    for _, w in ipairs(windows) do if w.address == a then return w end end
  end,
  get_active_window = function() for _, w in ipairs(windows) do if w.active then return w end end end,
  dsp = { focus = dsp("focus"), window = { bring_to_top = dsp("top"), move = dsp("move") } },
}
package.loaded["user.classic"] = { restore = function(a) restored[#restored + 1] = a end }
local function fire_timers()
  local due = timers
  timers = {}
  for _, t in ipairs(due) do if t.enabled then t.fn() end end
end

local S = dofile("config/hypr/user/switcher.lua")
local raw = handlers["input.keyboard.key"]
local ALT, TAB, ESC = 64, 23, 9   -- xkb keycodes
local function key(code, state) raw(code, 1000, state) end
local function state()
  local f = io.open(S.STATE)
  if not f then return nil end
  local s = f:read("a"); f:close()
  return (s:gsub("\n", " "):gsub("%s+$", ""))
end
local function focused()
  for i = #dispatched, 1, -1 do
    if dispatched[i].name == "focus" then return dispatched[i].arg.window:match("address:(.*)") end
  end
end

local fails, count = 0, 0
local function expect(label, got, want)
  count = count + 1
  if got == want then print("  ok    " .. label)
  else fails = fails + 1; print("  FAIL  " .. label .. "\n        got:  " .. tostring(got) .. "\n        want: " .. tostring(want)) end
end
local function win(address, history, extra)
  local w = { address = address, class = "app", focus_history_id = history, mapped = true,
              floating = false, workspace = { id = 1, name = "1" } }
  for k, v in pairs(extra or {}) do w[k] = v end
  return w
end
local function reset(list)
  windows, dispatched, restored, timers = list, {}, {}, {}
end

print("== a loaded config shows nothing")
expect("hidden", state(), "hide")

print("== the order: most recent first, and only real windows")
reset({
  win("c", 2), win("a", 0, { active = true }), win("b", 1, { workspace = { id = 3, name = "3" } }),
  win("shell", 3, { class = "org.quickshell" }),
  win("pad", 4, { workspace = { name = "special:magic", special = true } }),
  win("min", 5, { workspace = { name = "special:minimized", special = true } }),
  win("new", -1),
})
local order = {}
for i, w in ipairs(S.windows()) do order[i] = w.address end
expect("recent first; minimised in; never-focused last; no shell, no scratchpad",
  table.concat(order, " "), "a b c min new")

print("== a quick Alt + Tab: the window before, nothing shown")
S.step(1)
key(ALT, 0)
expect("went to the one before", focused(), "b")
expect("  nothing was shown", state(), "hide")
expect("  the timer can't show it later", (function() fire_timers(); return state() end)(), "hide")
expect("  done", S.active(), false)

print("== hold Alt: the list, Tab steps on, letting go goes there")
reset(windows); dispatched = {}
S.step(1)
fire_timers()
expect("shown, the one before picked", state(), "show 2 a b c min new")
S.step(1)
expect("Tab: the next", state(), "show 3 a b c min new")
S.step(-1); S.step(-1)
expect("Shift + Tab twice: back to the first", state(), "show 1 a b c min new")
S.step(-1)
expect("  and round to the last", state(), "show 5 a b c min new")
key(TAB, 1); key(TAB, 0)
expect("other keys don't end it", S.active(), true)
S.step(-1)
key(ALT, 0)
expect("let go: a minimised one comes back from the Dock (and is focused there)", restored[1], "min")
expect("  the list goes", state(), "hide")

print("== Esc: stay")
reset(windows)
S.step(1); fire_timers()
key(ESC, 1)
expect("gone", state(), "hide")
key(ALT, 0)
expect("  letting go of Alt after Esc goes nowhere", focused(), nil)

print("== a click on one")
reset(windows)
S.step(1); fire_timers()
S.pick(3)
expect("there", focused(), "c")
expect("  the list goes", state(), "hide")
S.pick(2)
expect("  a stray click later does nothing", focused(), "c")

print("== on an empty workspace: the most recent window")
for _, w in ipairs(windows) do w.active = nil end
reset(windows)
S.step(1); key(ALT, 0)
expect("Alt + Tab", focused(), "a")
reset(windows)
S.step(-1); key(ALT, 0)
expect("Alt + Shift + Tab: the least recent", focused(), "new")

print("== floating windows come to the top")
for _, w in ipairs(windows) do w.floating = w.address == "b" end
reset(windows)
S.step(1); S.step(1); key(ALT, 0)
expect("raised", dispatched[#dispatched].name, "top")

print("== no windows: nothing")
reset({})
S.step(1)
expect("not started", S.active(), false)

os.execute("rm -rf '" .. TMP .. "'")
print(("\n%s"):format(fails == 0 and ("all " .. count .. " passed") or (fails .. " of " .. count .. " failed")))
os.exit(fails == 0 and 0 or 1)
