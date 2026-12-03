# shellcheck shell=bash
# Super + 1..9, a click on the bar's workspaces and Home go straight there, without the
# slide (user/workspaces.lua); stepping along the row and the swipe still glide.
# Replaced only where it is still Archelon's own (the version before this change).

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
file=$conf/user/workspaces.lua
[[ -f $file && ! -L $file ]] || exit 0
grep -q 'function M.jump' "$file" && exit 0
[[ $(sha256sum "$file" | cut -d' ' -f1) == 5eb385627578be86c546b325495f6a737cd2e393c176614898cbfffa5d040b4c ]] || exit 0
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$file" "$backup/"
install -m 644 "$ARCHELON_ROOT/config/hypr/user/workspaces.lua" "$file"
