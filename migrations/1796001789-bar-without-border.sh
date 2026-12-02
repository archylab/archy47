# shellcheck shell=bash
# The stock look (archelon-style agent) no longer draws a border around the top bar.
# Bars that still have exactly that border lose it; a border you set yourself stays.

settings=${XDG_CONFIG_HOME:-$HOME/.config}/dms/settings.json
[[ -f $settings ]] || exit 0

changed=$(python3 - "$settings" <<'PY'
import json, os, sys
p = sys.argv[1]
d = json.load(open(p))
n = 0
for bar in d.get("barConfigs", []):
    stock = (bar.get("borderEnabled") is True and bar.get("borderColor") == "primary"
             and bar.get("borderThickness") == 1 and bar.get("borderOpacity") == 0.7)
    if stock:
        bar["borderEnabled"] = False
        n += 1
if n:
    tmp = p + ".tmp"
    with open(tmp, "w") as f:
        json.dump(d, f, indent=2)
        f.write("\n")
    os.replace(tmp, p)   # the shell watches the file and applies it
print(n)
PY
)
((changed)) && info "top bar: border removed ($changed bar(s))"
exit 0
