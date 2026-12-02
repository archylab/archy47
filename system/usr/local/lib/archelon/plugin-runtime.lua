-- Archelon plugin runtime: runs one action of a plugin's main.lua in a sandbox.
--
--   lua plugin-runtime.lua <plugin dir> <action> <context json>
--   lua plugin-runtime.lua <plugin dir> --serve <context json>
--
-- With --serve (archelon-plugin serve) main.lua is loaded once and stays: each stdin line
-- {"call": "fn", "ctx": {...}} calls one of its functions and gets back
-- "\30RET " .. json {result = <what it returned>} (or {error = "..."}), so a widget that
-- refreshes every few seconds costs a call, not a process.
--
-- Started by archelon-plugin, which reads this process's stdout and answers on its stdin.
-- The plugin's code gets no io, no os (but time/date/clock), no require, load,
-- dofile or loadfile, no debug: it can't touch files or run programs itself. Everything
-- it does goes through the `archelon` API below as a request line to archelon-plugin,
-- which carries it out only if the plugin declared, and you granted, that permission:
--
--   stdout: "\30REQ " .. json {op = ..., ...}      stdin: one json line back
--
-- Anything else the plugin prints goes to archelon-plugin's log.

local real_stdout, real_stdin = io.stdout, io.stdin

-- ---- a small JSON (strings, numbers, booleans, nil, arrays, objects) ---------------
local json = {}

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f",
                  ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if math.type(k) ~= "integer" or k < 1 then return false end
    n = n + 1
  end
  for i = 1, n do if t[i] == nil then return false end end
  return true, n
end

