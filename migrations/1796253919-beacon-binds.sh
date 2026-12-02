# shellcheck shell=bash
# Binds that open Beacon call it by its name: `archelon-shell ipc call beacon ...`. The
# older target still answers, so this only tidies the installed Hyprland files (with a
# backup; the columns stay lined up).

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
files=()
for p in "$conf"/user/*.lua; do
  [[ -f $p && ! -L $p ]] || continue
  grep -q 'archelonSpotlight ' "$p" && files+=("${p##*/}")
done
((${#files[@]})) || exit 0

backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
for f in "${files[@]}"; do
  cp -a "$conf/user/$f" "$backup/$f"
  python3 - "$conf/user/$f" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
gap = len("archelonSpotlight") - len("beacon")
# shell("archelonSpotlight toggle"),     "..."  ->  shell("beacon toggle"), + the same column
s = re.sub(r'archelonSpotlight( [^"\n]*"\),)( +)', lambda m: "beacon" + m.group(1) + m.group(2) + " " * gap, s)
s = s.replace("archelonSpotlight ", "beacon ")
open(p, "w").write(s)
PY
done
info "${files[*]}: binds open Beacon by its name (old copies in ${backup/#$HOME/\~})"
