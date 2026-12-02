# shellcheck shell=bash
# Keybinds and gestures reach the shell through `archelon-shell ipc call ...` now: dms
# (DankMaterialShell's backend) is gone. Installed Hyprland files that still run
# `dms ipc call ...` (binds.lua's dms(...) helper, input.lua's overview swipes, your
# own lines in local.lua) are changed to call archelon-shell instead, with a backup and
# Hyprland's check. binds.lua's helper is renamed shell(...), as in the repo.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
files=()
for p in "$conf"/user/*.lua; do
  [[ -f $p && ! -L $p ]] || continue
  grep -qE '\bdms ipc\b' "$p" && files+=("${p##*/}")
done
((${#files[@]})) || exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
for f in "${files[@]}"; do
  cp -a "$conf/user/$f" "$backup/$f"
  python3 - "$conf/user/$f" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r"\bdms ipc\b", "archelon-shell ipc", s)
helper = 'local function dms(cmd) return hl.dsp.exec_cmd("archelon-shell ipc call " .. cmd) end'
# binds.lua's helper: dms(...) -> shell(...), when the name is free; the columns stay lined up.
if helper in s and not re.search(r"\bshell\s*[(=]", s) and not re.search(r"\bfunction\s+shell\b", s):
    s = s.replace(helper, helper.replace("function dms(", "function shell("))
    s = re.sub(r"\bdms\((\"[^\"\n]*\"|\[\[[^\]\n]*\]\])\),( +)",
               lambda m: "shell(" + m.group(1) + ")," + (m.group(2)[2:] if len(m.group(2)) > 2 else m.group(2)), s)
    s = re.sub(r"\bdms\(", "shell(", s)
    for old, new in (("-- Shell (DMS) ---------------------------------------------------------------",
                      "-- Shell -------------------------------------------------------------------"),
                     ("(DMS cheatsheet, uses the descriptions)", "(the shell's cheatsheet, uses the descriptions)"),
                     ("-- Media keys (through DMS so you get its on-screen popups) -------------------",
                      "-- Media keys (through the shell so you get its on-screen popups) -------------")):
        s = s.replace(old, new)
open(p, "w").write(s)
PY
done
info "${files[*]}: binds call archelon-shell now (old copies in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    for f in "${files[@]}"; do cp -a "$backup/$f" "$conf/user/$f"; done
    hypr_ok --reload || true
    warn "Hyprland rejected the updated ${files[*]}; put the old ones back"
    exit 1
  fi
fi
