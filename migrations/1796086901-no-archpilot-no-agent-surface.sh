# shellcheck shell=bash
# archpilot and the agent surface (Super + C) are gone: agents run in a terminal like any
# program. This takes them out of an installed Hyprland config (the Super + C, Super +
# Shift + + and Super + Alt + A shortcuts, the surface's rules, the swipes that moved
# between agents, user/archpilot.lua) and removes the archpilot app from your home. Your
# archpilot chats and settings (~/.config/archpilot, ~/.local/state/archpilot) are left.
# Agents still open on the surface move to a workspace of their own first.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
user=$conf/user
share=${XDG_DATA_HOME:-$HOME/.local/share}

# ---- the archpilot app --------------------------------------------------------------
if [[ -e $share/archpilot || -e $HOME/.local/bin/archpilot ]]; then
  pkill -u "$(id -u)" -f "$share/archpilot/archpilot.py" 2>/dev/null || true
  rm -rf "$share/archpilot"
  rm -f "$HOME/.local/bin/archpilot" "$share/applications/archpilot.desktop" \
        "$share/icons/hicolor/scalable/apps/archpilot.svg"
  info "archpilot: removed (its chats and settings stay in ~/.config/archpilot and ~/.local/state/archpilot)"
fi
rm -f "${XDG_CONFIG_HOME:-$HOME/.config}"/archelon/{agent,agent-space,agent-spaces}

# ---- the Hyprland config ------------------------------------------------------------
files=()
for f in binds rules workspaces input look archpilot local; do
  [[ -f $user/$f.lua && ! -L $user/$f.lua ]] || continue
  grep -qE 'archelon-agent|special:agent|agent surface|archpilot' "$user/$f.lua" && files+=("user/$f.lua")
