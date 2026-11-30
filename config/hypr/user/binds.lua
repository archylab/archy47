-- Keybinds. Add new ones with bind(keys, dispatcher, "description", opts).
-- Before adding, search this file for the key combo to avoid clashes.
-- Super + Shift + / shows every bind (DMS cheatsheet, uses the descriptions).
local v = require("user.vars")
local mod = v.mod
local failed = {}

-- One broken bind is recorded and reported; the rest still register.
local function bind(keys, dispatcher, desc, opts)
  opts = opts or {}
  opts.description = desc
  local ok, err = pcall(hl.bind, keys, dispatcher, opts)
  if not ok then table.insert(failed, keys .. ": " .. tostring(err)) end
end
local function dms(cmd) return hl.dsp.exec_cmd("dms ipc call " .. cmd) end
local function M(keys) return mod .. " + " .. keys end

-- Apps ----------------------------------------------------------------------
bind(M("Return"), hl.dsp.exec_cmd(v.terminal),    "Terminal")
bind(M("E"),      hl.dsp.exec_cmd(v.fileManager), "File manager")
bind(M("B"),      hl.dsp.exec_cmd(v.browser),     "Browser")

-- Shell (DMS) ---------------------------------------------------------------
bind(M("K"),             dms("spotlight toggle"),              "Spotlight search (apps, files, calc)")
bind(M("space"),         dms("spotlight toggle"),              "Spotlight search")
bind(M("V"),             dms("clipboard toggle"),              "Clipboard history")
bind(M("N"),             dms("notifications toggle"),          "Notifications")
bind(M("comma"),         dms("settings focusOrToggle"),        "Shell settings")
bind(M("Y"),             dms("dash toggle wallpaper"),         "Wallpaper picker")
bind(M("TAB"),           dms("hypr toggleOverview"),           "Overview of all workspaces")
bind(M("M"),             dms("processlist focusOrToggle"),     "Process list")
bind(M("X"),             dms("powermenu toggle"),              "Power menu")
bind(M("ALT + L"),       dms("lock lock"),                     "Lock screen")
bind(M("SHIFT + slash"), dms("keybinds toggle hyprland"),      "Show keybind cheatsheet")

-- Windows -------------------------------------------------------------------
bind(M("Q"),         hl.dsp.window.close(),                          "Close window")
bind(M("T"),         hl.dsp.window.float({ action = "toggle" }),     "Toggle floating")
bind(M("F"),         hl.dsp.window.fullscreen(),                     "Fullscreen")
bind(M("SHIFT + F"), hl.dsp.window.fullscreen({ mode = "maximized" }), "Maximize (keep bar and gaps)")
bind(M("SHIFT + P"), hl.dsp.window.pin(),                            "Pin floating window on all workspaces")
bind(M("SHIFT + C"), hl.dsp.window.center(),                         "Center floating window")
bind(M("J"),         hl.dsp.layout("togglesplit"),                   "Toggle split direction")
bind(M("G"),         hl.dsp.group.toggle(),                          "Group windows into tabs")
bind(M("ALT + G"),   hl.dsp.group.next(),                            "Next tab in group")
bind(M("ALT + SHIFT + G"), hl.dsp.group.prev(),                      "Previous tab in group")
bind("ALT + Tab", function()
  hl.dispatch(hl.dsp.window.cycle_next())
  hl.dispatch(hl.dsp.window.bring_to_top())
end, "Cycle windows")

-- Arrows: Super = focus, +Shift = move, +Alt = swap, +Ctrl = resize
for _, dir in ipairs({ "left", "right", "up", "down" }) do
  if dir == "left" or dir == "right" then  -- Super + Up/Down cycle workspaces (below)
    bind(M(dir),         hl.dsp.focus({ direction = dir }),       "Focus " .. dir)
  end
  bind(M("SHIFT + " .. dir), hl.dsp.window.move({ direction = dir }), "Move window " .. dir)
  bind(M("ALT + " .. dir),   hl.dsp.window.swap({ direction = dir }), "Swap window " .. dir)
end
local step = 40
bind(M("CTRL + left"),  hl.dsp.window.resize({ x = -step, y = 0, relative = true }), "Shrink width",  { repeating = true })
bind(M("CTRL + right"), hl.dsp.window.resize({ x = step,  y = 0, relative = true }), "Grow width",    { repeating = true })
bind(M("CTRL + up"),    hl.dsp.window.resize({ x = 0, y = -step, relative = true }), "Shrink height", { repeating = true })
bind(M("CTRL + down"),  hl.dsp.window.resize({ x = 0, y = step,  relative = true }), "Grow height",   { repeating = true })

