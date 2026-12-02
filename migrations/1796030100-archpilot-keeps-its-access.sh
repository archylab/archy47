# shellcheck shell=bash
# archpilot now starts in its sandbox (secrets hidden, no root) on new installs. A
# machine that already used archpilot keeps what it had, system access, written down in
# its settings so the new default doesn't change it. The switch is Ctrl+S in archpilot.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/archpilot/config.json
data=${XDG_DATA_HOME:-$HOME/.local/share}/archpilot
[[ -f $conf || -d $data ]] || exit 0
python3 - "$conf" <<'PY'
import json, os, sys
p = sys.argv[1]
try:
    cfg = json.load(open(p)) if os.path.exists(p) else {}
except ValueError:
    sys.exit(0)   # a broken file: archpilot ignores it; leave it for the user
if "access" in cfg:
    sys.exit(0)
cfg["access"] = "system"
os.makedirs(os.path.dirname(p), exist_ok=True)
tmp = p + ".tmp"
with open(tmp, "w") as f:
    json.dump(cfg, f, indent=2)
os.replace(tmp, p)
PY
