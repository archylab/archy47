# shellcheck shell=bash
# Workspace animations no longer wrap around: with wraparound on, going from the desktop
# (far left of the row) to workspace 1 slid the wrong way. config/hypr/user/look.lua now
# sets workspace_wraparound = false; this brings that line to installs that have a copy
# of the old file, keeping anything else the user changed in it.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
look=$conf/user/look.lua

# No Archelon Hyprland config, or a link into a repo checkout (tools/distro-dev), which
# gets the change from git.
[[ -f $look && ! -L $look ]] || exit 0
# Already off (or never set): nothing to do. Commented-out lines don't count.
grep -v '^[[:space:]]*--' "$look" | grep -Eq 'workspace_wraparound[[:space:]]*=[[:space:]]*true' || exit 0

# Is the config valid before the change? Only then is an invalid one afterwards our fault.
hypr_ok() {
  [[ -x $conf/check.sh && -f $conf/hyprland.lua ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?

backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$look" "$backup/look.lua"

# The line as Archelon shipped it gets the new line and comment; a line the user edited
# keeps their wording with only true -> false.
sed -i \
  -e 's/workspace_wraparound = true },  -- wrapping last->first slides the right way$/workspace_wraparound = false },  -- the row never wraps; wraparound made desktop->1 slide the wrong way/' \
  -e '/^[[:space:]]*--/!s/\(workspace_wraparound[[:space:]]*=[[:space:]]*\)true/\1false/' \
  "$look"
info "look.lua: workspace_wraparound = false (old copy in ${backup/#$HOME/\~})"

if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/look.lua" "$look"
    hypr_ok --reload || true
    warn "Hyprland rejected the new look.lua; put the old one back. See: $conf/check.sh"
    exit 1
  fi
  info "Hyprland config valid${HYPRLAND_INSTANCE_SIGNATURE:+, reloaded}"
elif ((before == 1)); then
  warn "Hyprland config already had errors before this change; run $conf/check.sh"
fi
