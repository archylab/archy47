# shellcheck shell=bash
# Archelon Shell's windows are now "archelon.shell" (they were "dev.duxlabs.shell",
# upstream's id). Installed rules.lua and workspaces.lua match the old class, so the
# shell's windows (Settings, its dialogs) would stop floating and get moved off Home.
# This swaps the old id for the new one in those two files; nothing else in them changes.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
files=()
for f in rules.lua workspaces.lua; do
  p=$conf/user/$f
  [[ -f $p && ! -L $p ]] || continue
  grep -qF -e '"dev.duxlabs.shell"' -e 'dev\\.duxlabs\\.shell' "$p" && files+=("$f")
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
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"dev.duxlabs.shell"', '"archelon.shell"')
s = s.replace('dev\\\\.duxlabs\\\\.shell', 'archelon\\\\.shell')
open(p, "w").write(s)
PY
done
info "${files[*]}: the shell's windows are matched as archelon.shell now (old copies in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    for f in "${files[@]}"; do cp -a "$backup/$f" "$conf/user/$f"; done
    hypr_ok --reload || true
    warn "Hyprland rejected the updated ${files[*]}; put the old ones back"
    exit 1
  fi
fi
