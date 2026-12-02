-- Hyprland (Lua config, 0.55+) + Archelon Shell (Quickshell)
--
-- This file only loads modules. Edit the module that matches what you change;
-- see AGENTS.md for the map, ownership rules and how to check for errors.
--   user/*.lua  -> yours (hand- or agent-edited)
--   dms/*.lua   -> written by DMS Settings, never edit by hand
-- `require("a.b")` resolves to ~/.config/hypr/a/b.lua.

local errors = {}

-- Drop cached modules so `hyprctl reload` always re-reads edited files.
for name in pairs(package.loaded) do
  if name:match("^user%.") or name:match("^dms%.") then package.loaded[name] = nil end
end

-- Load one module; a broken module is reported but does not stop the rest,
-- so a typo in binds.lua can't leave you with no keybinds.
local function load(name, optional)
  local ok, err = pcall(require, name)
  if not ok then
    local missing = tostring(err):find("module '" .. name .. "' not found", 1, true)
    if not (optional and missing) then
      table.insert(errors, name .. ": " .. tostring(err))
    end
  end
end

-- 1. Your settings
load("user.env")
load("user.autostart")
load("user.look")
load("user.workspaces")
load("user.input")
load("user.rules")
load("user.archpilot")
load("user.superkeys")
load("user.binds")
load("user.plugins", true)   -- plugin shortcuts, written by archelon-plugin

-- 2. DMS-managed fragments (missing files are fine). dms.binds is left out on
--    purpose: user/binds.lua covers it.
for _, m in ipairs({ "dms.colors", "dms.outputs", "dms.layout", "dms.cursor", "dms.input", "dms.windowrules" }) do
  load(m, true)
end

-- 3. Things that must win over DMS, then optional per-machine tweaks
load("user.overrides")
load("user.local", true)

-- Surface failures in Hyprland's error bar, `hyprctl configerrors` and --verify-config
if #errors > 0 then
  error("config modules failed:\n" .. table.concat(errors, "\n"))
end
