# shellcheck shell=bash
# The Super ring is gone. Holding Super still shows the bar's workspace numbers; the ring
# around the pointer, its Super + H "don't show again" and its Settings switch are removed.
# The shell's part comes with the rebuilt shell; this takes it out of the installed
# Hyprland config (user/superkeys.lua, the Super + H bind) and drops its preference file.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
sk=$conf/user/superkeys.lua
binds=$conf/user/binds.lua
new=$ARCHELON_ROOT/config/hypr/user/superkeys.lua
rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/archelon/super-keys"
[[ -f $sk && ! -L $sk && -f $new ]] || exit 0
grep -q 'M.hush' "$sk" || grep -qs 'superkeys").hush' "$binds" || exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$sk" "$backup/superkeys.lua"
[[ -f $binds ]] && cp -a "$binds" "$backup/binds.lua"

cp "$new" "$sk"
# The Super + H bind, with the comment Archelon shipped above it; a bind someone reworded
# still goes, since what it calls no longer exists.
[[ -f $binds && ! -L $binds ]] && python3 - "$binds" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('''-- Hold Super on its own: the Super ring opens around the pointer (point, let go) and the
-- bar's workspaces show their Super + N numbers (user/superkeys.lua watches Super; shell
-- overlay ArchelonSuperKeys.qml).
''', '''-- Hold Super on its own: the bar's workspaces show their Super + N numbers
-- (user/superkeys.lua watches Super).
''')
s = re.sub(r'^bind\([^\n]*require\("user\.superkeys"\)\.hush\(\)[^\n]*\n(?:[ \t]+"[^\n]*"\)[ \t]*\n)?', '', s, flags=re.M)
open(p, "w").write(s)
PY
[[ -f $conf/AGENTS.md && ! -L $conf/AGENTS.md ]] &&
  sed -i 's/^| Hold Super: the Super ring and workspace numbers (watches Super; Super + H hushes the ring) |/| Hold Super: the bar'"'"'s workspaces show their Super + N numbers (watches Super) |/' "$conf/AGENTS.md"
info "superkeys.lua, binds.lua: the Super ring is gone (old copies in ${backup/#$HOME/\~})"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/superkeys.lua" "$sk"
    [[ -f $backup/binds.lua ]] && cp -a "$backup/binds.lua" "$binds"
    hypr_ok --reload || true
    warn "Hyprland rejected the config without the ring; put the old files back"
    exit 1
  fi
fi
