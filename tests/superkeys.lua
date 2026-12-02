-- Hold Super for the bar's workspace numbers (config/hypr/user/superkeys.lua), run against a
-- stand-in for Hyprland's key events and timers. Files go to a temporary folder, never
-- the real session's. Run: lua tests/superkeys.lua (from the repo root)
local TMP = os.tmpname()
os.remove(TMP)
os.execute("mkdir -p '" .. TMP .. "'")
local real_getenv = os.getenv
os.getenv = function(k)
  if k == "XDG_RUNTIME_DIR" or k == "XDG_CONFIG_HOME" then return TMP end
  return real_getenv(k)
end

local timers, handlers = {}, {}
hl = {
  on = function(event, fn) handlers[event] = fn end,
  get_cursor_pos = function() return { x = 812.6, y = 400.2 } end,
  timer = function(fn, opts)
    local t = { fn = fn, enabled = true, timeout = opts.timeout }
    function t:set_enabled(v) self.enabled = v end
    timers[#timers + 1] = t
    return t
  end,
}
local function fire_timers()   -- time passes: every enabled timer runs once
  local due = timers
  timers = {}
  for _, t in ipairs(due) do
    if t.enabled then t.fn() end
  end
end

local sk = dofile("config/hypr/user/superkeys.lua")
local raw = handlers["input.keyboard.key"]
local clock = 1000
local function key(code, state) clock = clock + 10; return raw(code, clock, state) end
local function read(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("a"); f:close()
  return (s:gsub("%s+$", ""))
end
local function state() return read(sk.STATE) end
local SUPER, TWO = 133, 11   -- xkb keycodes, as Hyprland sends them: Super, the 2 key, H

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

print("== hold Super")
expect("files go to the temporary folder", sk.STATE:sub(1, #TMP), TMP)
expect("starts hidden", state(), "0")
key(SUPER, 1)
expect("Super down: not yet (a tap or a shortcut may follow)", state(), "0")
fire_timers()
expect("held on its own: the numbers show", state(), "n")
key(SUPER, 0)
expect("let go: gone at once", state(), "0")

print("== shortcuts never flash it")
key(SUPER, 1); key(TWO, 1); key(TWO, 0)
fire_timers()
expect("Super + 2 before the hold time: stays hidden", state(), "0")
key(SUPER, 0)
expect("  and nothing on release", state(), "0")

print("== never stuck")
key(SUPER, 1); fire_timers()
expect("shown", state(), "n")
key(TWO, 1); key(TWO, 0)
expect("using a shortcut while it's up keeps it up", state(), "n")
key(SUPER, 0)
expect("letting go after a shortcut still hides it", state(), "0")
key(SUPER, 1); key(SUPER, 2); key(SUPER, 2)
expect("key repeat of Super doesn't start a second hold", #timers, 1)
fire_timers(); key(SUPER, 0)
expect("  and still hides on release", state(), "0")
key(134, 1); fire_timers()
expect("the right Super key works too", state(), "n")
key(134, 0)

print("== resilience")
expect("a bad event doesn't break it", pcall(raw, nil, nil, nil), true)
key(SUPER, 1); fire_timers()
expect("  and it still works after", state(), "n")
key(SUPER, 0)

os.execute("rm -rf '" .. TMP .. "'")
print()
if fails > 0 then
  print(("%d of %d failed"):format(fails, count))
  os.exit(1)
end
print(("all %d passed"):format(count))
