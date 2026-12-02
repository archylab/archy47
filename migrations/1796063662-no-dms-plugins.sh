# shellcheck shell=bash
# Archelon Shell no longer loads DankMaterialShell plugins; the Agents bar widget is built
# in now (same id, archelonAgents, so bars that list it keep it). This removes the old
# Agents plugin from ~/.config/dms/plugins and its entry in plugin_settings.json (the file
# goes when nothing else is left in it). Other DMS plugins are left where they are, with
# a warning that they no longer load.

dms=${XDG_CONFIG_HOME:-$HOME/.config}/dms
plugins=$dms/plugins

if [[ -e $plugins/AgentsPanel || -L $plugins/AgentsPanel ]]; then
  rm -rf "$plugins/AgentsPanel"
  info "removed the old Agents plugin (the Agents bar widget is built into the shell now)"
fi
if [[ -d $plugins ]]; then
  others=$(find "$plugins" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | LC_ALL=C sort | tr '\n' ' ')
  if [[ -n $others ]]; then
    warn "DMS plugins no longer load in Archelon Shell: ${others% } (in ${plugins/#$HOME/\~}); Archelon plugins replace them (Beacon > Plugins)"
  else
    rmdir "$plugins" 2>/dev/null || true
  fi
fi

settings=$dms/plugin_settings.json
[[ -f $settings ]] || exit 0
python3 - "$settings" <<'PY'
import json, os, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except (OSError, ValueError):
    sys.exit(0)   # unreadable or not JSON: not ours to fix
if not isinstance(d, dict):
    sys.exit(0)
changed = False
for k in ("archelonAgents", "predarchAgents"):
    if k in d:
        del d[k]
        changed = True
if not d:
    os.remove(p)
elif changed:
    tmp = p + ".tmp"
    with open(tmp, "w") as f:
        json.dump(d, f, indent=2)
    os.replace(tmp, p)
PY
