# shellcheck shell=bash
# herdr is no longer one of Archelon's defaults: this takes the Super + Shift + H key that
# 0.10.19 added back out of an installed user/binds.lua, only when it is exactly as
# shipped. herdr itself, if it was downloaded (~/.local/bin/herdr), is left alone.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
binds=$conf/user/binds.lua
[[ -f $binds && ! -L $binds ]] || exit 0
grep -qF 'https://herdr.dev/install.sh | sh; exec herdr' "$binds" || exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$binds" "$backup/binds.lua"

python3 - "$binds" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '''-- herdr: your coding agents side by side in one terminal. Fetched on first use if it
-- isn't there yet (into ~/.local/bin, no root).
bind(M("SHIFT + H"), hl.dsp.exec_cmd(v.terminal .. [[ -e sh -c 'command -v herdr >/dev/null || curl -fsSL https://herdr.dev/install.sh | sh; exec herdr']]), "herdr: coding agents side by side")
'''
if s.count(old) == 1:
    open(p, "w").write(s.replace(old, ""))
PY
if cmp -s "$binds" "$backup/binds.lua"; then
  rm -rf "${backup%/hypr/user}"
  exit 0
fi
info "binds.lua: Super + Shift + H no longer opens herdr (old copy in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/binds.lua" "$binds"
    hypr_ok --reload || true
    warn "Hyprland rejected binds.lua without the herdr key; put the old one back"
    exit 1
  fi
fi
