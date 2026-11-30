-- archpilot (Super + P) on a surface of its own, like the agent surface (Super + A):
-- it slides up over the dimmed desktop, and Super + P again slides it away. The window
-- lives on special:archpilot; a new one opens there, and one found anywhere else (say,
-- the scratchpad) is brought there by the next Super + P.
local M = {}

M.NAME = "archpilot"
M.WS = "special:" .. M.NAME

-- archpilot's window: the browser app (Chrome names it after its URL on Wayland,
-- Firefox keeps --name archpilot) or the terminal app (archy47.archpilot).
function M.is_archpilot(w)
  if not w then return false end
  local class = (w.class ~= nil and w.class ~= "" and w.class) or w.initial_class or ""
  return class == "archpilot" or class == "archy47.archpilot" or class:match("^chrome%-127%.0%.0%.1__") ~= nil
end

local function window()
  for _, w in ipairs(hl.get_windows() or {}) do
    if M.is_archpilot(w) then return w end
  end
  return nil
end

function M.shown()
  local mon = hl.get_active_monitor()
  local sp = mon and mon.active_special_workspace
  return sp ~= nil and sp.name == M.WS
end

-- Super + P: open archpilot, or slide it in and out.
function M.toggle()
  local w = window()
  if not w then
    hl.dispatch(hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/archpilot"))
    return
  end
  if not (w.workspace and w.workspace.name == M.WS) then
    hl.dispatch(hl.dsp.window.move({ workspace = M.WS, window = "address:" .. w.address, follow = false }))
  end
  hl.dispatch(hl.dsp.workspace.toggle_special(M.NAME))
end

-- The surface: the agent surface's slide, no window border, a margin all round.
hl.workspace_rule({
  workspace = M.WS,
  animation = "slidevert",
  gaps_out = { top = 8, right = 24, bottom = 24, left = 24 },
  border_size = 0,
})
hl.window_rule({
  name = "archpilot-surface",
  match = { class = "^(archpilot|archy47\\.archpilot|chrome-127\\.0\\.0\\.1__.*)$" },
  workspace = M.WS,
})

-- A new archpilot window shows its surface (if the rule alone left it hidden).
if hl.on then
  hl.on("window.open", function(w)
    if M.is_archpilot(w) and w.workspace and w.workspace.name == M.WS and not M.shown() then
      hl.dispatch(hl.dsp.workspace.toggle_special(M.NAME))
    end
  end)
end

return M
