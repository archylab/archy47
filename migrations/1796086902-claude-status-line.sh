# shellcheck shell=bash
# Claude Code's status line is what tells the bar how much of your Claude plan is used. On
# machines set up before the rename it still names the old command (predarch- or
# archy47-agent-statusline), which is gone: the status line was blank and the Agents
# widget showed a figure from the day of the rename. This points it at the one installed.

settings=$HOME/.claude/settings.json
[[ -f $settings && -x /usr/local/bin/archelon-agent-statusline ]] || exit 0
grep -qE '(predarch|archy47)-agent-statusline' "$settings" || exit 0
python3 - "$settings" <<'PY' || exit 0
import json, os, re, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except ValueError:
    sys.exit(1)   # a broken file: leave it for you
line = d.get("statusLine")
if not isinstance(line, dict) or not re.fullmatch(r"/usr/local/bin/(predarch|archy47)-agent-statusline", str(line.get("command", ""))):
    sys.exit(1)
line["command"] = "/usr/local/bin/archelon-agent-statusline"
tmp = p + ".tmp"
with open(tmp, "w") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
os.replace(tmp, p)
PY
info "Claude Code: its status line runs archelon-agent-statusline again (the bar's Claude figure updates)"
