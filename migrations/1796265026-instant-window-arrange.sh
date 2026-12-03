# shellcheck shell=bash
# New windows arrange instantly: no pop-in for a window that opens and no re-flow of the
# tiles around it (user/look.lua). Each line changes only where it is still Archelon's.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
look=$conf/user/look.lua
[[ -f $look && ! -L $look ]] || exit 0
python3 - "$look" <<'PY'
import sys
path = sys.argv[1]
pairs = [['hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.2, spring = "soft", style = "popin 94%" })', '-- A new window is just there, and the others make room at once: no pop-in, no re-flow.\nhl.animation({ leaf = "windowsIn", enabled = false })'], ['-- Tiles re-flowing (open, close, swap, resize) spring a little quicker than windows appear.\nhl.animation({ leaf = "windowsMove", enabled = true, speed = 3.6, spring = "snap" })', '-- Tiles re-flowing (open, close, swap, resize): instantly, in their new places.\nhl.animation({ leaf = "windowsMove", enabled = false })']]
text = open(path).read()
new = text
for old, now in pairs:
    if old in new:
        new = new.replace(old, now, 1)
if new != text:
    open(path, "w").write(new)
PY
