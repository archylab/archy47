-- archpilot is an ordinary app: it opens as a normal window (Beacon, the launcher, the
-- Super ring), and opening it again focuses the one already open. This helps other
-- modules tell its window apart and open it.
local M = {}

M.NAME = "archpilot"

-- archpilot's window: the browser app (Chrome names it after its URL on Wayland,
-- Firefox keeps --name archpilot) or the terminal app (archelon.archpilot).
function M.is_archpilot(w)
  if not w then return false end
  local class = (w.class ~= nil and w.class ~= "" and w.class) or w.initial_class or ""
  return class == "archpilot" or class == "archelon.archpilot" or class:match("^chrome%-127%.0%.0%.1__") ~= nil
end

-- Open it, or focus it if it's open (the archpilot command does both).
function M.open()
  hl.dispatch(hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/archpilot"))
end

-- Older callers (a Super + P bind kept in your own binds, scripts) still work.
M.toggle = M.open
function M.shown() return false end

return M