-- Workspaces ----------------------------------------------------------------
-- Super + N: the N-th workspace in the row (the bar's N-th pill), never a gap; past the
-- last, a new one at the end (user/workspaces.lua).
local ws = require("user.workspaces")
for i = 1, 10 do
  local key = tostring(i % 10)
  bind(M(key),               function() ws.go(i) end,   "Workspace " .. i .. " (the " .. i .. ". in the row)")
  bind(M("SHIFT + " .. key), function() ws.send(i) end, "Move window to workspace " .. i)
end
-- Super + Up/Down: step along desktop, 1, 2, 3... (user/workspaces.lua). Stops at the
-- ends instead of wrapping; repeats while held. The pointer never moves (overrides.lua).
bind(M("down"), function() ws.step(1) end,  "Next workspace",     { repeating = true })
bind(M("up"),   function() ws.step(-1) end, "Previous workspace (desktop at the far end)", { repeating = true })
bind(M("D"),    ws.toggle_desktop,          "Show the desktop (again: back)")
bind(M("S"),         hl.dsp.workspace.toggle_special("magic"),           "Scratchpad")
bind(M("SHIFT + S"), hl.dsp.window.move({ workspace = "special:magic" }), "Send window to scratchpad")

-- Agent surface: drop-down area for AI agents, one split per agent (archy47-agent;
-- rules in user/rules.lua). Super + Q closes the focused agent, Super + G tabs them.
-- archpilot: Super + P slides it in and out, like the agent surface (user/archpilot.lua;
-- its installer also adds Super + Shift + A in user/local.lua).
bind(M("C"),             hl.dsp.exec_cmd("archy47-agent toggle"),  "Agents: show/hide the agent surface (C for clanker)")
bind(M("A"),             hl.dsp.exec_cmd("archy47-agent toggle"),  "Agents: show/hide the agent surface (also Super + C)")
bind(M("P"),             function() require("user.archpilot").toggle() end, "archpilot: show/hide (change your setup by asking)")
bind(M("SHIFT + equal"), hl.dsp.exec_cmd("archy47-agent pick"),    "Agents: add an agent as a split (Super + Shift + +)")
bind(M("ALT + A"),       hl.dsp.exec_cmd("archy47-agent shuffle"), "Agents: shuffle to the next agent (next tab when tabbed)")

-- Mouse ---------------------------------------------------------------------
-- Plain clicks and scrolling are never bound, so apps keep the mouse.
-- You can also drag a window's border to resize it (see user/overrides.lua).
bind(M("mouse:272"),         hl.dsp.window.drag(),   "Drag window (Super + left drag)",    { mouse = true })
bind(M("mouse:273"),         hl.dsp.window.resize(), "Resize window (Super + right drag)", { mouse = true })
bind(M("mouse:274"),         hl.dsp.window.float({ action = "toggle" }), "Toggle floating (Super + middle click)")
bind(M("mouse_down"),        function() ws.step(1) end,                  "Next workspace (Super + scroll)")
bind(M("mouse_up"),          function() ws.step(-1) end,                 "Previous workspace (Super + scroll)")
bind(M("SHIFT + mouse_down"), hl.dsp.window.move({ workspace = "e+1" }), "Carry window to next workspace")
bind(M("SHIFT + mouse_up"),   hl.dsp.window.move({ workspace = "e-1" }), "Carry window to previous workspace")
bind(M("mouse:276"),         function() ws.step(1) end,                  "Next workspace (Super + forward button)")
bind(M("mouse:275"),         function() ws.step(-1) end,                 "Previous workspace (Super + back button)")

-- Screenshots ---------------------------------------------------------------
-- Copied to the clipboard and saved to ~/Pictures/Screenshots (also in the launcher).
bind("Print",         hl.dsp.exec_cmd("archy47-screenshot area"), "Screenshot: capture area")
bind("SHIFT + Print", hl.dsp.exec_cmd("archy47-screenshot full"), "Screenshot: fullscreen")
-- Screen recording: the same keys with Ctrl. Press either again to stop; saved to
-- ~/Videos/Recordings, and the file is copied to the clipboard.
bind("CTRL + Print",         hl.dsp.exec_cmd("archy47-record area"), "Screen recording: record area (again to stop)")
bind("CTRL + SHIFT + Print", hl.dsp.exec_cmd("archy47-record full"), "Screen recording: record fullscreen (again to stop)")

-- Session -------------------------------------------------------------------
bind(M("CTRL + R"),  hl.dsp.reload_config(), "Reload Hyprland config")
bind(M("SHIFT + M"), hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"), "Log out")

-- Media keys (through DMS so you get its on-screen popups) -------------------
local media = { locked = true }
local held  = { locked = true, repeating = true }
bind("XF86AudioRaiseVolume",  dms("audio increment 3"),              "Volume up",   held)
bind("XF86AudioLowerVolume",  dms("audio decrement 3"),              "Volume down", held)
bind("XF86AudioMute",         dms("audio mute"),                     "Mute",        media)
bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), "Mute mic", { locked = true })
bind("XF86MonBrightnessUp",   dms([[brightness increment 5 ""]]),    "Brightness up",   { locked = true, repeating = true })
bind("XF86MonBrightnessDown", dms([[brightness decrement 5 ""]]),    "Brightness down", { locked = true, repeating = true })
bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       "Next track",  { locked = true })
bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), "Play/pause",  { locked = true })
bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), "Play/pause",  { locked = true })
bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   "Previous track", { locked = true })

if #failed > 0 then
  error("some binds failed:\n" .. table.concat(failed, "\n"))
end
