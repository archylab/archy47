# shellcheck shell=bash
# Floating workspaces keep each window's size and place: a window that tiles again
# remembers where and how big it floated, and gets exactly that back the next time its
# workspace floats (user/classic.lua). Replaced only where it is still Archelon's own
# (the version before this change); one you edited is left as it is, with a note.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
classic=$conf/user/classic.lua
[[ -f $classic && ! -L $classic ]] || exit 0
grep -q 'M.GEOMETRY' "$classic" && exit 0
if [[ $(sha256sum "$classic" | cut -d' ' -f1) != 0eda220fa32b76c91abb77d7500952a81b50a4ea58a7494961fdb9ae9bac5b9a ]]; then
  warn "user/classic.lua was changed, so floating windows don't keep their sizes yet (see $ARCHELON_ROOT/config/hypr/user/classic.lua)"
  exit 0
fi
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$classic" "$backup/"
install -m 644 "$ARCHELON_ROOT/config/hypr/user/classic.lua" "$classic"