done
[[ -f $conf/hyprland.lua && ! -L $conf/hyprland.lua ]] && grep -q 'user\.archpilot' "$conf/hyprland.lua" && files+=(hyprland.lua)
((${#files[@]})) || exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?

# Agents still on the surface would be out of reach without its shortcut.
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && has_cmd hyprctl; then
  hyprctl eval 'for _, w in ipairs(hl.get_windows() or {}) do
    if w.workspace and w.workspace.name and w.workspace.name:match("^special:agent") then
      hl.dispatch(hl.dsp.window.move({ workspace = require("user.workspaces").new_id(), window = "address:" .. w.address, follow = false }))
    end
  end' >>"$LOG" 2>&1 || true
fi

backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr"
for f in "${files[@]}"; do
  mkdir -p "$backup/$(dirname "$f")"
  cp -a "$conf/$f" "$backup/$f"
done

python3 - "$conf" <<'PY'
import os, re, sys
conf = sys.argv[1]
user = os.path.join(conf, "user")

def mine(p):
    return os.path.isfile(p) and not os.path.islink(p)

def rewrite(name, fn, base=user):
    p = os.path.join(base, name)
    if not mine(p):
        return
    old = open(p).read()
    new = fn(old)
    if new != old:
        open(p, "w").write(new)

def swap(pairs):
    def fn(s):
        for old, new in pairs:
            if old in s:
                s = s.replace(old, new, 1)
        return s
    return fn

def binds(s):
    # The agents' block: its comment lines, the three shortcuts, the blank line after.
    s = re.sub(r'(?:-- Agent surface: drop-down area for AI agents[^\n]*\n'
               r'-- rules in user/rules\.lua\)[^\n]*\n)?'
               r'(?:-- archpilot[^\n]*\n(?:-- its installer[^\n]*\n)?)?'
               r'(?:bind\(M\("(?:C|P|SHIFT \+ equal|ALT \+ A)"\),[^\n]*(?:archelon-agent|user\.archpilot)[^\n]*\n)+\n?', "", s, count=1)
    # Any of them left on its own (a config you rearranged).
    s = re.sub(r'^bind\(M\("[^"]*"\),[^\n]*(?:hl\.dsp\.exec_cmd\("archelon-agent |require\("user\.archpilot"\))[^\n]*\n', "", s, flags=re.M)
    return s.replace('settings, answers, or ask an agent")', 'settings, answers")')

def rules(s):
    # Everything the surface needed is the end of the file, from its heading on.
    i = s.find("\n-- Agent surface (Super + ")
    return s[:i + 1].rstrip("\n") + "\n" if i >= 0 else s

rewrite("binds.lua", binds)
rewrite("rules.lua", rules)
rewrite("look.lua", swap([("-- dim the desktop behind the agent surface and scratchpad", "-- dim the desktop behind the scratchpad")]))
rewrite("local.lua", lambda s: re.sub(r"\n?-- archpilot: chat with[^\n]*\ndo\n(?:[^\n]*\n)*?end\n", "\n", s, count=1))
rewrite("workspaces.lua", swap([
    ("  local t = M.target(delta)\n  if t == M.SELECTOR then M.hide_surfaces() end   -- stepping Home: see Home\n",
     "  local t = M.target(delta)\n"),
    ('''

-- The agents' surface, if it's showing: slide it away. True if it did.
local SURFACES = { ["special:agent"] = "agent" }
function M.hide_surfaces()
  local mon = hl.get_active_monitor()
  local sp = mon and mon.active_special_workspace
  if sp and SURFACES[sp.name] then
    hl.dispatch(hl.dsp.workspace.toggle_special(SURFACES[sp.name]))
    return true
  end
  return false
end

-- Desktop, or back to the workspace you were on. A surface showing slides away first;
-- if you were already Home, that's all (you wanted to see Home).
function M.toggle_desktop()
  local hid = M.hide_surfaces()
  if M.is_desktop(hl.get_active_workspace()) then
    if not hid then hl.dispatch(hl.dsp.focus({ workspace = "previous" })) end
  else''', '''
-- Desktop, or back to the workspace you were on.
function M.toggle_desktop()
  if M.is_desktop(hl.get_active_workspace()) then
    hl.dispatch(hl.dsp.focus({ workspace = "previous" }))
  else'''),
    ('''-- Where a window that must not stay on the current workspace should go: the current
-- one, or a fresh workspace at the end of the row when that is the desktop.
function M.home_for_windows(ws)
  if not ws then return nil end
  if M.is_desktop(ws) then return M.new_id() end
  return ws.id
end

''', ""),
]))
rewrite("input.lua", swap([
    ('''-- Touchpad: 3-finger swipe left/right. With the agent surface open (Super + C) it moves
-- between the agents, and the workspace behind stays put; otherwise it switches
-- workspace. Decided once per swipe, when the fingers start moving. Fingers left goes
-- to the next workspace or agent, right to the previous one.
local SWIPE_DISTANCE = 80        -- touchpad units the fingers must travel
local swipe = { dx = 0, agents = false }

local function agent_surface_open()
  local mon = hl.get_active_monitor()
  local sp = mon and mon.active_special_workspace
  return sp ~= nil and sp.name == "special:agent"
end
''', '''-- Touchpad: 3-finger swipe left/right switches workspace. Fingers left goes to the next
-- workspace, right to the previous one.
local SWIPE_DISTANCE = 80        -- touchpad units the fingers must travel
local swipe = { dx = 0 }
'''),
    ('''      swipe.dx = (e.delta and e.delta.x) or 0
      swipe.agents = agent_surface_open()
''', '''      swipe.dx = (e.delta and e.delta.x) or 0
'''),
    ('''      local forward = dx < 0
      if swipe.agents then
        local w = hl.get_active_window()
        if w and w.group then  -- agents tabbed together (Super + G): next/previous tab
          hl.dispatch(forward and hl.dsp.group.next() or hl.dsp.group.prev())
        else
          hl.dispatch(hl.dsp.window.cycle_next({ next = forward, tiled = true }))
        end
      else
        require("user.workspaces").step(forward and 1 or -1)  -- stops at the desktop / last one
      end
''', '''      require("user.workspaces").step(dx < 0 and 1 or -1)  -- stops at the desktop / last one
'''),
    ('''-- With the agent surface open, up and down switch agent space instead (next and
-- previous in the surface's sidebar).
hl.gesture({ fingers = 3, direction = "up", action = function()
  if agent_surface_open() then
    hl.dispatch(hl.dsp.exec_cmd("archelon-agent space next"))
  else
    hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr openOverview"))
  end
end })
hl.gesture({ fingers = 3, direction = "down", action = function()
  if agent_surface_open() then
    hl.dispatch(hl.dsp.exec_cmd("archelon-agent space prev"))
  else
    hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr closeOverview"))
  end
end })''', '''hl.gesture({ fingers = 3, direction = "up", action = function()
  hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr openOverview"))
end })
hl.gesture({ fingers = 3, direction = "down", action = function()
  hl.dispatch(hl.dsp.exec_cmd("archelon-shell ipc call hypr closeOverview"))
end })'''),
]))
rewrite("hyprland.lua", lambda s: re.sub(r'^load\("user\.archpilot"\)[^\n]*\n', "", s, flags=re.M), base=conf)

# user/archpilot.lua goes once nothing loads it.
ap = os.path.join(user, "archpilot.lua")
if mine(ap):
    used = False
    for base, names in ((conf, ["hyprland.lua"]), (user, [n for n in os.listdir(user) if n.endswith(".lua") and n != "archpilot.lua"])):
        for n in names:
            p = os.path.join(base, n)
            if os.path.isfile(p) and "user.archpilot" in open(p).read():
                used = True
    if not used:
        os.remove(ap)
PY
info "agents and archpilot: out of the Hyprland config (old files in ${backup/#$HOME/\~})"
if grep -qsE 'archelon-agent|special:agent' "$user"/{binds,rules,workspaces,input}.lua; then
  warn "your Hyprland config still mentions the agent surface (lines you changed are left): see $user"
fi

if ((before == 0)); then
  if ! hypr_ok --reload; then
    for f in "${files[@]}"; do cp -a "$backup/$f" "$conf/$f"; done
    hypr_ok --reload || true
    warn "Hyprland rejected the new config; put the old files back. See: $conf/check.sh"
    exit 1
  fi
  info "Hyprland config valid${HYPRLAND_INSTANCE_SIGNATURE:+, reloaded}"
elif ((before == 1)); then
  warn "Hyprland config already had errors before this change; run $conf/check.sh"
fi