function json.encode(v)
  local t = type(v)
  if v == nil then return "null"
  elseif t == "boolean" then return tostring(v)
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    return math.type(v) == "integer" and tostring(v) or string.format("%.14g", v)
  elseif t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c)
      return escapes[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif t == "table" then
    local arr, n = is_array(v)
    local out = {}
    if arr and n > 0 then
      for i = 1, n do out[i] = json.encode(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    for k, val in pairs(v) do
      out[#out + 1] = json.encode(tostring(k)) .. ":" .. json.encode(val)
    end
    return "{" .. table.concat(out, ",") .. "}"
  end
  error("can't turn a " .. t .. " into JSON", 2)
end

function json.decode(s)
  local i = 1
  local function ws() i = s:find("[^ \t\r\n]", i) or #s + 1 end
  local value
  local function str()
    local out, j = {}, i + 1
    while true do
      local c = s:sub(j, j)
      if c == "" then error("unterminated string in JSON") end
      if c == '"' then i = j + 1; return table.concat(out) end
      if c == "\\" then
        local e = s:sub(j + 1, j + 1)
        local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
        if e == "u" then
          out[#out + 1] = utf8.char(tonumber(s:sub(j + 2, j + 5), 16)); j = j + 6
        else
          out[#out + 1] = map[e] or e; j = j + 2
        end
      else
        out[#out + 1] = c; j = j + 1
      end
    end
  end
  function value()
    ws()
    local c = s:sub(i, i)
    if c == "{" then
      local o = {}; i = i + 1; ws()
      if s:sub(i, i) == "}" then i = i + 1; return o end
      while true do
        ws(); local k = str(); ws(); i = i + 1   -- the ':'
        o[k] = value(); ws()
        local d = s:sub(i, i); i = i + 1
        if d == "}" then return o end
      end
    elseif c == "[" then
      local a = {}; i = i + 1; ws()
      if s:sub(i, i) == "]" then i = i + 1; return a end
      while true do
        a[#a + 1] = value(); ws()
        local d = s:sub(i, i); i = i + 1
        if d == "]" then return a end
      end
    elseif c == '"' then return str()
    elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
    elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
    elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
    else
      local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
      if not num or num == "" then error("bad JSON at " .. i) end
      i = i + #num
      return math.tointeger(tonumber(num)) or tonumber(num)
    end
  end
  return value()
end

-- ---- talking to archelon-plugin ----------------------------------------------------
local function request(op, fields)
  fields = fields or {}
  fields.op = op
  real_stdout:write("\30REQ ", json.encode(fields), "\n")
  real_stdout:flush()
  local line = real_stdin:read("l")
  if not line then error("archelon-plugin went away", 0) end
  local reply = json.decode(line)
  if reply.error then error(reply.error, 0) end
  return reply.result
end

local function check(v, kind, what, level)
  if type(v) ~= kind then
    error(what .. " must be a " .. kind .. ", got " .. type(v), (level or 2) + 1)
  end
end

-- ---- the API plugins see -----------------------------------------------------------
local archelon = {}

--- Show a desktop notification. Permission: notify.
function archelon.notify(title, body)
  check(title, "string", "notify's title")
  if body ~= nil then check(body, "string", "notify's body") end
  return request("notify", { title = title, body = body })
end

--- Run a program and wait for it: {exit = n, stdout = "...", stderr = "..."}.
--- argv is a list: {"git", "status"}. Permission: exec:<program> (or exec for any).
function archelon.run(argv)
  check(argv, "table", "run's argument (a list like {\"git\", \"status\"})")
  for k, a in ipairs(argv) do check(a, "string", "run's argument " .. k) end
  return request("run", { argv = argv })
end

--- Start a program without waiting (an app, a terminal). Permission: exec:<program>.
function archelon.spawn(argv)
  check(argv, "table", "spawn's argument")
  for k, a in ipairs(argv) do check(a, "string", "spawn's argument " .. k) end
  return request("spawn", { argv = argv })
end

--- Open a URL or a file in its usual app. Permission: open.
function archelon.open(target)
  check(target, "string", "open's argument")
  return request("open", { target = target })
end

archelon.clipboard = {}
--- Put text on the clipboard. Permission: clipboard.
function archelon.clipboard.set(text)
  check(text, "string", "clipboard.set's argument")
  return request("clipboard_set", { text = text })
end
--- The clipboard's text. Permission: clipboard.
function archelon.clipboard.get() return request("clipboard_get") end

--- One of the plugin's settings ([settings] in plugin.toml), as you set it or its default.
function archelon.setting(name)
  check(name, "string", "setting's name")
  return request("setting", { name = name })
end

archelon.data = {}
--- Read a file from the plugin's own data folder (nil if it isn't there).
function archelon.data.read(name)
  check(name, "string", "data.read's name")
  return request("data_read", { name = name })
end
--- Write a file in the plugin's own data folder.
function archelon.data.write(name, text)
  check(name, "string", "data.write's name")
  check(text, "string", "data.write's text")
  return request("data_write", { name = name, text = text })
end

--- Run one of the plugin's actions later, in `seconds` (even if this run has ended).
--- Permission: timer.
function archelon.later(seconds, action)
  check(seconds, "number", "later's seconds")
  check(action, "string", "later's action")
  return request("later", { seconds = seconds, action = action })
end

--- Ask the person for a file with Archelon's file picker; when they choose, `action` runs
--- with the paths in ctx.args (it doesn't run if they cancel). Returns at once.
--- options: mode ("open", "save", "folder"), images, multiple, filters ({"*.pdf"}), title,
--- name (save: the suggested name), path (where to start). Permission: pick-file.
function archelon.pick_file(action, options)
  check(action, "string", "pick_file's action")
  if options ~= nil then check(options, "table", "pick_file's options") end
  return request("pick_file", { action = action, options = options })
end

--- Show an on-screen indicator: an icon, a few words, and a level bar if `level` (0..1)
--- is given. Permission: osd.
function archelon.osd(icon, text, level)
  check(icon, "string", "osd's icon")
  check(text, "string", "osd's text")
  if level ~= nil then check(level, "number", "osd's level") end
  return request("osd", { icon = icon, text = text, level = level })
end

--- Fetch a URL over HTTPS: {status = n, body = "..."}. Permission: net:<host>.
function archelon.http_get(url)
  check(url, "string", "http_get's url")
  return request("http_get", { url = url })
end

--- Write a line to archelon-plugin's log (archelon-plugin log <plugin>).
function archelon.log(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
  return request("log", { text = table.concat(parts, " ") })
end

archelon.json = { encode = json.encode, decode = json.decode }

-- ---- the sandbox ---------------------------------------------------------------------
local dir, action, ctx_json = arg[1], arg[2], arg[3] or "{}"

local env = {
  archelon = archelon,
  assert = assert, error = error, ipairs = ipairs, next = next, pairs = pairs,
  pcall = pcall, select = select, tonumber = tonumber, tostring = tostring,
  type = type, xpcall = xpcall, rawequal = rawequal, rawget = rawget, rawlen = rawlen,
  rawset = rawset, setmetatable = setmetatable,
  string = string, table = table, math = math, utf8 = utf8,
  os = { time = os.time, date = os.date, clock = os.clock, difftime = os.difftime },
  print = function(...) archelon.log(...) end,
  require = function(name)
    if name == "archelon" then return archelon end
    error("plugins can't load modules (only require(\"archelon\")); put shared code in main.lua", 2)
  end,
}
env._G = env

local f = real_stdin and io.open(dir .. "/main.lua", "r")
if not f then error("this plugin has no main.lua", 0) end
local src = f:read("a")
f:close()

-- Text only (no precompiled chunks), in the sandbox's environment.
local chunk, err = load(src, "@" .. dir .. "/main.lua", "t", env)
if not chunk then error(err, 0) end
chunk()

if action == "--serve" then
  while true do
    local line = real_stdin:read("l")
    if not line then break end
    local ok, msg = pcall(json.decode, line)
    local reply
    if not ok or type(msg) ~= "table" then
      reply = { error = "a call it couldn't read" }
    elseif type(env[msg.call]) ~= "function" then
      reply = { error = "main.lua has no function " .. tostring(msg.call) }
    else
      local fine, result = pcall(env[msg.call], msg.ctx or {})
      reply = fine and { result = result } or { error = tostring(result) }
    end
    local fine, text = pcall(json.encode, reply)
    if not fine then text = json.encode({ error = "what it returned can't be sent: " .. tostring(text) }) end
    real_stdout:write("\30RET ", text, "\n")
    real_stdout:flush()
  end
  return
end

local fn = env[action]
if type(fn) ~= "function" then
  error("main.lua has no function " .. action .. " (plugin.toml names it as an action)", 0)
end
fn(json.decode(ctx_json))
