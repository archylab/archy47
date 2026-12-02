---@meta archelon
-- Types for Archelon plugins' main.lua (lua-language-server and editors read these; so do
-- AI tools). Nothing here runs: the real API is in /usr/local/lib/archelon/plugin-runtime.lua.
--
-- An action is a global function named in plugin.toml; it gets a ctx:
--
--   function start(ctx)
--     archelon.notify("Focus", ("%d minutes"):format(archelon.setting("minutes")))
--     archelon.later(archelon.setting("minutes") * 60, "done")
--   end
--
-- Plugins run in a sandbox: no io, no os.execute/remove/getenv, no require (but
-- require("archelon")), no load/dofile. What reaches outside goes through `archelon`, and
-- only with the permission plugin.toml declares (and you granted, for installed plugins).

---@class ArchelonContext
---@field args string[]                 # for hooks, the event's arguments (theme-set: the theme); a search result's args
---@field plugin {id: string, version: string}
---@field archelon? string              # the Archelon version running it ("0.10.8"); nil before 0.10.8
---@field widget? string                # a widget's update or click: the widget's id
---@field button? "left"|"right"        # a widget's click
---@field event? string                 # a widget's update woken by one of its events
---@field query? string                 # a beacon_provider's search: what's typed (after its prefix)

--- What a widget's `update` function returns ([[widget]] in plugin.toml). All optional.
---@class ArchelonWidget
---@field text? string      # the bar's label, the tile's second line, the desktop card's big text
---@field icon? string      # a Material Symbols name
---@field value? number     # a level 0..1
---@field on? boolean       # the accent; a control-centre tile shown on
---@field urgent? boolean   # the danger colour
---@field tooltip? string   # the desktop card's caption
---@field title? string     # instead of the manifest's title
---@field hidden? boolean   # off the bar and out of the control centre
---@field steps? ArchelonState[]   # stages in order: a strip on the desktop card (up to 24)
---@field rows? ArchelonRow[]      # lines on the desktop card instead of the big text (up to 8)
---@field mark? "github"|"gitlab"|"claude"|"codex"|"grok"|"antigravity"   # a company's mark before the title (0.10.10)

---@alias ArchelonState "ok"|"busy"|"bad"|"idle"   # done, under way, failed, not started

-- One line on a widget's desktop card.
---@class ArchelonRow
---@field text string
---@field detail? string    # the quiet text on its right
---@field state? ArchelonState   # its icon and colour
---@field icon? string      # a Material Symbols name, instead of its state's
---@field open? string      # a link a click on the row opens (needs "open")
---@field steps? ArchelonState[]   # its own small strip beside its detail (0.10.10)

--- One result from a `search` function ([[beacon_provider]] in plugin.toml).
---@class ArchelonResult
---@field title string
---@field subtitle? string
---@field icon? string
---@field action? string    # a function in main.lua, run with ctx.args = args
---@field args? string[]
---@field copy? string      # Enter copies this (when there's no action)

---@class ArchelonRunResult
---@field exit integer
---@field stdout string
---@field stderr string

---@class ArchelonHttpResult
---@field status integer
---@field body string

---@class archelon
archelon = {}

--- Show a desktop notification. Permission: "notify".
---@param title string
---@param body? string
function archelon.notify(title, body) end

--- Run a program and wait for it (up to 60 s). Permission: "exec:<program>" (or "exec").
---@param argv string[]   # like {"git", "status"}; no shell
---@return ArchelonRunResult
function archelon.run(argv) end

--- Start a program without waiting for it. Permission: "exec:<program>" (or "exec").
---@param argv string[]
function archelon.spawn(argv) end

--- Open a link or a file in its usual app. Permission: "open".
---@param target string
function archelon.open(target) end

archelon.clipboard = {}
--- Put text on the clipboard. Permission: "clipboard".
---@param text string
function archelon.clipboard.set(text) end
--- The clipboard's text. Permission: "clipboard".
---@return string
function archelon.clipboard.get() end

--- One of the plugin's settings ([settings.<name>] in plugin.toml): yours, or its default.
---@param name string
---@return any
function archelon.setting(name) end

archelon.data = {}
--- Read a file from the plugin's own data folder; nil if it isn't there.
---@param name string   # a plain file name: letters, digits, . _ -
---@return string?
function archelon.data.read(name) end
--- Write a file in the plugin's own data folder.
---@param name string
---@param text string
function archelon.data.write(name, text) end

--- Run one of the plugin's actions in `seconds`, even after this run has ended.
--- Permission: "timer".
---@param seconds number
---@param action string   # the name of a global function in main.lua
function archelon.later(seconds, action) end

--- Ask the person for a file with Archelon's file picker (the only file picker a plugin
--- uses). When they choose, `action` runs with the paths in ctx.args; it doesn't run if
--- they cancel. Returns at once. Permission: "pick-file".
---@param action string   # the name of a global function in main.lua
---@param options? { mode?: "open"|"save"|"folder", images?: boolean, multiple?: boolean, filters?: string[], title?: string, name?: string, path?: string }
function archelon.pick_file(action, options) end

--- Show an on-screen indicator: an icon and a few words, or a level bar (0..1) with the
--- words as its value. Permission: "osd".
---@param icon string   # a Material Symbols name
---@param text string
---@param level? number
function archelon.osd(icon, text, level) end

--- GET an https:// URL. Permission: "net:<host>" for that host.
---@param url string
---@return ArchelonHttpResult
function archelon.http_get(url) end

--- Write to the plugin log (archelon-plugin log <id>). print() does the same.
---@param ... any
function archelon.log(...) end

archelon.json = {}
---@param value any
---@return string
function archelon.json.encode(value) end
---@param text string
---@return any
function archelon.json.decode(text) end
