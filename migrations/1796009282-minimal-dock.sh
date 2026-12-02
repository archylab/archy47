# shellcheck shell=bash
# The stock dock look is quieter: a faint hairline instead of the red border, a little
# see-through, dots under running apps, no launcher button or badges. Applied to docks
# that still have the old stock look (red border, lines); a dock you styled yourself is
# left alone. Turning the dock on or off stays yours.

settings=${XDG_CONFIG_HOME:-$HOME/.config}/dms/settings.json
[[ -f $settings ]] || exit 0
python3 - "$settings" <<'PY'
import json, sys
p = sys.argv[1]
data = json.load(open(p))
new = {"smartAutoHide": True, "indicatorStyle": "circle", "borderEnabled": True, "borderColor": "surfaceText",
       "borderOpacity": 0.08, "borderThickness": 1, "transparency": 0.82, "iconSize": 38, "spacing": 6,
       "itemSpacing": 6, "margin": 10, "launcherEnabled": False, "showOverflowBadge": False,
       "magnification": False, "groupByApp": True}
changed = False
for d in data.get("dockConfigs") or []:
    if d.get("borderColor") == "primary" and d.get("indicatorStyle") in ("lines", "line"):
        d.update(new)
        changed = True
if changed:
    with open(p + ".tmp", "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    import os
    os.replace(p + ".tmp", p)
    print("changed")
PY
