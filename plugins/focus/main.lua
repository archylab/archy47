-- Focus timer: a session of `minutes`, then a notification to take a break.
-- The session is saved as its end time in the plugin's data; `done` runs from a timer
-- and only counts if that session is still the current one (stopped or restarted
-- sessions leave their old timers behind, which then do nothing).
-- Keep state in archelon.data, not in Lua variables: actions from Beacon and shortcuts
-- run in a fresh process, the widget in a long-running one.

local function session()
  local ends = tonumber(archelon.data.read("session") or "")
  if ends and ends > 0 then return ends end
  return nil
end

local function clock(seconds)
  return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function begin(minutes)
  archelon.data.write("session", tostring(os.time() + minutes * 60))
  archelon.data.write("length", tostring(minutes * 60))
  archelon.later(minutes * 60, "done")
  archelon.notify("Focus", ("%d minutes. Go."):format(minutes))
  if archelon.setting("indicator") then
    archelon.osd("timer", ("Focus: %d minutes"):format(minutes))
  end
end

function start(ctx)
  begin(archelon.setting("minutes"))
end

-- From Beacon: "focus 10" offers a 10-minute session (see search below).
function start_for(ctx)
  local minutes = math.tointeger(tonumber(ctx.args[1] or "")) or archelon.setting("minutes")
  begin(math.max(1, math.min(180, minutes)))
end

function done(ctx)
  local ends = session()
  if not ends or ends > os.time() + 5 then
    return   -- stopped, or a timer from an earlier session
  end
  archelon.data.write("session", "")
  archelon.notify("Focus", ("Done. Take a %d-minute break."):format(archelon.setting("break_minutes")))
end

function status(ctx)
  local ends = session()
  if not ends then
    archelon.notify("Focus", "No focus session running.")
    return
  end
  archelon.notify("Focus", clock(math.max(0, ends - os.time())) .. " left.")
end

function stop(ctx)
  if not session() then
    archelon.notify("Focus", "No focus session running.")
    return
  end
  archelon.data.write("session", "")
  archelon.notify("Focus", "Stopped.")
end

-- A click on the widget: start one, or stop the one running.
function toggle(ctx)
  if session() then stop(ctx) else start(ctx) end
end

-- The widget (bar, control centre tile, desktop): the time left while a session runs.
function widget(ctx)
  local ends = session()
  if not ends or ends <= os.time() then
    return { icon = "timer", text = "", on = false, tooltip = "Start a focus session" }
  end
  local left = ends - os.time()
  local length = tonumber(archelon.data.read("length") or "") or archelon.setting("minutes") * 60
  return {
    icon = "timer",
    text = clock(left),
    on = true,
    value = 1 - left / length,
    urgent = left < 60,
    tooltip = clock(left) .. " left · click to stop",
  }
end

-- Beacon: "focus 10" → "Focus for 10 minutes".
function search(ctx)
  local minutes = math.tointeger(tonumber(ctx.query:match("^(%d+)")))
  if not minutes or minutes < 1 or minutes > 180 then
    return { { title = "Focus for " .. archelon.setting("minutes") .. " minutes", icon = "timer",
               subtitle = "Type a number for another length: focus 10", action = "start" } }
  end
  return { { title = ("Focus for %d minutes"):format(minutes), icon = "timer",
             subtitle = "Then a " .. archelon.setting("break_minutes") .. "-minute break",
             action = "start_for", args = { tostring(minutes) } } }
end
