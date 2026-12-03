# shellcheck shell=bash
# Each app gets a workspace of its own (user/workspaces.lua): a new app opened beside
# another app's windows on a tiled workspace moves to a new workspace, and you start on
# the desktop when you log in. Replaced only where it is still Archelon's own (the
# version before this change); one you edited is left as it is, with a note.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
file=$conf/user/workspaces.lua
[[ -f $file && ! -L $file ]] || exit 0
grep -q 'OWN_WORKSPACE' "$file" && exit 0
if [[ $(sha256sum "$file" | cut -d' ' -f1) != 64489667237f01cfb3ebfe00bf6bc9c62a3aa8f551df5bebfcdba6786659cc95 ]]; then
  warn "user/workspaces.lua was changed, so new apps don't get a workspace of their own yet (see $ARCHELON_ROOT/config/hypr/user/workspaces.lua)"
  exit 0
fi
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$file" "$backup/"
install -m 644 "$ARCHELON_ROOT/config/hypr/user/workspaces.lua" "$file"
