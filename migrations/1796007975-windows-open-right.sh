# shellcheck shell=bash
# New windows open to the right of (or below) the focused one, not on whichever side
# the mouse is, so the windows already there keep their places. config/hypr/user/look.lua
# now sets dwindle force_split = 2; this brings it to installs that have a copy of the
# old file, keeping anything else the user changed in it.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
look=$conf/user/look.lua

# No Archelon Hyprland config, or a link into a repo checkout (tools/distro-dev), which
# gets the change from git.
[[ -f $look && ! -L $look ]] || exit 0
# Only the line as Archelon shipped it; a dwindle line the user changed is theirs.
grep -q '^  dwindle = { preserve_split = true },$' "$look" || exit 0

hypr_ok() {
  [[ -x $conf/check.sh && -f $conf/hyprland.lua ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?

backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$look" "$backup/look.lua"
sed -i 's/^  dwindle = { preserve_split = true },$/  dwindle = { preserve_split = true, force_split = 2 },  -- new windows open to the right (or below), not wherever the mouse is/' "$look"
info "look.lua: new windows open to the right (old copy in ${backup/#$HOME/\~})"

if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/look.lua" "$look"
    hypr_ok --reload || true
    warn "Hyprland rejected the new look.lua; put the old one back. See: $conf/check.sh"
    exit 1
  fi
  info "Hyprland config valid${HYPRLAND_INSTANCE_SIGNATURE:+, reloaded}"
fi
