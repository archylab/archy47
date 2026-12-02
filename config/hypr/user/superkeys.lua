-- Hold Super on its own and the bar's workspaces show their Super + N numbers.
-- Hyprland's own key events say when Super goes down and up, so it can't get stuck, and
-- nothing is started per keypress: the shell watches a tiny state file ("n" numbers
-- showing, "0" gone). Super + 2 and friends never flash them (another key cancels the hold).
local M = {}

-- Left/right Super as Hyprland reports them (kernel keycodes; the xkb ones, just in case).
M.SUPER = { [125] = true, [126] = true, [133] = true, [134] = true }
M.HOLD_MS = 450
M.STATE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/archelon-super-keys"

local held, others, timer, last = false, false, nil, nil

local function set(state)   -- "n", "0"
  if state == last then return end
  last = state
  local f = io.open(M.STATE, "w")
  if not f then return end
  f:write(state .. "\n")
  f:close()
end

local function cancel()
  if timer then timer:set_enabled(false) end
  timer = nil
end

function M.key(code, state)
  if M.SUPER[code] then
    if state == 1 and not held then
      held, others = true, false
      cancel()
      timer = hl.timer(function()
        timer = nil
        if held and not others then set("n") end
      end, { timeout = M.HOLD_MS, type = "oneshot" })
    elseif state == 0 then
      held = false
      cancel()
      set("0")
    end
  elseif state == 1 and held then
    others = true   -- Super + something: a shortcut, not a hold
    cancel()
  end
end

if hl.on then
  -- Hyprland passes (keycode, time in ms, state: 0 up, 1 down, 2 repeat).
  hl.on("input.keyboard.key", function(code, time, state)
    if state == nil and (time == 0 or time == 1 or time == 2) then state = time end
    if M.SUPER[code] then   -- for: hyprctl repl 'return require("user.superkeys").last_super'
      M.last_super = tostring(code) .. "/" .. tostring(time) .. "/" .. tostring(state)
    end
    local ok = pcall(M.key, code, state)
    if not ok then held, others = false, false end
  end)
end
set("0")

return M
