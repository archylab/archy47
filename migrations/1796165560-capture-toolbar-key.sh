# shellcheck shell=bash
# Alt + Shift + 5: the capture toolbar (1796165559-capture-toolbar). This adds the key to
# installed copies of user/binds.lua, after Alt + Shift + 4, unless Alt + Shift + 5 is
# already taken there.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
binds=$conf/user/binds.lua
[[ -f $binds && ! -L $binds ]] || exit 0
grep -q '"ALT + SHIFT + 5"' "$binds" && exit 0
anchor='bind("ALT + SHIFT + 4", hl.dsp.exec_cmd("archelon-screenshot area"), "Screenshot: capture area, as on a Mac")'
grep -qF "$anchor" "$binds" || exit 0
grep -q '^local function shell(cmd)' "$binds" || exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"${LOG:-/dev/null}" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$binds" "$backup/"

python3 - "$binds" "$anchor" <<'PY'
import sys
path, anchor = sys.argv[1:3]
s = open(path).read()
s = s.replace(anchor + "\n", anchor + "\n" + '''-- Alt + Shift + 5: the capture toolbar, as on a Mac. A screenshot or a recording of the
-- screen, a window or a selection you can move and resize; while recording, it stops.
bind("ALT + SHIFT + 5", shell("capture toolbar"), "Screenshot and recording toolbar, as on a Mac (stops a recording)")
''', 1)
open(path, "w").write(s)
PY
info "binds.lua: Alt + Shift + 5 opens the capture toolbar (old copy in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/binds.lua" "$binds"
    hypr_ok --reload || true
    warn "Hyprland rejected Alt + Shift + 5; put the old binds.lua back"
    exit 1
  fi
fi
